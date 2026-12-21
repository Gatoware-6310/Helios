; WE STILL HAVE ACCESS TO: `boot_drive`, A VARIABLE IN MEMORY
bits 32

VGA_START  equ 0xB8000
VGA_END  equ 0xB8F9F
VGA_SIZE equ VGA_END - VGA_START + 1

protected_mode:
    mov ax, DATA_SEGMENT ; Initialize all the segment registers with the pointer to the data descriptor in the GDT
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    mov esp, 0x7C00 ; Initialize the 32 bit stack

    mov ax, [boot_drive]

    call clear_screen

    lea si, in_protected_mode_message
    call print32

    jmp $ ; Make sure we stay here forever for now

putchar:
    or edi, 0x0F00 ; Set the foreground and background with a bitwise op trick

    mov eax, [cursor] ; Put the cursor's value into eax
    mov word [eax], di ; Move the value of edi 
    add dword [cursor], 2 ; Increment the value of the cursor, we have to do this by two because each character is a word

    cmp dword [cursor], VGA_END
    jae reset_cursor ; We're retting anyway
    ret

reset_cursor:
    mov dword [cursor], 0xB8000
    ret

clear_screen:
    call reset_cursor ; Reset the cursor first
    mov ecx, VGA_SIZE ; Set ecx to the size

    .loop:
        mov edi, ' ' ; Set it to just a space
        call putchar ; Call this

        dec ecx ; If we've gone through everytyihng, yeah
        jnz .loop

    call reset_cursor ; Reset the cursor once we're done
    ret

print32: ; Basic print loop, uses C strings/null terminators
    .loop:
        movzx di, byte [si] ; movzx resets leftover bits
        cmp di, 0
        je .done
        call putchar

        inc si
        jmp .loop
    .done:
        ret

in_protected_mode_message:
    db "Helios | Stage 3. We are now in 32 bit protected mode! Nothing has really been implemented in this mode yet.", 0

cursor:
    dd VGA_START