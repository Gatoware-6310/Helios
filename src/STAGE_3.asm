; WE STILL HAVE ACCESS TO: `boot_drive`, A VARIABLE IN MEMORY
bits 32

; Allocating space for the pages, let's just hope that E280 lets us use this
PML4 equ 0x10000
PDPT equ 0x11000
PD   equ 0x12000

EXTENDED_FEATURE_ENABLE_REGISTER equ 0xC0000080

PAGE_PRESENT  equ 1 << 0
PAGE_WRITABLE equ 1 << 1
PAGE_LARGE    equ 1 << 7

VGA_START  equ 0xB8000
VGA_END  equ 0xB8F9F
VGA_SIZE equ VGA_END - VGA_START + 1

protected_mode:
    mov ax, DATA_SEGMENT ; Initialize all the segment registers with the pointer to the data descriptor in the GDT
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    mov esp, 0x7C00 ; Initialize the 32 bit stack

    mov ax, [boot_drive]

    call clear_screen

    lea si, in_protected_mode_message
    call print32

    call checkCPUID ; Check if we even support CPUID
    test ax, ax
    jz .unsupported

    mov eax, 0x80000000 ; Check if we support the extended feature function
    cpuid

    cmp eax, 0x80000001
    jb .unsupported

    mov eax, 0x80000001 ; Extended CPU features
    cpuid

    test edx, 1 << 29 ; Check the 29th bit, 64 bit support
    jz .unsupported

    jmp .continue
    
    .unsupported:
        lea si, long_mode_not_supported
        call print32
        jmp .forever
    
    .forever:
        call get_ps2_scancode
        call get_ascii_from_scancode

        movzx edi, al
        call putchar

        jmp .forever ; Make sure we stay here forever for now
    .continue:
        lea si, long_mode_supported
        call print32

        cld ; Clear the direction flag. This initializes the repeating instruction to make it look upward through memory I think?
        mov edi, PML4 ; Start here
        xor eax, eax ; This is the value that's written, we need to zero out all this memory
        mov ecx, (4096 * 6) / 4 ; We need to zero this many bytes
        rep stosd ; Zero it all out

        ; Initialize the tables with some flags and connect them together (make them point to eachother)
        mov dword [PML4], PDPT | PAGE_PRESENT | PAGE_WRITABLE
        mov dword [PDPT], PD | PAGE_PRESENT | PAGE_WRITABLE
        mov dword [PDPT + 8], (PD + 0x1000) | PAGE_PRESENT | PAGE_WRITABLE
        mov dword [PDPT + 16], (PD + 0x2000) | PAGE_PRESENT | PAGE_WRITABLE
        mov dword [PDPT + 24], (PD + 0x3000) | PAGE_PRESENT | PAGE_WRITABLE

        ; Write the entries into the PDPT table, memory mapping 4gb
        mov edi, PD
        mov eax, PAGE_PRESENT | PAGE_WRITABLE | PAGE_LARGE
        mov ecx, 2048

        .map:
            mov dword [edi], eax
            add eax, 0x200000
            add edi, 8
            loop .map


        mov eax, cr4
        or eax, 1 << 5 ; Set bit 5
        mov cr4, eax ; Move it back into cr4, this enables PAE (Physical Address Extension)

        ; Tell the CPU where our tables start by putting the pointer to the first in control register 3
        mov eax, PML4
        mov cr3, eax

        ; Enable long mode
        mov ecx, EXTENDED_FEATURE_ENABLE_REGISTER
        rdmsr ; Read the extended feature enable MSR (model specific register), this loads its value into edx:eax
        or eax, 1 << 8 ; Set bit 8 of the MSR
        wrmsr ; Write it back

        ; Enable paging by setting bit 31 of cr0
        mov eax, cr0
        or eax, 1 << 31
        mov cr0, eax

        ; Long mode is now active!
        jmp CODE64_SEGMENT:LONG_MODE ; Replace this with a far jump to a 64 bit code segment soon


putchar:
    or edi, 0x0F00 ; Set the foreground and background with a bitwise op trick

    cmp edi, 0x0F00
    je .skip

    mov eax, [cursor] ; Put the cursor's value into eax
    mov word [eax], di ; Move the value of edi 
    add dword [cursor], 2 ; Increment the value of the cursor, we have to do this by two because each character is a word

    cmp dword [cursor], VGA_END
    jae reset_cursor ; We're retting anyway

    .skip:
        call set_hardware_cursor ; So much stuff every char ahhhhhhhh but I guess that's what the interrupt did anyway

    ret

reset_cursor:
    mov dword [cursor], 0xB8000
    call set_hardware_cursor
    ret

set_hardware_cursor:
    mov ebx, [cursor]
    sub ebx, VGA_START ; Turn bx into a character offset instead of a byte address
    shr ebx, 1 ; Divide by 2 (shr num, 1 is a trick to divide by 1) because every character is two bytes

    mov dx, 0x3D4 ; CRT controller register select
    mov al, 0x0E ; Select the high byte
    out dx, al ; Send the value, basically tell it we're gonna write to the high byte

    inc dx ; Increment the address, selecting the data writing mode basically
    mov al, bh ; Write the high bytes of bx
    out dx, al ; Output!

    dec dx ; Back to the register select
    mov al, 0x0F ; Select the low byte
    out dx, al ; Tell it we're writing the low byte

    inc dx ; Back to data writing mode
    mov al, bl ; Move the low bytes of bx
    out dx, al ; Output!

    ret ; return

clear_screen:
    call reset_cursor ; Reset the cursor first
    mov ecx, VGA_SIZE / 2 ; Set ecx to the size, divide it by two because VGA_SIZE measures bytes, not characters (every character is 2 bytes)

    .loop:
        mov edi, ' ' ; Set it to just a space
        call putchar ; Call this

        dec ecx ; If we've gone through everything, yeah
        jnz .loop

    call reset_cursor ; Reset the cursor once we're done
    ret

get_ps2_scancode:
    in al, 0x64 ; Get the status
    test al, 1 ; Check bit 0 of the status to ensure that there's data to read
    jz get_ps2_scancode ; Loop if not (this is a blocking function)

    in al, 0x60 ; Check the data if there is data to read, this also
        
    ; Ignore the break codes for now (whenever you release a key, it's also a scancode)
    test al, 0x80 ; Check if bit 7 is set, this makes it a scancode
    jnz get_ps2_scancode ; Return back here

    ret

get_ascii_from_scancode: ; TAKES: al (scancode)
    cmp al, 0x1C
    je .enter

    movzx bx, al
    add bx, scancode_to_ascii
    mov al, [bx]

    ret

    .enter:
        call nextline

        mov al, 0x00 ; Return nothing
        ret

nextline:
    mov eax, [cursor]
    sub eax, VGA_START

    xor dx, dx
    mov cx, 160
    div cx ; dx is now the byte offset within current row

    mov eax, 160
    sub ax, dx
    add [cursor], eax

    ret

print32: ; Basic print loop, uses C strings/null terminators
    .loop:
        movzx di, byte [si] ; movzx resets leftover bits
        cmp di, 0
        je .done
        cmp di, 10
        je .enter

        jmp .continue

        .enter:
            call nextline
            mov di, 0
        .continue:
            call putchar

        inc si
        jmp .loop
    .done:
        ret

in_protected_mode_message:
    db "Helios | Stage 3. We are now in 32 bit protected mode!", 10, 10, 0

long_mode_not_supported:
    db "Your CPU does not support 64 bit long mode! Helios is a 64 bit bootloader.", 10, "Here, play with your keyboard for a bit!", 10, 10, 0
long_mode_supported:
    db "Entering 64 bit long mode...", 10, 0
cursor:
    dd VGA_START

; This is from online
scancode_to_ascii:
    db 0,    0x1B, '1',  '2',  '3',  '4',  '5',  '6'   ; 0x00 - 0x07 (0x01 = ESC)
    db '7',  '8',  '9',  '0',  '-',  '=',  0x08, 0x09  ; 0x08 - 0x0F (0x0E = Backspace, 0x0F = Tab)
    db 'q',  'w',  'e',  'r',  't',  'y',  'u',  'i'   ; 0x10 - 0x17
    db 'o',  'p',  '[',  ']',  0x0D, 0,    'a',  's'   ; 0x18 - 0x1F (0x1C = Enter, 0x1D = LCtrl)
    db 'd',  'f',  'g',  'h',  'j',  'k',  'l',  ';'   ; 0x20 - 0x27
    db "'",  '`',  0,    '\',  'z',  'x',  'c',  'v'   ; 0x28 - 0x2F (0x2A = LShift)
    db 'b',  'n',  'm',  ',',  '.',  '/',  0,    '*'   ; 0x30 - 0x37 (0x36 = RShift, 0x37 = Keypad *)
    db 0,    ' ',  0,    0,    0,    0,    0,    0     ; 0x38 - 0x3F (0x38 = LAlt, 0x39 = Space, 0x3A = CapsLock, F1-F5)
    db 0,    0,    0,    0,    0,    0,    0,    '7'   ; 0x40 - 0x47 (F6-F10, NumLock, ScrollLock, Keypad 7)
    db '8',  '9',  '-',  '4',  '5',  '6',  '+',  '1'   ; 0x48 - 0x4F (Keypad 8, 9, -, 4, 5, 6, +, 1)
    db '2',  '3',  '0',  '.',  0,    0,    0,    0     ; 0x50 - 0x57 (Keypad 2, 3, 0, ., SysRq, -, -, F11)
    db 0                                               ; 0x58        (F12)

%include "EFLAGS.asm"
%include "STAGE_4.asm"