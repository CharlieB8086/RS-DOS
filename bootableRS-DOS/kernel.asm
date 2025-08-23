; kernel.asm — RS-DOS tiny shell (16-bit real mode)
; Assemble: nasm -f bin kernel.asm -o kernel.bin
; Boot sector should load this binary starting at 0x1000:0000 and jmp 0x1000:0000
; Original RS-DOS Made by CharlieB8086
; T&C's can be located on the RS-DOS GitHub page!

BITS 16
ORG 0x0000

%define INPUT_MAX 128

; --------------------------------------------------------------------------------
; Entry / Setup
; --------------------------------------------------------------------------------
start:
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFFFE
    sti

    ; Text mode, clear screen
    mov ax, 0x0003
    int 0x10

    mov si, banner
    call print_str

; --------------------------------------------------------------------------------
; Main REPL
; --------------------------------------------------------------------------------
repl:
    mov si, prompt
    call print_str_no_nl

    ; Read line into input_buf (zero-terminated), up to INPUT_MAX-1 bytes
    mov di, input_buf
    mov cx, INPUT_MAX-1
    call read_line

    ; Empty line?
    mov si, input_buf
    lodsb
    cmp al, 0
    je repl
    dec si

    mov di, kw_dlr
    call streq
    jc  do_dlr


    ; Parse first token (uppercased) into token
    call skip_spaces
    mov di, token
    call read_token_upper

    ; Dispatch
    mov si, token
    mov di, kw_help
    call streq
    jc  do_help

    mov di, kw_cls
    call streq
    jc  do_cls

    mov di, kw_clear
    call streq
    jc  do_cls

    mov di, kw_echo
    call streq
    jc  do_echo

    mov di, kw_greet
    call streq
    jc  do_greet

    mov di, kw_dlr
    call streq
    jc  do_dlr

    mov di, kw_calc
    call streq
    jc  do_calc

    mov di, kw_reboot
    call streq
    jc  do_reboot

    mov di, kw_wmt
    call streq
    jc  do_wmt

   



    ; Unknown command
    mov si, unknown
    call print_str
    jmp repl

; --------------------------------------------------------------------------------
; Commands
; --------------------------------------------------------------------------------
do_help:
    mov si, help_text
    call print_str
    jmp repl

do_cls:
    mov ax, 0x0003
    int 0x10
    jmp repl

; ECHO <text...>
do_echo:
    mov si, input_buf
    ; Skip command token
    call skip_spaces
    call skip_token
    call skip_spaces
    ; Print rest of line
    call print_str
    jmp repl

; GREET [NAME] [-S]   (shout if -S anywhere)
do_greet:
    ; Default: no shout
    mov byte [shout], 0

    mov si, input_buf
    call skip_spaces
    call skip_token           ; skip "GREET"
    call skip_spaces

    ; Peek first token: if "-S", set shout and consume it
    push si
    mov di, token2
    call read_token_upper
    mov si, token2
    mov di, kw_flagS
    call streq
    jnc .no_leading_flag
    ; was -S first
    mov byte [shout], 1
    pop si
    call skip_token
    call skip_spaces
    ; NAME (optional) -> tmp
    mov di, tmp
    mov cx, 31
    call copy_word
    jmp .maybe_trailing
.no_leading_flag:
    ; not -S first; restore and read NAME
    pop si
    mov di, tmp
    mov cx, 31
    call copy_word

.maybe_trailing:
    ; Check for a trailing -S
    call skip_spaces
    push si
    mov di, token2
    call read_token_upper
    mov si, token2
    mov di, kw_flagS
    call streq
    jnc .no_trail
    mov byte [shout], 1
.no_trail:
    pop si

    ; Print "Hello, " + NAME/ Friend + "!"
    mov si, greet_hdr
    call maybe_shout
    mov si, tmp
    lodsb
    cmp al, 0
    je .use_friend
    dec si
    call maybe_shout
    jmp .after_name
.use_friend:
    mov si, friend
    call maybe_shout
.after_name:
    mov si, exclam
    call maybe_shout
    call newline
    jmp repl




do_dlr:
    mov ax, [last_result]
    call print_int_signed
    call newline
    jmp repl
last_result dw 0    

; CALC ADD a b  |  CALC MUL a b    (signed 16-bit, result printed as signed)
; === CALC ===
do_calc:
    mov si, input_buf
    call skip_spaces
    call skip_token          ; skip "CALC"
    call skip_spaces

    ; op -> token2 (ADD/MUL)
    mov di, token2
    call read_token_upper
    call skip_spaces

    ; first integer -> DX
    call parse_int
    jc  do_calc_bad
    mov dx, ax

    call skip_spaces
    ; second integer -> AX
    call parse_int
    jc  do_calc_bad

    ; op?
    mov si, token2
    mov di, kw_add
    call streq
    jc  do_calc_add
    mov di, kw_mul
    call streq
    jc  do_calc_mul
    jmp do_calc_bad

do_calc_add:
    add ax, dx
    jmp do_calc_store_print

do_calc_mul:
    imul dx                      ; signed multiply (low 16 in AX)
    jmp do_calc_store_print

do_calc_store_print:
    mov [last_result], ax
    push ax
    call print_int_signed
    call newline
    pop ax
    jmp repl

do_calc_bad:
    mov si, calc_usage







.do_add:
    add ax, dx
    jmp .store_print

.do_mul:
    imul dx                 ; signed multiply (result low word in AX)

.store_print:
    mov [last_result], ax   ; <-- save last result
    push ax
    call print_int_signed
    call newline
    pop ax
    jmp repl





.bad:
    mov si, calc_usage
    call print_str
    jmp repl

do_reboot:
    int 19h
    jmp repl

do_wmt:
    mov si, wmt_text
    call print_str
    jmp repl





do_run_dexe:
    ; Call the C handler (real mode: use far call or int, here we use a placeholder)
    ; You will need to link this with your C code using a suitable toolchain.
    ; For now, just print a message.
    mov si, dexe_msg
    call print_str
    jmp repl

dexe_msg db "Would run a .REXE file here!",13,10,0
; --------------------------------------------------------------------------------
; Helpers: Console I/O
; --------------------------------------------------------------------------------

; print_str: SI -> 0-terminated string, prints + CRLF
print_str:
    call print_str_no_nl
    call newline
    ret

; print_str_no_nl: SI -> 0-terminated string, no newline
print_str_no_nl:
    push ax
    push bx
    push si
.psn_loop:
    lodsb
    or  al, al
    jz  .psn_done
    mov ah, 0x0E
    mov bh, 0x00
    mov bl, 0x07
    int 0x10
    jmp .psn_loop
.psn_done:
    pop si
    pop bx
    pop ax
    ret

; newline: emit CR LF
newline:
    push ax
    mov ah, 0x0E
    mov al, 13
    int 0x10
    mov al, 10
    int 0x10
    pop ax
    ret

; maybe_shout: print SI string, uppercasing if [shout]=1
maybe_shout:
    push ax
    push bx
    push si
.mbs_loop:
    lodsb
    or  al, al
    jz  .mbs_done
    cmp byte [shout], 1
    jne .mbs_print
    cmp al, 'a'
    jb  .mbs_print
    cmp al, 'z'
    ja  .mbs_print
    sub al, 32
.mbs_print:
    mov ah, 0x0E
    mov bh, 0
    mov bl, 7
    int 0x10
    jmp .mbs_loop
.mbs_done:
    pop si
    pop bx
    pop ax
    ret

; read_line: DI=dest, CX=maxlen; reads keys, supports Backspace; zero-terminates; echoes; adds CRLF
read_line:
    push ax
    push bx
    push cx
    push dx
    push bp

    mov bp, di          ; start pointer
    xor dx, dx          ; DX = length

.rl_loop:
    xor ah, ah
    int 16h             ; AH=0: wait keystroke -> AL=ascii, AH=scancode

    cmp al, 13          ; Enter?
    je  .rl_done

    cmp al, 8           ; Backspace?
    je  .rl_back

    cmp al, 0           ; extended key?
    je  .rl_loop

    cmp al, 32          ; printable?
    jb  .rl_loop

    cmp dx, cx          ; room?
    jae .rl_loop

    ; store char
    mov [di], al
    inc di
    inc dx

    ; echo
    mov ah, 0x0E
    mov bh, 0
    mov bl, 7
    int 0x10
    jmp .rl_loop

.rl_back:
    cmp dx, 0
    je  .rl_loop
    dec di
    dec dx
    ; erase visually: BS, space, BS
    mov ah, 0x0E
    mov al, 8
    int 0x10
    mov al, ' '
    int 0x10
    mov al, 8
    int 0x10
    jmp .rl_loop

.rl_done:
    mov byte [di], 0
    call newline

    pop bp
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; --------------------------------------------------------------------------------
; Helpers: Parsing / Tokens / Numbers
; --------------------------------------------------------------------------------

; skip_spaces: advance SI over spaces/tabs
skip_spaces:
    push ax
.ss_loop:
    mov al, [si]
    cmp al, ' '
    je  .ss_adv
    cmp al, 9
    je  .ss_adv
    jmp .ss_done
.ss_adv:
    inc si
    jmp .ss_loop
.ss_done:
    pop ax
    ret

; skip_token: advance SI over non-space bytes
skip_token:
    push ax
.st_loop:
    mov al, [si]
    or  al, al
    jz  .st_done
    cmp al, ' '
    je  .st_done
    cmp al, 9
    je  .st_done
    inc si
    jmp .st_loop
.st_done:
    pop ax
    ret

; read_token_upper: copy token at SI to DI uppercased, 0-terminated
read_token_upper:
    push ax
.rtu_loop:
    mov al, [si]
    or  al, al
    jz  .rtu_end
    cmp al, ' '
    je  .rtu_end
    cmp al, 9
    je  .rtu_end
    cmp al, 'a'
    jb  .rtu_copy
    cmp al, 'z'
    ja  .rtu_copy
    sub al, 32
.rtu_copy:
    mov [di], al
    inc di
    inc si
    jmp .rtu_loop
.rtu_end:
    mov byte [di], 0
    pop ax
    ret

; copy_word: copy next word at SI to DI (keeps case), up to CX bytes, 0-terminated
copy_word:
    push ax
.cw_loop:
    cmp cx, 0
    je  .cw_fin
    mov al, [si]
    or  al, al
    jz  .cw_fin
    cmp al, ' '
    je  .cw_fin
    cmp al, 9
    je  .cw_fin
    mov [di], al
    inc di
    inc si
    dec cx
    jmp .cw_loop
.cw_fin:
    mov byte [di], 0
    pop ax
    ret

; streq: compare strings at SI and DI (0-term); CF=1 if equal, CF=0 otherwise
streq:
    push ax
    push si
    push di
.se_loop:
    mov al, [si]
    mov bl, [di]
    cmp al, bl
    jne .se_neq
    or  al, al
    je  .se_eq
    inc si
    inc di
    jmp .se_loop
.se_eq:
    stc
    jmp .se_out
.se_neq:
    clc
.se_out:
    pop di
    pop si
    pop ax
    ret

; parse_int: parse optional sign and decimal integer at SI -> AX; CF=1 if no digits
; Uses: AX=result
parse_int:
    push bx
    push cx
    push dx
    push bp

    mov bh, 0        ; sign flag (1 if '-')
    xor ax, ax
    xor cx, cx       ; digit count

    ; sign
    mov bl, [si]
    cmp bl, '+'
    jne .pi_chkminus
    inc si
    jmp .pi_digits
.pi_chkminus:
    cmp bl, '-'
    jne .pi_digits
    inc si
    mov bh, 1

.pi_digits:
    mov bl, [si]
    cmp bl, '0'
    jb  .pi_end
    cmp bl, '9'
    ja  .pi_end

    sub bl, '0'      ; BL = digit
    inc si
    inc cx

    ; AX = AX*10 + digit
    mov dx, ax       ; save old in DX
    shl ax, 1        ; *2
    mov bp, dx
    shl bp, 3        ; *8
    add ax, bp       ; *10
    xor dx, dx
    mov dl, bl       ; digit (0..9)
    add ax, dx
    jmp .pi_digits

.pi_end:
    cmp cx, 0
    je  .pi_error

    cmp bh, 0
    je  .pi_ok
    neg ax
.pi_ok:
    clc
    jmp .pi_ret

.pi_error:
    stc

.pi_ret:
    pop bp
    pop dx
    pop cx
    pop bx
    ret

; print_uint: print unsigned AX in decimal
print_uint:
    push ax
    push bx
    push cx
    push dx

    mov cx, 0
    cmp ax, 0
    jne .pu_conv
    mov ah, 0x0E
    mov al, '0'
    int 0x10
    jmp .pu_done

.pu_conv:
    mov bx, 10
.pu_loop:
    xor dx, dx
    div bx           ; AX=AX/10, DX=remainder
    push dx          ; remainder (digit)
    inc cx
    cmp ax, 0
    jne .pu_loop

.pu_print:
    pop dx
    add dl, '0'
    mov ah, 0x0E
    mov al, dl
    int 0x10
    loop .pu_print

.pu_done:
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; print_int_signed: print AX as signed decimal
print_int_signed:
    push ax
    push bx
    push cx
    push dx
    test ax, ax
    jns .pis_pos
    ; negative: print '-' then abs
    mov ah, 0x0E
    mov al, '-'
    int 0x10
    neg ax
.pis_pos:
    call print_uint
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; --------------------------------------------------------------------------------
; Data
; --------------------------------------------------------------------------------
banner      db "RS-DOS Shell v1.2",13,10,"Type HELP for commands.",13,10,0
prompt      db "RS-DOS> ",0
unknown     db "Unknown command. Try HELP.",0

help_text   db \
"Commands:",13,10,\
"  HELP               Show this help",13,10,\
"  CLS                Clear screen",13,10,\
"  CLEAR              Also, Clears the screen",13,10,\
"  ECHO <text>        Print text",13,10,\
"  GREET [NAME] [-S]  Say hello (shout with -S)",13,10,\
"  CALC ADD a b       Add two integers",13,10,\
"  CALC MUL a b       Multiply two integers",13,10,\
"  REBOOT             Warm reboot",13,10,\
"  WMT                Who Made This?",13,10,\
"  DLR                Display Last Result",13,10,0

greet_hdr   db "Hello, ",0
friend      db "Friend",0
exclam      db "!",0

kw_help     db "HELP",0
kw_cls      db "CLS",0
kw_clear    db "CLEAR",0
kw_echo     db "ECHO",0
kw_greet    db "GREET",0
kw_calc     db "CALC",0
kw_add      db "ADD",0
kw_mul      db "MUL",0
kw_reboot   db "REBOOT",0
kw_flagS    db "-S",0
kw_wmt      db "WMT",0
kw_dlr      db "DLR",0


shout       db 0

input_buf   times INPUT_MAX db 0
token       times 32 db 0
token2      times 16 db 0
tmp         times 32 db 0
calc_usage  db "Usage: CALC ADD a b | CALC MUL a b",0
wmt_text    db "RS-DOS by https://github.com/CharlieB8086 Also goes by 'Chalems' \chalems\ (lems as if you were to say 'lemons')",0
