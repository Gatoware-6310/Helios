bits 64

; Basically everything here is useless until i port it to the framebuffer
; TODO: do that

putchar64:
    or edi, 0x0F00 ; Set the foreground and background with a bitwise op trick

    cmp edi, 0x0F00
    je .skip

    mov eax, [cursor] ; Put the cursor's value into eax
    mov word [rax], di ; Move the value of edi
    add dword [cursor], 2 ; Increment the value of the cursor, we have to do this by two because each character is a word

    cmp dword [cursor], VGA_END
    jae reset_cursor64 ; We're resetting anyway

    .skip:
        call set_hardware_cursor64 ; So much stuff every char ahhhhhhhh but I guess that's what the interrupt did anyway

    ret

reset_cursor64:
    mov dword [cursor], 0xB8000
    call set_hardware_cursor64
    ret

set_hardware_cursor64:
    mov ebx, [cursor]
    sub ebx, VGA_START ; Turn ebx into a character offset instead of a byte address
    shr ebx, 1 ; Divide by 2 because every character is two bytes

    mov dx, 0x3D4 ; CRT controller register select
    mov al, 0x0E ; Select the high byte
    out dx, al ; Send the value, basically tell it we're gonna write to the high byte

    inc dx ; Increment the address, selecting the data writing mode basically
    mov al, bh ; Write the high bytes of bx
    out dx, al ; Output!

    dec dx ; Back to the register select
    mov al, 0x0F ; Select the low byte
    out dx, al ; Tell it we're writing the low byte

    inc dx ; Back to data writing mode
    mov al, bl ; Move the low bytes of bx
    out dx, al ; Output!

    ret ; return

clear_screen64:
    call reset_cursor64 ; Reset the cursor first
    mov ecx, VGA_SIZE / 2 ; Set ecx to the size, divide it by two because VGA_SIZE measures bytes, not characters (every character is 2 bytes)

    .loop:
        mov edi, ' ' ; Set it to just a space
        call putchar64 ; Call this

        dec ecx ; If we've gone through everything, yeah
        jnz .loop

    call reset_cursor64 ; Reset the cursor once we're done
    ret

get_ps2_scancode64:
    in al, 0x64 ; Get the status
    test al, 1 ; Check bit 0 of the status to ensure that there's data to read
    jz get_ps2_scancode64 ; Loop if not (this is a blocking function)

    in al, 0x60 ; Check the data if there is data to read

    ; Ignore the break codes for now (whenever you release a key, it's also a scancode)
    test al, 0x80 ; Check if bit 7 is set
    jnz get_ps2_scancode64 ; Return back here

    ret

get_ascii_from_scancode64: ; TAKES: al (scancode)
    cmp al, 0x1C
    je .enter

    cmp al, 0x58
    ja .invalid

    movzx ebx, al
    add rbx, scancode_to_ascii
    mov al, [rbx]

    ret

    .enter:
        call nextline64

    .invalid:
        mov al, 0x00 ; Return nothing
        ret

nextline64:
    mov eax, [cursor]
    sub eax, VGA_START

    xor edx, edx
    mov ecx, 160
    div ecx ; edx is now the byte offset within current row

    mov eax, 160
    sub eax, edx
    add [cursor], eax

    cmp dword [cursor], VGA_END
    jae reset_cursor64

    ret

print64: ; Basic print loop, uses C strings/null terminators
    .loop:
        movzx edi, byte [rsi] ; movzx resets leftover bits
        cmp edi, 0
        je .done
        cmp edi, 10
        je .enter

        jmp .continue

        .enter:
            call nextline64
            mov edi, 0
        .continue:
            call putchar64

        inc rsi
        jmp .loop
    .done:
        ret