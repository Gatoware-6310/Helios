bits 16 ; Tell NASM we're executing in 16 bit real mode
org 0x7C00 ; Tell NASM we're going to load into memory at 0x7C00

start:
    cli ; Disable external hardware interrupts temporarily
    jmp 0x0000:initialize ; Normalize the code segment register with a far jump

initialize:
    xor ax, ax ; Initialize general purpose registers
    mov ds, ax
    mov es, ax
    mov ss, ax

    mov sp, 0x7C00 ; Initialize the stack pointer

    cld ; Clear the direction flag

    sti ; The CPU is now initialized, enable interrupts again

program: ; General execution
    lea si, message
    call print
    jmp halt
print: ; REQUIRES: si (address)
    .print_loop:
        mov ah, 0x0E ; BIOS Teletype Output function
        mov al, [si] ; Character to print

        test al, al ; Let's do C strings! Ret if the character is \0...
        jz .finish

        mov bh, 0 ; Page number
        mov bl, 0xFF ; Color, only applicable in graphics mode but let's just do white to be safe
        int 0x10 ; The interrupt, like a syscall

        inc si ; ...otherwise, keep going (and increment the pointer)
        jmp .print_loop

    .finish:
        ret

halt:
    hlt

message:
    db "Hello, world!", 0

times 510 - ($ - $$) db 0 ; Pad the binary until it reaches 510 bytes
db 0x55 ; Then add these two bytes to make it bootable
db 0xAA