bits 32

VGA_START  equ 0xB8000
VGA_END  equ 0xB8F9F
VGA_SIZE equ VGA_END - VGA_START + 1

; TAKES: edi: x, esi: y, edx: color
putpixel:
    movzx eax, word [framebuffer_pitch]
    imul esi, eax ; Multiply Y by the width
    mov eax, [framebuffer] ; Save the framebuffer address in a register
    add eax, esi
    mov dword [eax + edi * 4], edx ; Do some math to get the byte offset
    ret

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
