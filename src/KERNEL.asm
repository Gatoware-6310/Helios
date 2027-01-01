bits 64
org 0x100000

start:
    mov rax, 0xCAFEBABEDEADBEEF
    cli
    .halt:
        hlt
        jmp .halt

    times 32 * 1024 * 1024 - ($ - $$) db 0xAB
