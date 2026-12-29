bits 64

LONG_MODE:
    mov rsp, 0x7C00 ; Init the 64 bit stack
    lea si, message64
    call print64

    .forever:
        mov edi, [framebuffer]
        mov eax, 0x00FF0000
        mov ecx, 1920 * 1080
        cld
        rep stosd

        jmp $

        call get_ps2_scancode64
        call get_ascii_from_scancode64

        movzx edi, al
        call putchar64

        jmp .forever ; Make sure we stay here forever for now

message64:
    db "We've entered long mode!!!!!!", 10, 0

%include "UTILS64.asm"