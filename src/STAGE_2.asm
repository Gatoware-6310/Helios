bits 16
org 0x7E00

E820_buffer equ 0xE000
E820_buffer_len equ 0x1000
E820_max_entries equ E820_buffer_len / 24

start:
    ; ax should still have the address to the print function
    mov [get_error], ax ; Save the address to get_error
    pop ax ; Pop the print address back into ax
    mov [print], ax ; Save the address to print
    mov [boot_drive], dl ; Save the boot drive
    lea si, message
    call [print]

    xor ax, ax ; Prepare the extra segment register
    mov es, ax

    mov di, E820_buffer

    xor ebx, ebx ; Continuation token
    get_map:
        mov eax, 0xE820 ; Select the memory map function (we're using 32 bit registers)
        mov ecx, 24 ; Maximum length of a memory map entry
        mov edx, 0x534D4150 ; SMAP signature, we have to verify this is the same after calling
        
        mov dword [es:di + 20], 1 ; Always add the "valid" bit at the very end for compatibility
        int 0x15 ; The interrupt will overwrite that compatibility thing if it can
        
        jc .failure_error ; Jump if the carry flag is set (meaning E820 failed)
        
        cmp eax, 0x534D4150 ; Make sure the smap flag is correct
        jne .smap_error

        add di, 24 ; Increment di to prepare for the next call

        test ebx, ebx ; Loop if the continuation token is zero
        jnz get_map


        mov ah, 0x24 ; A20 management
        mov al, 0x02 ; Query status
        int 0x15 ; int!

        jc .a20_error ; Jump if there's a problem immediately

        test ah, ah ; Make sure the error code is zero, jump if not
        jnz .a20_error

        ; Check if the A20 line is enabled
        cmp al, 1
        je .already_enabled

        ; Enable it
        mov ah, 0x24
        mov al, 0x01 ; Enable A20
        int 0x15

        jc .a20_error ; Check for errors
        test ah, ah
        jnz .a20_error

        jmp .enabled

        .a20_error:
            lea si, a20_failure ; Print the prefix's prefix
            call [print]

            lea si, error_code_message
            call [print] ; Print the prefix

            mov al, ah ; Put the byte we're converting
            lea di, error_code ; Put the buffer
            call [get_error] ; Convert

            mov si, di ; Same routine as before
            call [print]
            jmp forever

        .already_enabled:
            lea si, a20_enabled
            call [print]
        .enabled:
            ; TODO: Add the GDT
            

        jmp forever ; Fall through and skip the errors, go to the next task

        .failure_error:
            lea si, e820_failure ; Tell the user what went wrong
            call [print]

            lea si, warning ; Tell the user that we won't be moving to stage 3
            call [print]
            jmp forever
        .smap_error:
            lea si, smap_failure
            call [print]

            lea si, warning
            call [print] 
            jmp forever

    forever:
        lea si, print_message ; Print this before going forever
        call [print]

        lea si, test_message
        mov cx, 11
        call print_with_len

        .loop:
            mov ah, 0x00 ; Read a key (blocking)
            int 0x16 ; Keyboard services

            cmp ah, 0x1C ; This is the hardware code for enter, we should print \n\r if we get this
            jne .skip
            
            lea si, newline
            call [print]
            jmp .loop

            .skip:
                mov [curr_char], al
                lea si, curr_char
                call [print]
                jmp .loop

print:
    dw 0
get_error:
    dw 0

print_with_len: ; Requires: cx as the length, si as the address
    mov ah, 0x0E ; BIOS Teletype Output function
    mov al, [si] ; Character to print

    test cx, cx ; Make sure the length isn't 0, jump back if so
    jz .done

    mov bh, 0 ; Page number
    mov bl, 0xFF ; Color
    int 0x10 ; Video services

    dec cx ; Decrement the counter
    inc si ; Increment the address to print the next character
    jmp print_with_len ; Loop

    .done:
        ret

test_message:
    db "Hello! test"

curr_char:
    dw 0 ; 2 bytes

boot_drive:
    db 0

error_code:
    dd 0

message:
    db "Helios | Stage 2", 13, 10, 13, 10, 0

e820_failure:
    db "E820 failed or is unsupported!", 13, 10, 0

smap_failure:
    db "An invalid SMAP signature was returned!", 13, 10, 0

a20_failure:
    db "A20 failed or is unsupported!", 13, 10, 0

error_code_message:
    db "Error code: ", 0

a20_enabled:
    db "A20 was already enabled!", 13, 10, 0

warning:
    db 13, 10, "Helios will not attempt to get to stage 3.", 13, 10, 0

print_message:
    db 13, 10, "Try Typing something!", 13, 10, 13, 10, 0

newline:
    db 13, 10, 0