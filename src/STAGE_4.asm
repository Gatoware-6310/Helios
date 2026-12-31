bits 64

LOGO_BUFFER equ 0x20000
LOGO_PALETTE equ LOGO_BUFFER
LOGO_PIXELS equ LOGO_BUFFER + 20

LOGO_WIDTH equ 270
LOGO_HEIGHT equ 270
LOGO_LEN equ LOGO_WIDTH * LOGO_HEIGHT

LONG_MODE:
    mov rsp, 0x7C00 ; Init the 64 bit stack

    .forever:
        ; Fill the framebuffer with the background color of the logo
        mov edi, [framebuffer] ; Put the base pointer in edi
        mov eax, 0x00353465 ; Put the color we want to fill here
        mov ecx, 1024 * 768 ; And the count
        cld ; Make it start from the start and go up by 4 (store string double word)
        rep stosd ; Now it'll basically do mov [edi], eax; add edi, 4

        ; framebuffer + y * pitch + x * 4
        mov edi, [framebuffer]
        movzx eax, word [framebuffer_pitch]
        imul eax, 249
        add rdi, rax
        add rdi, 377 * 4

        ; So we have to start at rdi
        mov rsi, LOGO_PALETTE
        mov rbx, LOGO_PIXELS

        mov edx, 270 ; Number of rows
        .logo_loop:
            mov ecx, 270
            .row_loop:

                xor rax, rax
                mov al, [rbx] ; Read the palette index

                imul rax, 4 ; Multiply the index by 4
                add rax, rsi ; Add the base address to get a pointer to the actual color

                mov eax, [rax] ; Read the actual 32-bit colour
                mov [rdi], eax ; Write it to the framebuffer

                inc rbx ; Next pixel from the logo
                add rdi, 4 ; Next framebuffer pixel/pointer to write to

                dec ecx
                jnz .row_loop
                
            movzx eax, word [framebuffer_pitch]
            sub eax, 270 * 4
            add rdi, rax

            dec edx
            jnz .logo_loop
        
            lea rdi, message64
            call print64


        lea rdi, lastmessage
        call print64

        .loop:
            call get_ps2_scancode64
            mov dil, al
            
            call get_ascii_from_scancode64
            mov dil, al

            mov rax, 2
            call dispatcher ; Testing this out

        jmp .loop ; Make sure we stay here forever for now

message64:
    db "We've entered long mode!!!!!!", 10, 0
lastmessage:
    db "We've gotta do a lot of stuff until kernel loading, so chill here for a bit and use your keyboard! :) Enjoy the new font!", 10, 10, 0
%include "UTILS64.asm"