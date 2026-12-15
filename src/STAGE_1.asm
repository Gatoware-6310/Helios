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

    ; Save dl (the boot drive number)
    mov byte [boot_drive], dl

    mov sp, 0x7C00 ; Initialize the stack pointer

    cld ; Clear the direction flag

    sti ; The CPU is now initialized, enable interrupts again

handoff: ; Get to stage 2
    lea si, message
    call print
    
    mov dl, [boot_drive] ; Make sure we support extended disks
    mov ah, 0x41
    mov bx, 0x55AA
    int 0x13

    ; Check that everything matches up
    jc .error ; Check the carry flag (must be 0)

    cmp bx, 0xAA55 ; Check that bx is.. this
    jne .error

    test cx, 1 ; Check that bit 0 of cx is set
    jz .error

    .continue: ; Fall through to here if none of those error'd
        jmp halt


    .error:
        lea si, disk_error
        call print
        jmp halt


halt:
    hlt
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

boot_drive:
    db 0 ; Define a single byte variable in memory to store the boot drive number

message:
    db "Helios | STAGE 1", 10, 13, 0 ; This is "Helios | STAGE 1\n\r\0"
disk_error:
    db "Extended disk services are not supported! Aborting...", 0

times 510 - ($ - $$) db 0 ; Pad the binary until it reaches 510 bytes
db 0x55 ; Then add these two bytes to make it bootable
db 0xAA