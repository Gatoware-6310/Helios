; WE STILL HAVE ACCESS TO: `boot_drive`, A VARIABLE IN MEMORY

VGA_START  equ 0xB8000
VGA_START  equ 0xB8000

protected_mode:
    mov ax, DATA_SEGMENT ; Initialize all the segment registers with the pointer to the data descriptor in the GDT
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    mov esp, 0x7C00 ; Initialize the 32 bit stack

    mov word [0xB8000], 0x0748 ; Print

    mov ax, [boot_drive]

    jmp $ ; Make sure we stay here forever for now
