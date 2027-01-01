bits 64

kernel_metadata:
    dd 0             ; Kernel size in sectors
    db 0             ; Kernel type (0 = Atlas, 1 = LFS, 2 = Other)
    db "Atlas 2.0", 0    ; Null-terminated kernel name

    times 512 - ($ - kernel_metadata) db 0