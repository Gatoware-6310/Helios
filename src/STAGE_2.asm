bits 16
org 0x7E00

start:
    ; ax should still have the address
    mov [print], ax ; Save the address to print
    mov [boot_drive], dl ; Save the boot drive
    lea si, message
    call [print]

    forever:
        mov ah, 0x00 ; Read a key (blocking)
        int 0x16 ; Keyboard services

        mov [curr_char], al
        lea si, curr_char
        call [print]
        jmp forever



print:
    dw 0

curr_char:
    dw 0 ; 2 bytes

boot_drive:
    db 0

message:
    db "Helios | Stage 2", 10, 13, "HELLO FROM STAGE 2!!!! Try Typing something!", 10, 13, 0