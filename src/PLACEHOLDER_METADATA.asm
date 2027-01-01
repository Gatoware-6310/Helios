bits 64

kernel_metadata:
    dd 65536             ; Kernel size in sectors
    db 2             ; Kernel type (0 = Atlas, 1 = LFS, 2 = Other)
    db "Test Kernel", 0    ; Null-terminated kernel name

    times 512 - ($ - kernel_metadata) db 0