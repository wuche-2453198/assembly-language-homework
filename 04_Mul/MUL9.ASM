; 第四次作业（1）：输出九九乘法表
; 主过程用 BX 控制外循环（行号 9~1），并把行号和列数放入 BX、CX；
; print_row 用 call 调用，内部用 loop 实现内循环，返回前恢复全部寄存器。

stack   segment stack
        db      128 dup(0)              ; 128 字节堆栈
stack   ends

data    segment
msg     db      'The 9mul9 table:', 0dh, 0ah, '$'
data    ends

code    segment
        assume  cs:code, ds:data, ss:stack
start:
        mov     ax, data                ; 初始化数据段
        mov     ds, ax
        mov     ah, 09h                 ; 09h：输出以 '$' 结尾的字符串
        mov     dx, offset msg
        int     21h

        mov     bx, 9                   ; BX = 当前行号，从 9 开始
row_loop:
        mov     cx, bx                  ; CX = 本行的列数（1~BX）
        call    print_row               ; 输出一行，BX、CX 由主过程提供
        dec     bx                      ; 下一行
        jnz     row_loop                ; BX 不为 0 继续

        mov     ax, 4c00h               ; 4Ch：结束程序
        int     21h                     ; 返回 DOS

; ------------------------------------------------------------------
; print_row：输出一行乘法表
; 入口：BX 的低字节 BL = 行号，CX = 本行列数
; 出口：BX、CX、AX、DX、SI 均恢复为调用前的值
; ------------------------------------------------------------------
print_row proc near
        push    ax                      ; 保存主过程使用的寄存器
        push    bx                      ; BX 中存放主过程的行号
        push    cx                      ; CX 中存放主过程的循环计数
        push    dx
        push    si

        mov     bh, 1                   ; BH = 列号，从 1 开始
column_loop:
        mov     dl, bl                  ; 输出行号
        add     dl, '0'
        mov     ah, 02h                 ; 02h：输出单个字符
        int     21h

        mov     dl, '*'                 ; 输出乘号
        mov     ah, 02h
        int     21h

        mov     dl, bh                  ; 输出列号
        add     dl, '0'
        mov     ah, 02h
        int     21h

        mov     dl, '='                 ; 输出等号
        mov     ah, 02h
        int     21h

        mov     al, bl                  ; AL = 行号
        mul     bh                      ; AX = AL * BH，8 位无符号乘法
        call    print_dec               ; 输出 AX 中的乘积（过程内保持 AX）

        cmp     bh, bl                  ; 本行最后一列之后不必补空格
        jae     next_column

        mov     si, 2                   ; 两位数乘积补 2 个空格
        cmp     ax, 10                  ; 乘积小于 10 时多补一个空格
        jae     pad_loop
        inc     si
pad_loop:
        mov     dl, ' '                 ; 每项固定占 8 列，使各列对齐
        mov     ah, 02h
        int     21h
        dec     si
        jnz     pad_loop

next_column:
        inc     bh                      ; 列号加 1
        loop    column_loop             ; CX 减 1，未到行尾继续

        mov     dl, 0dh                 ; 回车
        mov     ah, 02h
        int     21h
        mov     dl, 0ah                 ; 换行
        mov     ah, 02h
        int     21h

        pop     si                      ; 按相反顺序恢复寄存器
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret                             ; 返回主过程
print_row endp

; ------------------------------------------------------------------
; print_dec：把 AX 中的无符号十进制数输出到屏幕
; 入口：AX = 0~65535
; 出口：AX、BX、CX、DX 均恢复为调用前的值
; ------------------------------------------------------------------
print_dec proc near
        push    ax                      ; 保存现场
        push    bx
        push    cx
        push    dx

        mov     bx, 10                  ; 除数为 10
        xor     cx, cx                  ; CX = 位数
digit_loop:
        xor     dx, dx                  ; 被除数高 16 位清零
        div     bx                      ; DX:AX / 10，AX = 商，DX = 余数
        push    dx                      ; 余数压栈，输出时倒序弹出
        inc     cx                      ; 位数加 1
        test    ax, ax                  ; 商为 0 吗？
        jnz     digit_loop              ; 不为 0 继续除
digit_output:
        pop     dx                      ; 弹出余数
        add     dl, '0'                 ; 转成 ASCII 字符
        mov     ah, 02h
        int     21h
        loop    digit_output            ; 输出全部余数

        pop     dx                      ; 恢复现场
        pop     cx
        pop     bx
        pop     ax
        ret
print_dec endp

code    ends
        end     start
