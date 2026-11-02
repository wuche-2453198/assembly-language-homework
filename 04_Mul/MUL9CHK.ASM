; 第四次作业（2）：九九乘法表纠错
; 表按行优先存放，行、列都从 1 开始，第 row 行第 col 列应等于 row*col。
; 主过程用 BX 控制行，调用 check_row；check_row 用 DI 寻址数据表、CL 为列号，
; 发现错误时再调用 print_error 输出位置。

stack   segment stack
        db      128 dup(0)              ; 128 字节堆栈
stack   ends

data    segment
table   db      7, 2, 3, 4, 5, 6, 7, 8, 9          ; 第 1 行
        db      2, 4, 7, 8, 10, 12, 14, 16, 18     ; 第 2 行
        db      3, 6, 9, 12, 15, 18, 21, 24, 27    ; 第 3 行
        db      4, 8, 12, 16, 7, 24, 28, 32, 36    ; 第 4 行
        db      5, 10, 15, 20, 25, 30, 35, 40, 45  ; 第 5 行
        db      6, 12, 18, 24, 30, 7, 42, 48, 54   ; 第 6 行
        db      7, 14, 21, 28, 35, 42, 49, 56, 63  ; 第 7 行
        db      8, 16, 24, 32, 40, 48, 56, 7, 72   ; 第 8 行
        db      9, 18, 27, 36, 45, 54, 63, 72, 81  ; 第 9 行

header  db      'x y', 0dh, 0ah, '$'
errmsg  db      '    error', 0dh, 0ah, '$'
done    db      'accomplish!', 0dh, 0ah, '$'
data    ends

code    segment
        assume  cs:code, ds:data, ss:stack
start:
        mov     ax, data                ; 初始化数据段
        mov     ds, ax
        mov     ah, 09h                 ; 输出表头
        mov     dx, offset header
        int     21h

        mov     bx, 1                   ; BX = 行号，1~9
row_loop:
        call    check_row               ; 检查一行，BX 由主过程提供
        inc     bx
        cmp     bx, 9
        jbe     row_loop

        mov     ah, 09h                 ; 全部检查完毕
        mov     dx, offset done
        int     21h
        mov     ax, 4c00h               ; 返回 DOS
        int     21h

; ------------------------------------------------------------------
; check_row：检查一行数据
; 入口：BX = 行号（1~9）
; 出口：AX、BX、CX、DX、DI 均恢复
; ------------------------------------------------------------------
check_row proc near
        push    ax                      ; 保存主过程使用的寄存器
        push    bx                      ; BX 中是主过程的行号
        push    cx
        push    dx
        push    di

        mov     al, bl                  ; AL = 行号 - 1
        dec     al
        mov     ah, 9                   ; 每行 9 个元素
        mul     ah                      ; AX = (行号-1)*9，得到行首偏移
        mov     di, ax                  ; DI = 行首在 table 中的下标

        mov     cl, 1                   ; CL = 列号，1~9
column_loop:
        mov     al, bl                  ; AL = 行号
        mul     cl                      ; AX = 行号 * 列号，即正确值
        cmp     al, table[di]           ; 与数据段中的表项比较
        je      next_column
        call    print_error             ; 不相等，输出 BX、CL 指定的位置

next_column:
        inc     di                      ; 指向本行下一个元素
        inc     cl                      ; 列号加 1
        cmp     cl, 9
        jbe     column_loop

        pop     di                      ; 恢复现场
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
check_row endp

; ------------------------------------------------------------------
; print_error：输出错误位置，格式为 "行 列    error"
; 入口：BX = 行号，CL = 列号
; 出口：AX、BX、CX、DX 均恢复
; ------------------------------------------------------------------
print_error proc near
        push    ax
        push    bx
        push    cx
        push    dx

        mov     dl, bl                  ; 输出行号
        add     dl, '0'
        mov     ah, 02h
        int     21h

        mov     dl, ' '                 ; 行号和列号之间一个空格
        mov     ah, 02h
        int     21h

        mov     dl, cl                  ; 输出列号
        add     dl, '0'
        mov     ah, 02h
        int     21h

        mov     ah, 09h                 ; 输出 "    error" 和换行
        mov     dx, offset errmsg
        int     21h

        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
print_error endp

code    ends
        end     start
