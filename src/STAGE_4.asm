bits 64

LONG_MODE:
    mov rsp, 0x7C00

    mov word [0xB8000], 0x0F4C
    mov word [0xB8002], 0x0F4D

    jmp $