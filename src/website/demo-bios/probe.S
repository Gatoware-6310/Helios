/*
 * Standalone firmware test fixture, NOT Helios or a part of its boot image.
 * Prints BIOS results over COM1: EDD, read, SMAP, E820, A20 query, A20 enable.
 */
.intel_syntax noprefix
.code16
.section .text
.global _start
_start:
    cli
    ljmp 0, entry
entry:
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7c00
    cld
    sti
    mov [drive], dl

    mov ah, 0x41
    mov bx, 0x55aa
    int 0x13
    jc edd_error
    cmp bx, 0xaa55
    jne unexpected
    test cx, 1
    jz unexpected
    jmp read_test
edd_error:
    cmp ah, 1
    jne unexpected
    mov byte ptr [result], '1'

read_test:
    mov dl, [drive]
    mov ah, 0x42
    lea si, [dap]
    int 0x13
    jnc map_test
    cmp ah, 0x20
    jne unexpected
    mov byte ptr [result+1], '1'

map_test:
    xor bx, bx
    mov es, bx
    xor ebx, ebx
    mov eax, 0xe820
    mov ecx, 24
    mov edx, 0x534d4150
    mov di, 0x8000
    int 0x15
    jc map_error
    cmp eax, 0x534d4150
    je a20_query
    mov byte ptr [result+2], '1'
    jmp a20_query
map_error:
    cmp ah, 0x86
    jne unexpected
    mov byte ptr [result+3], '1'
    jmp a20_query

a20_query:
    mov ax, 0x2402
    int 0x15
    jnc a20_status
    cmp ah, 0x86
    jne unexpected
    mov byte ptr [result+4], '1'
    jmp report
a20_status:
    test ah, ah
    jnz unexpected
    test al, al
    jnz report
    mov ax, 0x2401
    int 0x15
    jnc a20_enabled
    cmp ah, 0x86
    jne unexpected
    mov byte ptr [result+5], '1'
    jmp report
a20_enabled:
    test ah, ah
    jz report
unexpected:
    mov byte ptr [result], 'X'

report:
    /* Initialize COM1, 115200 baud, 8N1. */
    mov dx, 0x3fb
    mov al, 0x80
    out dx, al
    mov dx, 0x3f8
    mov al, 1
    out dx, al
    inc dx
    xor al, al
    out dx, al
    mov dx, 0x3fb
    mov al, 3
    out dx, al
    lea si, [message]
next:
    lodsb
    test al, al
    jz done
    mov bl, al
wait_tx:
    mov dx, 0x3fd
    in al, dx
    test al, 0x20
    jz wait_tx
    mov dx, 0x3f8
    mov al, bl
    out dx, al
    jmp next
done:
    cli
    hlt
    jmp done

drive: .byte 0
.balign 4
dap:
    .byte 16, 0
    .word 1, 0x7e00, 0
    .quad 1
message: .ascii "BIOS-PROBE:"
result: .ascii "000000"
    .byte 10, 0
.org 510
.word 0xaa55
