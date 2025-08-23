; boot.asm — RS-DOS boot sector (floppy), loads kernel and jumps to it
; Assemble: nasm -f bin boot.asm -o boot.bin

BITS 16
ORG 0x7C00

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti

    mov [bootdrv], dl         ; BIOS drive number

    ; Message
    mov si, msg
    call print

    ; Load kernel to 0x1000:0000
    mov ax, 0x1000
    mov es, ax
    xor bx, bx                ; ES:BX = dest

    mov byte [cyl], 0
    mov byte [head], 0
    mov byte [sec], 2         ; start at sector 2 (sector 1 is the boot sector)

    mov cx, KERNEL_SECTORS

load_loop:
    push cx

    mov dl, [bootdrv]
    mov ah, 0x02              ; INT 13h read
    mov al, 1                 ; 1 sector
    mov ch, [cyl]
    mov dh, [head]
    mov cl, [sec]             ; sector 1..18 on floppy

    mov di, 3                 ; retries
.read_try:
    push ax
    push bx
    push cx
    push dx
    int 0x13
    jc .read_fail
    pop dx
    pop cx
    pop bx
    pop ax
    jmp .read_ok
.read_fail:
    mov ah, 0x00              ; reset disk
    int 0x13
    dec di
    pop dx
    pop cx
    pop bx
    pop ax
    jnz .read_try
    jmp disk_error
.read_ok:
    add bx, 512               ; next buffer position

    ; advance CHS (floppy: 18 sectors/track, 2 heads)
    mov al, [sec]
    inc al
    cmp al, 19
    jb .store_sec
    mov al, 1                 ; wrap to sector 1
    mov bl, [head]
    inc bl
    cmp bl, 2
    jb .store_head
    xor bl, bl                ; head -> 0
    inc byte [cyl]            ; next cylinder
.store_head:
    mov [head], bl
.store_sec:
    mov [sec], al

    pop cx
    loop load_loop

    jmp 0x1000:0x0000         ; jump to kernel

disk_error:
    mov si, msg_err
    call print
hang:
    hlt
    jmp hang

; --- tiny teletype print (SI -> 0-terminated) ---
print:
    push ax
    push bx
    push si
.next:
    lodsb
    or  al, al
    jz  .done
    mov ah, 0x0E
    mov bh, 0x00
    mov bl, 0x07
    int 0x10
    jmp .next
.done:
    pop si
    pop bx
    pop ax
    ret

; --- data ---
bootdrv db 0
cyl     db 0
head    db 0
sec     db 2
msg     db "RS-DOS boot...",0
msg_err db 13,10,"Disk read error",0

KERNEL_SECTORS equ 20   ; <-- if kernel grows, bump this

times 510-($-$$) db 0
dw 0xAA55
