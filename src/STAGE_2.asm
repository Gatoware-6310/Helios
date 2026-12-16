bits 16
org 0x7E00

start:
    ; ax should still have the address
    mov [print], ax ; Save the address to print
    mov [boot_drive], dl ; Save the boot drive
    lea si, message
    call [print]


print:
    dw 0

boot_drive:
    db 0

message:
    db "HELIOS | STAGE 2", 10, 13, "HELLO!!!! I CAN WASTE AS MANY BYTES AS I WANT NOW!!!", 10, 13, 0