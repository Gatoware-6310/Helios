bits 32

; Allocating space for the pages, let's just hope that E280 lets us use this
PML4 equ 0x10000
PDPT equ 0x11000
PD   equ 0x12000

EXTENDED_FEATURE_ENABLE_REGISTER equ 0xC0000080

PAGE_PRESENT  equ 1 << 0
PAGE_WRITABLE equ 1 << 1
PAGE_LARGE    equ 1 << 7

protected_mode:
    mov ax, DATA_SEGMENT ; Initialize all the segment registers with the pointer to the data descriptor in the GDT
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    mov esp, 0x7C00 ; Initialize the 32 bit stack

    mov ax, [boot_drive]

    call reset_cursor

    lea si, in_protected_mode_message
    call print32

    mov edi, 0x50000 ; This should help linux out
    xor eax, eax
    mov ecx, 26 ; 104 bytes / 4
    cld
    rep stosd

    mov word [0x50000 + 102], 104 ; Disable the I/O permission bitmap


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


in_protected_mode_message:
    db "Helios | Stage 3. We are now in 32 bit protected mode!", 10, 10, 0

long_mode_not_supported:
    db "Your CPU does not support 64 bit long mode! Helios is a 64 bit bootloader.", 10, "Here, play with your keyboard for a bit!", 10, 10, 0
long_mode_supported:
    db "Entering 64 bit long mode...", 10, 0

%include "UTILS32.asm"
%include "EFLAGS.asm"
%include "STAGE_4.asm"