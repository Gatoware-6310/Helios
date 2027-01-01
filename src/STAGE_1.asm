bits 16 ; Tell NASM we're executing in 16 bit real mode
org 0x7C00 ; Tell NASM we're going to load into memory at 0x7C00

LOGO_BUFFER equ 0x20000 ; It's pretty stupid to do this in stage 1 but idc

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
        mov ah, 0x42 ; Extended disk reads
        mov dl, [boot_drive] ; Boot drive
        lea si, disk_address_packet ; Address to disk_address_packet
        ; ds should already be initialized, the int shouldn't clobber it but we'll use the stack to be safe
        push ds
        int 0x13 ; Disk services "syscall"
        pop ds
        jc .disk_read_error

        ; LOAD THE LOGO ASWELL
        mov ah, 0x42 ; Extended disk reads
        mov dl, [boot_drive]
        lea si, logo_firstpart_disk_address_packet
        push ds
        int 0x13 ; Disk services "syscall"
        pop ds
        jc .disk_read_error

        mov ah, 0x42 ; Extended disk reads
        mov dl, [boot_drive]
        lea si, logo_secondpart_disk_address_packet
        push ds
        int 0x13 ; Disk services "syscall"
        pop ds


        jc .disk_read_error ; Print and halt if there was an error
        
        ; Prepare to say goodbye to stage 1!
        mov dl, [boot_drive] ; Restore this
        lea ax, print ; Let's give stage 2 the address to our print utility (temporary?)
        push ax ; Save that
        lea ax, get_error ; Then give it get_error

        jmp 0x0000:0x7E00 ; Perform a far jump to stage 2 :)

    .disk_read_error:
        push ax

        lea si, disk_read_error ; We load the specific error message here
        call print ; Print!

        pop ax
        mov al, ah ; BIOS status is in AH, get_error converts AL
        lea di, error_code ; Put the buffer
        call get_error ; Get the error code

        mov si, di ; Put the thingy in the buffer
        call print

        jmp halt

    .error:
        lea si, disk_error
        call print
        jmp halt

halt:
    cli
    .hlt:
        hlt
        jmp .hlt

; UTILS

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

get_error: ; Quotient: al, error code buffer: di
    add di, 3 ; Put the address of the last byte of the memory address (null terminator)
    mov bl, 10 ; Set the divisor

    .loop:
        dec di ; Decrement the memory address
        xor ah, ah ; Clear the remainder before dividing
        
        div bl ; Divide, quotient is AL
        add ah, '0' ; Convert the remainder to a digit
        mov [di], ah ; Write the digit to the output buffer
        test al, al
        jnz .loop ; If the quotient isn't zero, loop

    ret       

error_code:
    dd 0

boot_drive:
    db 0 ; Define a single byte variable in memory to store the boot drive number

message:
    db "Helios | Stage 1", 10, 13, 0 ; This is "Helios | Stage 1\n\r\0"
disk_error:
    db "There was an error! Extended disks may not be supported.", 10, 13, 0
disk_read_error:
    db "There was an error with disk reading! Error code: ", 0

align 4
disk_address_packet:
    db 0x10 ; PACKET SIZE
    db 0x00 ; RESERVED
    dw 14 ; READ 14 SECTORS
    dw 0x7E00 ; DESTINATION OFFSET
    dw 0x0000 ; DESTINATION SEGMENT (0x7E00 is still in the first 64kib of ram so this is fine)
    dq 0x0000000000000001 ; STARTING LBA (we're starting at the first one)

; no idea if this'll fit
logo_firstpart_disk_address_packet:
    db 0x10 ; PACKET SIZE
    db 0x00 ; RESERVED
    dw 0x007F ; 127 sectors
    dw 0x0000 ; DESTINATION OFFSET
    dw LOGO_BUFFER / 16 ; cuz the actual address is outside of like yk
    dq 15 ; STARTING LBA, this should be the 12th probably

logo_secondpart_disk_address_packet:
    db 0x10 ; PACKET SIZE
    db 0x00 ; RESERVED
    dw 0x0010
    dw 0x0000 ; DESTINATION OFFSET
    dw (LOGO_BUFFER + 127 * 512) / 16 ; cuz the actual address is outside of like yk
    dq 15 + 127 ; STARTING LBA, this should be 12 + 127 cuz we read 127 the first time

times 510 - ($ - $$) db 0 ; Pad the binary until it reaches 510 bytes
db 0x55 ; Then add these two bytes to make it bootable
db 0xAA

