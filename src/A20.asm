bits 16

checkA20: ; Returns 1 in ax if A20 is enabled, 0 if not
    pushf ; Save the flags, so we can restore the interrupt flag later
    cli ; We don't want an interrupt while we're changing memory
    push ds
    push es
    push bx

    xor ax, ax
    mov ds, ax
    dec ax
    mov es, ax ; es is now 0xFFFF

    ; These two addresses are exactly 1 MiB apart (0x500 and 0x100500)
    ; If A20 is disabled, the second address just wraps back around to 0x500
    mov bl, [0x500] ; Save the original bytes first
    mov bh, [es:0x510]

    mov byte [0x500], 0
    mov byte [es:0x510], 0xFF ; Write something different to the second address

    xor ax, ax ; Assume A20 is disabled
    cmp byte [0x500], 0xFF ; Did writing to the second address change the first one too?
    je .restore
    inc ax ; Nope! They're two different addresses

    .restore:
        mov [es:0x510], bh ; Restore the second byte first in case the addresses are the same
        mov [0x500], bl
        pop bx
        pop es
        pop ds

%ifdef HELIOS_DEMO_A20_FAILURE
        xor ax, ax ; For the website demo only, act like A20 is still disabled after every attempt
%endif

        popf
        ret

enableA20: ; Call this if checkA20 tells us it's disabled
    ; Try the BIOS method first, but don't just assume that it worked
    pushf
    pushad ; Some BIOSes might modify our registers
    push ds
    push es
    mov ax, 0x2401 ; Enable A20
    int 0x15
    pop es
    pop ds
    popad
    popf

    call waitA20
    test ax, ax
    jnz .done

    ; Try the fast A20 gate instead (system control port A)
    in al, 0x92
    cmp al, 0xFF ; The port might not exist
    je .keyboard
    or al, 1 << 1 ; Set the A20 bit
    and al, 0xFE ; Make sure bit 0 is clear, otherwise we might reset the CPU!
    out 0x92, al

    call waitA20
    test ax, ax
    jnz .done

    .keyboard:
        call enableA20Keyboard ; Last resort!
        call waitA20 ; Check it one last time

    .done:
        ret

waitA20: ; Give the hardware a little bit of time to enable it, but don't loop forever
    push cx
    mov cx, 256

    .loop:
        call checkA20
        test ax, ax
        jnz .done
        loop .loop

    .done:
        pop cx
        ret

enableA20Keyboard:
    pushf
    cli ; Don't have the BIOS reading from the keyboard controller while we're using it
    push bx
    push cx

    call waitA20Input
    jc .done
    mov al, 0xAD ; Disable the keyboard temporarily so we don't read a scancode instead
    out 0x64, al

    call waitA20Input
    jc .restore

    mov cx, 0 ; 65536 attempts, just make sure we don't get stuck here
    .flush:
        in al, 0x64
        test al, 1 ; Is there still data in the output buffer?
        jz .read
        in al, 0x60 ; Get rid of any leftover data
        loop .flush
        jmp .restore

    .read:
        mov al, 0xD0 ; Tell the controller we want to read its output port
        out 0x64, al
        call waitA20Output
        jc .restore
        mov bl, al ; Save the value of the output port

        call waitA20Input
        jc .restore
        mov al, 0xD1 ; Now tell it we're writing to its output port
        out 0x64, al

        call waitA20Input
        jc .restore
        mov al, bl
        or al, 3 ; Set bit 1 (A20) and keep bit 0 set so we don't reset the CPU
        out 0x60, al ; Write the new value to the output port

    .restore:
        call waitA20Input
        jc .done
        mov al, 0xAE ; Enable the keyboard again, even if one of the steps failed
        out 0x64, al
        call waitA20Input

    .done:
        pop cx
        pop bx
        popf
        ret

waitA20Input: ; Wait for the controller's input buffer to be empty before writing to it
    mov cx, 0

    .loop:
        in al, 0x64
        test al, 1 << 1
        jz .ready
        loop .loop

    stc ; We timed out, set the carry flag to tell the caller
    ret

    .ready:
        clc
        ret

waitA20Output: ; Wait for the controller to give us data (returns it in al)
    mov cx, 0

    .loop:
        in al, 0x64
        test al, 1 ; Is there data for us to read?
        jz .next

        test al, 1 << 5 ; If it came from the mouse we don't want it
        jnz .mouse
        in al, 0x60
        clc
        ret

    .mouse:
        in al, 0x60 ; Get rid of it
    .next:
        loop .loop

    stc
    ret
