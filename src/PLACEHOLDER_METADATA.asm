bits 64

kernel_metadata:
    dd KERNEL_SECTORS             ; Kernel size in sectors
    dd INITRAMFS_SECTORS
    db 1             ; Kernel type (0 = Atlas, 1 = LFS, 2 = Other)
    db "Linux 3.2.102", 0    ; Null-terminated kernel name

    times 512 - ($ - kernel_metadata) db 0