bits 64

; TAKES: rdi: x, rsi: y, edx: color
putpixel64: ; 0
    movzx eax, word [framebuffer_pitch]
    imul rax, rsi
    mov r8d, [framebuffer]
    add rax, r8
    mov dword [rax + rdi * 4], edx
    ret

; TAKES: edi, function
getfunctionaddresses: ; 1
    test edi, edi
    jz .zero
    cmp edi, 1
    je .one
    cmp edi, 2
    je .two
    cmp edi, 3
    je .three
    cmp edi, 4
    je .four
    cmp edi, 5
    je .five
    cmp edi, 6
    je .six
    cmp edi, 7
    je .seven
    cmp edi, 8
    je .eight
    cmp edi, 9
    je .nine
    cmp edi, 10
    je .ten
    cmp edi, 11
    je .eleven
    cmp edi, 12
    je .twelve

    xor eax, eax ; Good practice, don't catfish the caller
    ret

    .zero:
        lea rax, putpixel64
        ret
    .one:
        lea rax, getfunctionaddresses
        ret
    .two:
        lea rax, putchar64
        ret
    .three:
        lea rax, reset_cursor64
        ret
    .four:
        lea rax, get_ps2_scancode64
        ret
    .five:
        lea rax, get_ascii_from_scancode64
        ret
    .six:
        lea rax, nextline64
        ret
    .seven:
        lea rax, print64
        ret
    .eight:
        lea rax, dispatcher
        ret
    .nine:
        lea rax, text_width
        ret
    .ten:
        lea rax, strlen
        ret
    .eleven:
        lea rax, get_framebuffer_address
        ret
    .twelve:
        lea rax, clear_screen
        ret


; TAKES: dil (ASCII character)
putchar64: ; 2
    movzx edi, dil

    cmp edi, 10
    je nextline64 ; This will ret anyway

    cmp edi, 127
    ja .skip
    test edi, edi
    jz .skip

    push rbx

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
        pop rbx

    .skip:
        ret


reset_cursor64: ; 3
    mov dword [cursor], 0
    ret


get_ps2_scancode64: ; 4
    in al, 0x64
    test al, 1
    jz get_ps2_scancode64

    in al, 0x60
    test al, 0x80
    jnz get_ps2_scancode64
    ret


; TAKES: dil (scancode)
get_ascii_from_scancode64: ; 5
    cmp dil, 0x1C
    je .enter

    cmp dil, 0x58
    ja .unsupported

    push rbx ; We need to save rbx
    movzx ebx, dil
    add rbx, scancode_to_ascii
    mov dil, [rbx]
    pop rbx

    mov al, dil ; Make sure we're systemv abi conformant! returns are in al
    ret

    .enter:
        call nextline64

    .unsupported:
        xor al, al
        ret


nextline64: ; 6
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


; TAKES: rdi (must be null terminated)
print64: ; 7
    push rbx
    mov rbx, rdi

    .loop:
        movzx edi, byte [rbx]
        test edi, edi
        jz .done

        call putchar64
        inc rbx
        jmp .loop

        ; Putchar handles enters now

    .done:
        pop rbx
        ret


; TAKES: rax, function
dispatcher: ; 8
    test rax, rax
    jz .zero
    cmp rax, 1
    je .one
    cmp rax, 2
    je .two
    cmp rax, 3
    je .three
    cmp rax, 4
    je .four
    cmp rax, 5
    je .five
    cmp rax, 6
    je .six
    cmp rax, 7
    je .seven
    cmp rax, 8
    je .eight
    cmp rax, 9
    je .nine
    cmp rax, 10
    je .ten
    cmp rax, 11
    je .eleven
    cmp rax, 12
    je .twelve

    xor eax, eax
    ret

    .zero:
        jmp putpixel64
    .one:
        jmp getfunctionaddresses
    .two:
        jmp putchar64
    .three:
        jmp reset_cursor64
    .four:
        jmp get_ps2_scancode64
    .five:
        jmp get_ascii_from_scancode64
    .six:
        jmp nextline64
    .seven:
        jmp print64
    .eight:
        lea rax, dispatcher
        ret
    .nine:
        jmp text_width
    .ten:
        jmp strlen
    .eleven:
        jmp get_framebuffer_address
    .twelve:
        jmp clear_screen


; TAKES: rdi (must be null terminated)
; RETURNS: rax (width in pixels)
text_width: ; 9
    xor eax, eax
    lea r8, [font]

    .loop:
        movzx ecx, byte [rdi]
        test ecx, ecx
        jz .done

        inc rdi
        cmp ecx, 10
        je .done
        cmp ecx, 127
        ja .loop

        imul ecx, 10
        movzx edx, byte [r8 + rcx]
        test edx, edx
        jz .loop

        inc edx
        add rax, rdx
        jmp .loop

    .done:
        test rax, rax
        jz .ret
        dec rax ; Don't include spacing after the last character
        imul rax, FONT_SCALE

    .ret:
        ret


strlen: ; 10
    xor rax, rax

    .loop:
        cmp byte [rdi], `\0`
        je .done
        inc rdi
        inc rax
        jmp .loop

    .done:
        ret


; RETURNS: rax (framebuffer address)
get_framebuffer_address: ; 11
    mov eax, [framebuffer]
    ret


; TAKES: edi (color)
clear_screen: ; 12
    mov eax, edi
    mov edi, [framebuffer]
    movzx ecx, word [framebuffer_pitch]
    imul ecx, 768
    shr ecx, 2
    cld
    rep stosd
    jmp reset_cursor64