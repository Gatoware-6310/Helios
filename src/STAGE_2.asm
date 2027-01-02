bits 16
org 0x7E00

BOOT_PARAMS equ 0x90000 ; Linux stuff
BOOT_PARAMS_SIZE equ 0x1000

E820_BUFFER equ BOOT_PARAMS + 0x2D0
E820_COUNT equ BOOT_PARAMS + 0x1E8

CODE_SEGMENT equ gdt_code_descriptor - gdt_start
DATA_SEGMENT equ gdt_data_descriptor - gdt_start
CODE64_SEGMENT equ gdt_code64_descriptor - gdt_start ; We'll use this in stage 3 and 4
CODE16_SEGMENT equ gdt_code16_descriptor - gdt_start

kernel_sector_buffer equ 0x40000

INITRAMFS_ADDRESS equ 0x02000000 ; 32 MiB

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

    ; CHECK FOR OTHER BOOTLOADERS BEFORE DOING ANY MORE WORK
    mov dl, 0x80
    .loop:
        cmp dl, [boot_drive]
        je .next_disk

        mov ah, 0x42
        lea si, bootloader_dap
        mov word [bootloader_dap + 2], 1 ; Reset this, apparently some buggy bios implementations change the sector count
        push dx ; Save this
        int 0x13
        pop dx

        jc .next_disk

        ; Read was successful!
        cmp word [bootloader_check_buffer + 510], 0xAA55 ; Check if it's bootable
        je .bootloader_found
        jmp .next_disk

        .bootloader_found:
            mov bx, [bootable_disk_count] ; Packed array
            mov [array_of_bootable_disks + bx], dl
            inc word [bootable_disk_count]

        .next_disk:
            inc dl ; This will overflow if it's already 0xFF
            jnz .loop
        
    cmp word [bootable_disk_count], 0
    je .skip ; I think this works

    movzx eax, word [bootable_disk_count] ; Tell the user how many were found
    call number_to_ascii
    call [print]
    lea si, blank_were_found
    call [print]

    lea si, continue_helios
    call [print]

    mov bx, [bootable_disk_count]

    .other_loop:
        dec bx
        push bx

        ; Print the option number
        movzx eax, word [bootable_disk_count]
        sub ax, bx
        call number_to_ascii
        call [print]

        lea si, option_separator
        call [print]

        pop bx
        push bx

        ; Print the BIOS disk number
        movzx eax, byte [array_of_bootable_disks + bx]
        call number_to_ascii
        call [print]

        lea si, newline
        call [print]

        pop bx
        test bx, bx
        jnz .other_loop

    .select:
        lea si, wouldyouliketo
        call [print]

        mov word [selected_option], 0

        .read_key:
            xor ah, ah
            int 0x16

            cmp al, 13 ; Enter
            je .validate

            cmp al, '0'
            jb .read_key
            cmp al, '9'
            ja .read_key

            ; Convert ASCII to a number
            movzx bx, al
            sub bx, '0'

            mov ax, [selected_option]
            imul ax, 10
            jo .select
            add ax, bx
            jc .select

            cmp ax, [bootable_disk_count]
            ja .read_key

            mov [selected_option], ax

            ; Echo the character
            mov ax, bx
            add al, '0'
            mov ah, 0x0E
            xor bh, bh
            int 0x10

            jmp .read_key

        .validate:
            lea si, newline
            call [print]

            mov bx, [selected_option]
            test bx, bx
            jz .skip

            ; Convert the option number to the array index
            mov ax, [bootable_disk_count]
            sub ax, bx
            mov bx, ax

            mov dl, [array_of_bootable_disks + bx]

            ; DL contains the selected BIOS disk number
            mov ah, 0x42
            lea si, chainload_dap

            push dx
            int 0x13
            pop dx

            jc disk_read_failure

            ; Restore the initial real mode environment
            cli
            xor ax, ax
            mov ds, ax
            mov es, ax
            mov ss, ax
            mov sp, 0x7C00
            cld
            sti

            ; Jump to the bootable disk!!!
            jmp 0x0000:0x7C00
    .skip:
    mov ax, 0x9000
    mov es, ax ; The segment boot params would be in
    mov di, 0x2D0

    mov bx, 0x0FFF
    .zero_boot_params:
        mov byte [es:bx], 0
        dec bx
        cmp bx, 0xFFFF
        jne .zero_boot_params

    xor ebx, ebx ; Continuation token
    get_map:
        mov eax, 0xE820 ; Select the memory map function (we're using 32 bit registers)
        mov ecx, 20 ; Maximum length of a memory map entry
        mov edx, 0x534D4150 ; SMAP signature, we have to verify this is the same after calling
        
        int 0x15 ; The interrupt will overwrite that compatibility thing if it can
        
        jc .failure_error ; Jump if the carry flag is set (meaning E820 failed)
        
        cmp eax, 0x534D4150 ; Make sure the smap flag is correct
        jne .smap_error

        add di, 20 ; Increment di to prepare for the next call
        inc byte [es:0x1E8] ; Increment the E820 entry count

        test ebx, ebx ; Loop if the continuation token is zero
        jnz get_map

        xor ax, ax
        mov es, ax ; Restore ES

        call checkA20 ; Check the actual A20 line, not all BIOSes support querying it with int 0x15
        test ax, ax
        jnz .already_enabled

        call enableA20 ; Try a few different ways of enabling it
        test ax, ax ; Make sure it actually worked
        jz .a20_error

        lea si, a20_now_enabled
        call [print]
        jmp .enabled

        .a20_error:
            lea si, a20_failure
            call [print]

            lea si, warning
            call [print]
            jmp forever

        .already_enabled:
            lea si, a20_enabled
            call [print] ; And fall through
        .enabled:
            ; Load the kernel metadata
            mov ah, 0x42 ; Extended disk reads
            mov dl, [boot_drive]
            lea si, kernel_metadata_dap
            push ds
            int 0x13 ; Disk services "syscall"
            pop ds
            jc disk_read_failure
            
            cmp byte [kernel_metadata + 8], 1 ; Linux
            jne .kernel_ready

            ; Read the first two sectors of the original bzImage
            cmp dword [kernel_metadata], 2
            jb .invalid_linux
            mov word [kernel_dap + 2], 2
            mov ah, 0x42
            mov dl, [boot_drive]
            lea si, kernel_dap
            push ds
            int 0x13
            pop ds
            jc disk_read_failure

            push ds
            mov ax, 0x4000
            mov ds, ax
            cmp word [0x1FE], 0xAA55
            jne .invalid_linux_header
            cmp dword [0x202], 0x53726448 ; HdrS
            jne .invalid_linux_header
            cmp word [0x206], 0x020A
            jb .invalid_linux_header
            test byte [0x211], 1 ; Loaded high
            jz .invalid_linux_header

            ; Copy the setup header, leaving the E820 map intact
            mov ax, 0x9000
            mov es, ax
            mov si, 0x1F1
            mov di, si
            movzx cx, byte [0x201]
            add cx, 0x202 - 0x1F1
            cld
            rep movsb

            movzx eax, byte [0x1F1] ; Number of setup sectors
            test eax, eax
            jnz .setup_count_ready
            mov eax, 4
            .setup_count_ready:
                inc eax ; Include the boot sector
                pop ds
                xor dx, dx
                mov es, dx

                cmp eax, [kernel_metadata]
                jae .invalid_linux
                add dword [kernel_dap + 8], eax
                adc dword [kernel_dap + 12], 0
                mov edx, [kernel_metadata]
                sub edx, eax
                jmp .linux_ready

            .invalid_linux_header:
                pop ds
                xor ax, ax
                mov es, ax
            .invalid_linux:
                lea si, invalid_linux_message
                call [print]
                jmp halt

            .kernel_ready:
                mov edx, [kernel_metadata]
            .linux_ready:
                mov eax, edx
                mov edi, 0x100000

            call load_sectors
            cmp byte [kernel_metadata + 8], 1
            jne .loaded
            mov eax, [kernel_metadata + 4]
            mov edi, INITRAMFS_ADDRESS
            call load_sectors

            .loaded:
                lea si, loaded_kernel
                call [print]


            lea si, protected_mode_message
            call [print] ; Warn the user

            ; GET THE FRAMEBUFFER!
            call initFramebuffer
            call init_linux_boot_params
            cli ; Disable interrupts to prepare to enter 32 bit protected mode, we'll use the IDT instead of the IVT now that we're going into protected mode
            lgdt [gdt_pointer] ; Load the GDT

            ; Safely enable protected mode by setting bit 0 of cr0
            mov eax, cr0
            or eax, 1
            mov cr0, eax
            
            jmp CODE_SEGMENT:protected_mode ; Jump! Both descriptors cover the entire address space so this is fine, STAGE_3 is appended to the end of this file.

        jmp forever ; Jump to skip the errors as a good practice, it shouldn't be possible to reach this point in regular execution though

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

disk_read_failure:
    push ax

    lea si, disk_read_error ; We load the specific error message here
    call [print] ; Print!

    pop ax
    mov al, ah ; BIOS status is in AH, get_error converts AL
    lea di, error_code ; Put the buffer
    call [get_error] ; Get the error code

    mov si, di ; Put the thingy in the buffer
    call [print]

    jmp halt

load_sectors:
            test eax, eax
            jz .done

            .loop_until_loaded:
                push eax
                push edi

                lea si, sector
                call [print]

                mov eax, [kernel_dap + 8]
                call number_to_ascii
                call [print]

                lea si, newline
                call [print]

                ; Determine how many sectors to read
                pop edi
                pop eax
                push eax
                push edi
                cmp eax, 127
                jbe .count_ready
                mov eax, 127

                .count_ready:
                    mov [sectors_on_current_read], ax
                    mov [kernel_dap + 2], ax

                mov ah, 0x42
                mov dl, [boot_drive]
                lea si, kernel_dap
                push ds
                int 0x13
                pop ds
                jc disk_read_failure

                movzx eax, word [sectors_on_current_read]
                add dword [kernel_dap + 8], eax
                adc dword [kernel_dap + 12], 0

                call enableUnreal

                pop edi

                push es
                mov ax, 0x4000
                mov es, ax
                xor si, si

                mov cx, [sectors_on_current_read]
                shl cx, 7 ; 128 dwords per sector

                .copy:
                    mov eax, [es:si]
                    mov [fs:edi], eax

                    add si, 4
                    add edi, 4

                    loop .copy

                pop es

                pop eax
                movzx ecx, word [sectors_on_current_read]
                sub eax, ecx
                jnz .loop_until_loaded

    .done:
        ret

init_linux_boot_params:
    ; LINUX BOOT PARAMS STUFF
    push es
    mov ax, 0x9000
    mov es, ax ; The segment boot params would be in

    cmp byte [kernel_metadata + 8], 1
    jne .no_initramfs
    mov eax, [kernel_metadata + 4]
    test eax, eax
    jz .no_initramfs
    shl eax, 9
    mov dword [es:0x218], INITRAMFS_ADDRESS
    mov dword [es:0x21C], eax
    .no_initramfs:
    mov byte [es:0x210], 0xFF ; Unregistered bootloader
    mov dword [es:0x228], linux_cmdline_param ; Give it this

    mov byte [es:0x0F], 0x23 ; VIDEO_TYPE_VLFB

    mov word [es:0x12], 1024
    mov word [es:0x14], 768
    mov word [es:0x16], 32

    mov eax, [framebuffer]
    mov dword [es:0x18], eax

    mov dword [es:0x1C], 48 ; 3 MiB / 64 KiB

    mov ax, [framebuffer_pitch]
    mov word [es:0x24], ax

    mov byte [es:0x26], 8
    mov byte [es:0x27], 16

    mov byte [es:0x28], 8
    mov byte [es:0x29], 8

    mov byte [es:0x2A], 8
    mov byte [es:0x2B], 0

    mov byte [es:0x2C], 8
    mov byte [es:0x2D], 24
    pop es
    ret


; TAKES: eax (unsigned number)
; RETURNS: si (address of ASCII string)
number_to_ascii:
    push eax
    push ecx
    push edx

    lea si, number_buffer + 10
    mov byte [si], 0
    mov ecx, 10

    .loop:
        xor edx, edx
        div ecx
        add dl, '0'

        dec si
        mov [si], dl

        test eax, eax
        jnz .loop

    pop edx
    pop ecx
    pop eax
    ret

number_buffer:
    times 11 db 0

halt:
    cli
    .hlt:
        hlt
        jmp .hlt

error_code:
    dd 0

framebuffer:
    dd 0

framebuffer_pitch:
    dw 0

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

bits 16

enableUnreal:
    pushf
    cli
    push eax

    lgdt [gdt_pointer]

    mov eax, cr0
    or eax, 1
    mov cr0, eax

    jmp CODE16_SEGMENT:.protected

    .protected:
        mov ax, DATA_SEGMENT
        mov fs, ax

        mov eax, cr0
        and eax, 0xFFFFFFFE
        mov cr0, eax

        jmp 0x0000:.real

    .real:
        pop eax
        popf
        ret

sectors_on_current_read: dw 0

test_message:
    db "Hello! test"

curr_char:
    dw 0 ; 2 bytes

boot_drive:
    db 0
blank_were_found:
    db " more bootable disk(s) found:", 13, 10, 0
message:
    db "Helios | Stage 2", 13, 10, 13, 10, "Checking for other bootloaders...", 13, 10, 13, 10, 0

e820_failure:
    db "E820 failed or is unsupported!", 13, 10, 0

smap_failure:
    db "An invalid SMAP signature was returned!", 13, 10, 0

a20_failure:
    db "Failed to enable A20!", 13, 10, 0
invalid_linux_message:
    db "Invalid or unsupported Linux bzImage!", 13, 10, 0
loaded_kernel:
    db "Loaded kernel into memory!", 13, 10, 0

a20_enabled:
    db "A20 was already enabled!", 13, 10, 0

a20_now_enabled:
    db "A20 is now enabled!", 13, 10, 0

warning:
    db 13, 10, "Helios will not attempt to get to stage 3.", 13, 10, 0

print_message:
    db 13, 10, "Try Typing something!", 13, 10, 13, 10, 0

protected_mode_message:
    db 13, 10, "NOW ENTERING 32 BIT PROTECTED MODE...", 13, 10, 13, 10, 0

disk_read_error:
    db "There was an error with disk reading! Error code: ", 0

linux_cmdline_param:
    db "console=ttyS0,115200 console=tty0 rdinit=/init", 0

selected_option:
    dw 0

option_separator:
    db ": ", 0

continue_helios:
    db "0: Continue booting Helios", 13, 10, 0

wouldyouliketo:
    db 13, 10, "Select a boot option: ", 0

sector:
    db "Sector: ", 0

newline:
    db 13, 10, 0

align 4
kernel_metadata_dap:
    db 0x10 ; PACKET SIZE
    db 0x00 ; RESERVED
    dw 1
    dw kernel_metadata ; DESTINATION OFFSET
    dw 0x0000
    dq 162 ; STARTING LBA (1 + 18 + 143)
kernel_dap:
    db 0x10
    db 0x00
    dw 1
    dw 0x0000
    dw 0x4000
    dq 163

bootloader_dap:
    db 0x10     ; Size of the DAP (16 bytes)
    db 0        ; Reserved
    dw 1        ; Number of sectors to read
    dw bootloader_check_buffer   ; Destination offset
    dw 0x0000   ; Destination segment
    dq 0        ; Starting LBA

chainload_dap:
    db 0x10
    db 0
    dw 1
    dw 0x7C00
    dw 0x0000
    dq 0

kernel_metadata:
    times 512 db 0 ; Kernel sectors, initramfs sectors, type byte, name
bootloader_check_buffer:
    times 512 db 0
bootable_disk_count:
    dw 0
array_of_bootable_disks:
    times 128 db 0
align 8
gdt_start:
    dq 0x0000000000000000 ; Null descriptor
gdt_code_descriptor:
    ; Code descriptor
    dw 0xFFFF ; Limit bits 0-15
    dw 0x0000 ; Base bits 0-15
    db 0x00 ; Base bits 16-23
    db 10011010b ; Access byte (0x9A, present and readable/executable)
    db 11001111b ; Flags (4kib granularity, 32 bit protected mode, no long mode) and upper 4 bits of the limit
    db 0x00 ; Base bits 24 - 31

gdt_data_descriptor:
    ; Data descriptor
    dw 0xFFFF ; Limit bits 0-15
    dw 0x0000 ; Base bits 0-15
    db 0x00 ; Base bits 16-23
    db 10010010b ; Access byte (0x92, present, data descriptor and readable/writeable)
    db 11001111b ; Flags (4kib granularity, 32 bit protected mode, no long mode) and upper 4 bits of the limit
    db 0x00 ; Base bits 24 - 31

gdt_code16_descriptor: ; Basically just a 16 bit version so we can use unreal mode
    dw 0xFFFF
    dw 0x0000
    db 0x00
    db 10011010b
    db 00000000b
    db 0x00
gdt_tss_descriptor:
    dw 103          ; TSS limit
    dw 0x0000       ; Base bits 0-15
    db 0x05         ; Base bits 16-23
    db 10001001b    ; Present, available 64-bit TSS
    db 0x00         ; Flags and upper limit
    db 0x00         ; Base bits 24-31
    dd 0x00000000   ; Base bits 32-63
    dd 0x00000000   ; Reserved
gdt_code64_descriptor:
    ; Code descriptor (for 64 bit instructions)
    dw 0x0000 ; Limit bits 0-15 (IGNORED)
    dw 0x0000 ; Base bits 0-15 (IGNORED)
    db 0x00 ; Base bits 16-23 (IGNORED)
    db 10011010b ; Access byte (0x9A, present and readable/executable)
    db 00100000b ; Flags, just enable long mode
    db 0x00 ; Base bits 24 - 31

gdt_end: ; For easier calculations

gdt_pointer:
    dw gdt_end - gdt_start - 1
    dd gdt_start

%include "A20.asm"
%include "VBE.asm"
%include "FONT.asm"

; Stage 3 starts!
%include "STAGE_3.asm"