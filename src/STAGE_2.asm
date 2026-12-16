bits 16
org 0x7E00

start:
    ; ax should still have the address
    lea si, message
    call ax

message:
    db "HELIOS | STAGE 2", 10, 13, "HELLO!!!! I CAN WASTE AS MANY BYTES AS I WANT NOW!!!", 10, 13, 0