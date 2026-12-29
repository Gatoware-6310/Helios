bits 32

VGA_START  equ 0xB8000
VGA_END  equ 0xB8F9F
VGA_SIZE equ VGA_END - VGA_START + 1

FONT_SCALE equ 2

; TAKES: edi: x, esi: y, edx: color
putpixel:
    movzx eax, word [framebuffer_pitch]
    imul eax, esi ; Multiply Y by the pitch
    add eax, [framebuffer]
    mov dword [eax + edi * 4], edx
    ret

; TAKES: edi (ASCII character)

putchar:
    cmp edi, 0
    je .skip

    cmp edi, 10
    je nextline

    cmp edi, 127
    ja .skip

    pushad

    lea eax, [font]
    imul edi, 10
    add eax, edi ; Get the glyph address

    movzx ebx, byte [eax] ; Get the original glyph width
    inc eax ; Point to the first bitmap row

    ; Wrap before drawing if the glyph would cross the right edge
    push eax
    mov eax, [cursor]
    movzx ecx, word [framebuffer_pitch]
    xor edx, edx
    div ecx
    lea edi, [ebx + 1]
    imul edi, FONT_SCALE * 4
    add edi, edx
    cmp edi, 1024 * 4
    jb .check_height
    call nextline
    .check_height:
        mov eax, [cursor]
        xor edx, edx
        movzx ecx, word [framebuffer_pitch]
        div ecx
        cmp eax, 768 - 9 * FONT_SCALE
        jbe .fits
        call reset_cursor
    .fits:
        pop eax

    mov edi, [framebuffer]
    add edi, [cursor]

    mov edx, 9 ; Number of rows in the glyph

    .row:
        mov cl, [eax] ; Get the current bitmap row
        mov ch, 10000b ; Start at the leftmost bit

        xor esi, esi ; Current glyph column

        .column:
            test cl, ch
            jz .skip_pixel

            pushad ; Push every (general purpose) register

            imul esi, FONT_SCALE * 4
            add edi, esi ; Get the scaled pixel address

            mov edx, FONT_SCALE

            .pixel_row:
                mov ecx, FONT_SCALE
                mov esi, edi

                .pixel_column:
                    mov dword [esi], 0x00FFFFFF
                    add esi, 4
                    dec ecx
                    jnz .pixel_column

                movzx ecx, word [framebuffer_pitch]
                add edi, ecx

                dec edx
                jnz .pixel_row

            popad ; Pop every (general purpose) register

            .skip_pixel:
                shr ch, 1
                inc esi
                cmp esi, ebx
                jb .column

        movzx ecx, word [framebuffer_pitch]
        imul ecx, FONT_SCALE
        add edi, ecx ; Move down by the scaled row height

        inc eax
        dec edx
        jnz .row

    ; Advance the cursor
    inc ebx ; Add one pixel of spacing
    imul ebx, 4 * FONT_SCALE
    add dword [cursor], ebx

    movzx eax, word [framebuffer_pitch]
    imul eax, 768
    cmp dword [cursor], eax
    jb .done

    call reset_cursor

    .done:
        popad

    .skip:
        ret
reset_cursor:
    mov dword [cursor], 0
    ret

get_ps2_scancode:
    in al, 0x64 ; Get the status
    test al, 1 ; Check if there's data to read
    jz get_ps2_scancode

    in al, 0x60 ; Read the data

    test al, 0x80 ; Ignore break codes
    jnz get_ps2_scancode

    ret

; TAKES: al (scancode)
get_ascii_from_scancode:
    cmp al, 0x1C
    je .enter

    cmp al, 0x58
    ja .unsupported

    movzx ebx, al
    add ebx, scancode_to_ascii
    mov al, [ebx]
    ret

    .enter:
        call nextline

    .unsupported:
        xor al, al
        ret

nextline:
    mov eax, [cursor]
    movzx ecx, word [framebuffer_pitch]

    xor edx, edx
    div ecx ; Get the current pixel row

    add eax, 10 * FONT_SCALE ; Move down one line of text
    imul eax, ecx ; Convert back into a byte offset

    mov [cursor], eax

    imul ecx, 768
    cmp eax, ecx
    jae reset_cursor

    ret

print32: ; Basic print loop, uses C strings/null terminators
    .loop:
        movzx edi, byte [esi]
        cmp edi, 0
        je .done

        cmp edi, 10
        je .enter

        call putchar
        jmp .continue

        .enter:
            call nextline

        .continue:
            inc esi
            jmp .loop

    .done:
        ret

cursor:
    dd 0

scancode_to_ascii:
    db 0,    0x1B, '1',  '2',  '3',  '4',  '5',  '6'
    db '7',  '8',  '9',  '0',  '-',  '=',  0x08, 0x09
    db 'q',  'w',  'e',  'r',  't',  'y',  'u',  'i'
    db 'o',  'p',  '[',  ']',  0x0D, 0,    'a',  's'
    db 'd',  'f',  'g',  'h',  'j',  'k',  'l',  ';'
    db "'",  '`',  0,    '\',  'z',  'x',  'c',  'v'
    db 'b',  'n',  'm',  ',',  '.',  '/',  0,    '*'
    db 0,    ' ',  0,    0,    0,    0,    0,    0
    db 0,    0,    0,    0,    0,    0,    0,    '7'
    db '8',  '9',  '-',  '4',  '5',  '6',  '+',  '1'
    db '2',  '3',  '0',  '.',  0,    0,    0,    0
    db 0