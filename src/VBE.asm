bits 16

initFramebuffer:
    xor ax, ax
    mov es, ax ; Set the segment to 0
    
    lea di, vbe_info

    mov ah, 0x4F ; VBE (VESA BIOS Extensions)
    xor al, al
    int 0x10 ; Video services interrupt

    cmp ax, 0x004F ; If ax becomes this, VBE is supported!
    jne .vbe_unsupported

    lea si, vbe_supported_message
    call [print]

    ; lea si, vbe_info
    ; call [print]

    lfs si, [vbe_info + 0x0E] ; This loads a 32 bit pointer to an array of the video modes, segment (fs): offset 0x10, offset/pointer: offset 0x0E
    .loop:
        xor ax, ax
        mov es, ax ; Set the segment to 0

        mov ah, 0x4F
        mov al, 0x01 ; Return VBE information call, 0x4F01
        mov cx, [fs:si]
        cmp cx, 0xFFFF ; Check if we're at the end of the list
        je .no_suitable_mode

        lea di, mode_info ; Give it a 256 byte buffer

        push fs ; Save loop registers
        push si

        int 0x10 ; int!
        
        cmp ax, 0x004F
        jne .mode_info_returning_didnt_work ; Make sure that returning mode info works

        ; Pop em back
        pop si
        pop fs
    
        ; I suppose the first byte tells us if it's supported, linear, and if it's a graphics mode or a text mode
        test word [mode_info], 1 ; Check the first bit, check if it's supported
        jz .continue_loop

        test word [mode_info], 1 << 4 ; Check the fourth bit, if it's a graphics mode
        jz .continue_loop

        test word [mode_info], 1 << 7 ; Check the seventh bit, if it's linear
        jz .continue_loop

        cmp word [mode_info + 0x12], 1024 ; Check the horizontal resolution (we're targetting 1024x768 for now)
        jne .continue_loop

        cmp word [mode_info + 0x14], 768 ; Vertical
        jne .continue_loop

        cmp byte [mode_info + 0x19], 32 ; Check bits per pixel
        jne .continue_loop

        cmp byte [mode_info + 0x1B], 6 ; Memory model, we just want 6 (direct color)
        jne .continue_loop

        ; If we've got here, we have a proper framebuffer!!!
        mov eax, [mode_info + 0x28] ; Framebuffer pointer offset
        mov [framebuffer], eax ; The framebuffer!!!!!!!

        mov ax, [mode_info + 0x10] ; Save this aswell, important
        mov [framebuffer_pitch], ax

        lea si, IT_WORKED
        call [print]

        mov bx, cx ; Move the mode into here
        or bx, 1 << 14 ; Make sure it's a linear framebuffer by setting this bit

        mov ah, 0x4F ; Set VBE mode, enabling the framebuffer!!!
        mov al, 0x02
        int 0x10

        cmp ax, 0x004F ; Make sure this worked
        jne .enabling_didnt_work
        ret

        .continue_loop
            add si, 2 ; Increment the pointer by 2, every mode is a word
            dec bx ; loop
            jne .loop

    jmp $

    .vbe_unsupported:
        lea si, vbe_unsupported_message
        call [print]
        jmp $
    .mode_info_returning_didnt_work:
        lea si, mode_info_returning_didnt_work_message
        call [print]
        jmp $
    .enabling_didnt_work:
        lea si, enabling_didnt_work_message
        call [print]
        jmp $
    .no_suitable_mode:
        lea si, no_suitable_mode_message
        call [print]
        jmp $
    
vbe_info: ; Define a 512 byte buffer
    db "VBE2" ; This tells the bios we need VBE2 information
    times 508 db 0

mode_info:
    times 256 db 0

vbe_unsupported_message:
    db "Helios cannot get/enable the framebuffer, or cannot find a suitable mode!", 13, 10, 0

vbe_supported_message:
    db "Preparing to get the framebuffer...", 13, 10, 0

enabling_didnt_work_message:
    db "Enabling the new mode didn't work for some reason :(", 13, 10, 0

no_suitable_mode_message:
    db "There was no suitable mode :(", 13, 10, 0

mode_info_returning_didnt_work_message:
    db "Returning the mode info didn't work :(", 13, 10, 0

IT_WORKED:
    db "IT WORKED!!!!", 13, 10, 0