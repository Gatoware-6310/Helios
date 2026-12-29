bits 64

; TAKES: edi: x, esi: y, edx: color
putpixel64:
    movzx eax, word [framebuffer_pitch]
    imul rax, rsi
    mov r8d, [framebuffer]
    add rax, r8
    mov dword [rax + rdi * 4], edx
    ret

; TAKES: edi (ASCII character)
putchar64:
    cmp edi, 10
    je nextline64

    cmp edi, 127
    ja .skip
    test edi, edi
    jz .skip

    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11

    lea rax, [font]
    imul edi, 10
    add rax, rdi
    movzx ebx, byte [rax]
    test ebx, ebx
    jz .done
    inc rax

    ; Wrap before drawing if the glyph would cross the right edge
    push rax
    mov eax, [cursor]
    movzx ecx, word [framebuffer_pitch]
    xor edx, edx
    div ecx
    lea edi, [ebx + 1]
    imul edi, FONT_SCALE * 4
    add edi, edx
    cmp edi, 1024 * 4
    jb .check_height
    call nextline64
    .check_height:
        mov eax, [cursor]
        xor edx, edx
        movzx ecx, word [framebuffer_pitch]
        div ecx
        cmp eax, 768 - 9 * FONT_SCALE
        jbe .fits
        call reset_cursor64
    .fits:
        pop rax

    movzx r8d, word [framebuffer_pitch]
    mov edi, [framebuffer]
    mov ecx, [cursor]
    add rdi, rcx
    mov edx, 9

    .row:
        mov cl, [rax]
        mov ch, 10000b
        xor esi, esi

        .column:
            test cl, ch
            jz .skip_pixel

            imul r9, rsi, FONT_SCALE * 4
            add r9, rdi
            mov r10d, FONT_SCALE

            .pixel_row:
                mov r11d, FONT_SCALE

                .pixel_column:
                    mov dword [r9], 0x00FFFFFF
                    add r9, 4
                    dec r11d
                    jnz .pixel_column

                sub r9, FONT_SCALE * 4
                add r9, r8
                dec r10d
                jnz .pixel_row

            .skip_pixel:
                shr ch, 1
                inc esi
                cmp esi, ebx
                jb .column

        imul r9, r8, FONT_SCALE
        add rdi, r9
        inc rax
        dec edx
        jnz .row

    inc ebx
    imul ebx, 4 * FONT_SCALE
    add dword [cursor], ebx

    imul eax, r8d, 768
    cmp dword [cursor], eax
    jb .done
    call reset_cursor64

    .done:
        pop r11
        pop r10
        pop r9
        pop r8
        pop rdi
        pop rsi
        pop rdx
        pop rcx
        pop rbx
        pop rax

    .skip:
        ret

reset_cursor64:
    mov dword [cursor], 0
    ret

get_ps2_scancode64:
    in al, 0x64
    test al, 1
    jz get_ps2_scancode64

    in al, 0x60
    test al, 0x80
    jnz get_ps2_scancode64
    ret

; TAKES: al (scancode)
get_ascii_from_scancode64:
    cmp al, 0x1C
    je .enter

    cmp al, 0x58
    ja .unsupported

    movzx ebx, al
    add rbx, scancode_to_ascii
    mov al, [rbx]
    ret

    .enter:
        call nextline64

    .unsupported:
        xor al, al
        ret

nextline64:
    mov eax, [cursor]
    movzx ecx, word [framebuffer_pitch]

    xor edx, edx
    div ecx

    add eax, 10 * FONT_SCALE
    imul eax, ecx
    mov [cursor], eax

    imul ecx, 768
    cmp eax, ecx
    jae reset_cursor64
    ret

print64:
    .loop:
        movzx edi, byte [rsi]
        test edi, edi
        jz .done

        cmp edi, 10
        je .enter

        call putchar64
        jmp .continue

        .enter:
            call nextline64

        .continue:
            inc rsi
            jmp .loop

    .done:
        ret
