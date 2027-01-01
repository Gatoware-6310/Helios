bits 64
org 0x100000

start:
    pop rax
    mov rbx, rax ; Save dispatcher address

    ; Clear screen to black
    mov eax, 12
    xor edi, edi
    call rbx

    ; Print "Hi"
    mov eax, 7
    lea rdi, [rel message]
    call rbx

    mov rax, 0xCAFEBABEDEADBEEF
    cli
    .halt:
        hlt
        jmp .halt

message db "Hi", 0

times 32 * 1024 * 1024 - ($ - $$) db 0xAB