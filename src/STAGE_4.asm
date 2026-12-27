bits 64

LONG_MODE:
    mov rsp, 0x7C00 ; Init the 64 bit stack
    lea si, message64
    call print64
    jmp $

message64:
    db "We've entered long mode!!!!!!", 10, 0

%include "UTILS64.asm"