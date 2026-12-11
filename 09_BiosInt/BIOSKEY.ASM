; 课堂作业：BIOS 中断调用
; 用 INT 16h 读键盘、INT 10h 显示字符，按 Shift（左/右）退出。
; 全程不使用 INT 21h。

stack   segment stack
        db      256 dup(0)
stack   ends

data    segment
msg     db      'BIOS INT 16h / INT 10h demo.', 0dh, 0ah
        db      'Type keys; press Shift to quit.', 0dh, 0ah, 0dh, 0ah, '$'
msg_bye db      0dh, 0ah, 'Shift pressed, bye.', 0dh, 0ah, '$'
data    ends

code    segment
        assume  cs:code, ds:data, ss:stack
start:
        mov     ax, data
        mov     ds, ax

        ; ---- 显示提示：INT 10h AH=0Eh 逐字符输出 ----
        mov     si, offset msg
prompt_loop:
        mov     al, [si]
        cmp     al, '$'
        je      key_loop
        mov     ah, 0eh                 ; 电传方式输出
        mov     bx, 0007h               ; 页 0，黑底白字
        int     10h
        inc     si
        jmp     prompt_loop

; ---- 读键循环 ----
; 注意：单独按 Shift 不会进入键盘缓冲区，INT 16h AH=00h 会一直等待，
; 所以先用 AH=01h 查有没有按键；没有按键时用 AH=02h 查 Shift 状态位。
key_loop:
        mov     ah, 01h
        int     16h                     ; ZF=0 表示缓冲区有按键
        jnz     get_key

        mov     ah, 02h
        int     16h                     ; AL = 键盘状态字节
        test    al, 03h                 ; bit0=右 Shift，bit1=左 Shift
        jnz     quit
        jmp     key_loop

get_key:
        mov     ah, 00h
        int     16h                     ; 返回 AH=扫描码，AL=ASCII

        cmp     ah, 2ah                 ; 左 Shift
        je      quit
        cmp     ah, 36h                 ; 右 Shift
        je      quit

        test    al, al                  ; 功能键等 AL=0，忽略
        jz      key_loop

        cmp     al, 0dh                 ; 回车：输出 CR+LF
        jne     check_bs
        mov     ah, 0eh
        mov     bx, 0007h
        mov     al, 0dh
        int     10h
        mov     ah, 0eh
        mov     al, 0ah
        int     10h
        jmp     key_loop

check_bs:
        cmp     al, 08h                 ; 退格：擦掉一个字符
        jne     show_char
        mov     ah, 0eh
        mov     bx, 0007h
        mov     al, 08h
        int     10h
        mov     ah, 0eh
        mov     al, ' '
        int     10h
        mov     ah, 0eh
        mov     al, 08h
        int     10h
        jmp     key_loop

show_char:
        mov     ah, 0eh                 ; 普通字符：直接显示
        mov     bx, 0007h
        int     10h
        jmp     key_loop

; ---- 退出 ----
quit:
        mov     si, offset msg_bye
bye_loop:
        mov     al, [si]
        cmp     al, '$'
        je      done
        mov     ah, 0eh
        mov     bx, 0007h
        int     10h
        inc     si
        jmp     bye_loop

done:
        int     20h                     ; 结束程序，不用 INT 21h
code    ends
        end     start
