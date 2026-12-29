bits 32

VGA_START  equ 0xB8000
VGA_END  equ 0xB8F9F
VGA_SIZE equ VGA_END - VGA_START + 1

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

    cmp edi, 127
    ja .skip

    pushad

    lea eax, [font]
    imul edi, 10
    add eax, edi ; Get the glyph address

    movzx ebx, byte [eax] ; Get the glyph width
    inc eax ; Point to the first bitmap row

    mov edi, [framebuffer]
    add edi, [cursor]

    mov edx, 9 ; Number of rows in the glyph

    .row:
        mov cl, [eax] ; Get the current bitmap row
        mov ch, 10000b ; Start at the leftmost bit

        xor esi, esi ; Current column

        .column:
            test cl, ch ; Check if the pixel is set
            jz .skip_pixel

            mov dword [edi + esi * 4], 0x00FFFFFF

            .skip_pixel:
                shr ch, 1 ; Move to the next bit
                inc esi
                cmp esi, ebx
                jb .column

        movzx ecx, word [framebuffer_pitch]
        add edi, ecx ; Move down one pixel row

        inc eax ; Get the next bitmap row
        dec edx
        jnz .row

    ; Advance the cursor
    shl ebx, 2 ; Convert glyph width to bytes
    add ebx, 4 ; Add one pixel of spacing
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

    add eax, 10 ; Move down one line of text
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