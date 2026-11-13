; 第五次作业：递归求斐波那契数列
; F(0)=0，F(1)=1，F(n)=F(n-1)+F(n-2)，输入 n=1~100。
; 结果用 6 个字（12 字节）的小端大整数保存，递归时用 memo 数组记忆化，
; 避免直接双递归在 n=100 时产生指数级调用。

stack   segment stack
        db      8192 dup(0)             ; 8 KB 栈：递归深度 100，每层约 16 字节
stack   ends

data    segment
memo    db      101*12 dup(0)           ; 101 个结果，每个 12 字节
done    db      101 dup(0)              ; 每个 n 是否已经计算
work    db      12 dup(0)               ; 十进制输出时使用的工作副本
digits  db      24 dup(0)               ; 十进制数字缓冲区
nval    dw      0
buf     db      4, 0, 4 dup(0)          ; 最多 3 位数字 + 回车
msg_n   db      'n = $'
msg_bad db      'n must be 1..100', 0dh, 0ah, '$'
msg_res db      'F(n) = $'
msg_lf  db      0ah, '$'                ; 输入回显已带回车，这里只补一个换行
msg_nl  db      0dh, 0ah, '$'
data    ends

code    segment
        assume  cs:code, ds:data, ss:stack
start:
        mov     ax, data                ; 初始化数据段和附加段
        mov     ds, ax
        mov     es, ax
        cld                             ; rep movs/stos 方向：地址递增

read_n:
        mov     ah, 09h                 ; 提示 n =
        mov     dx, offset msg_n
        int     21h

        mov     ah, 0ah                 ; 读取一行，缓冲区格式：最大长度,实际长度,字符...
        mov     dx, offset buf
        int     21h

        mov     ah, 09h                 ; 输入后换行（回显已经带回车）
        mov     dx, offset msg_lf
        int     21h

        mov     cl, [buf+1]             ; CL = 实际字符数
        xor     ch, ch
        cmp     cx, 0
        je      bad_n
        cmp     cx, 3                   ; 最多 3 位
        ja      bad_n

        mov     si, offset buf+2
        xor     ax, ax                  ; AX = 解析出的数值
parse_n:
        mov     bx, 10
        mul     bx                      ; AX = AX * 10
        mov     bl, [si]                ; 取一个字符
        sub     bl, '0'
        cmp     bl, 9
        ja      bad_n                   ; 不是数字
        xor     bh, bh
        add     ax, bx
        inc     si
        loop    parse_n

        cmp     ax, 1
        jb      bad_n
        cmp     ax, 100
        ja      bad_n
        mov     [nval], ax

        call    fib                     ; AX 中的 n 作为参数
        mov     ah, 09h
        mov     dx, offset msg_res
        int     21h

        mov     ax, [nval]              ; 计算 memo[n] 的地址：memo + n*12
        mov     bx, 12
        mul     bx
        mov     si, offset memo
        add     si, ax
        call    print_big               ; 输出 SI 指向的 12 字节整数
        mov     ah, 09h
        mov     dx, offset msg_nl
        int     21h

        mov     ax, 4c00h               ; 返回 DOS
        int     21h

bad_n:
        mov     ah, 09h
        mov     dx, offset msg_bad
        int     21h
        jmp     read_n

; ------------------------------------------------------------------
; fib：递归计算 F(n)，结果写入 memo[n]
; 入口：AX = n（0~100）
; 出口：AX、BX、CX、DX、SI、DI 均恢复为调用前的值
; 说明：第一次计算 n 时递归调用 fib(n-1)、fib(n-2)；
;       结果写入 memo[n] 后置 done[n]=1，之后再遇到 n 直接返回。
; ------------------------------------------------------------------
fib     proc    near
        push    bp
        mov     bp, sp
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     ax, [bp-2]              ; AX = n
        cmp     ax, 1
        ja      fib_check

        ; n=0 或 n=1：memo[n] 清零，n=1 时最低字置 1
        mov     ax, [bp-2]
        mov     bx, 12
        mul     bx
        mov     di, offset memo
        add     di, ax
        mov     bx, di                  ; BX = memo[n] 的首地址
        xor     ax, ax
        mov     cx, 6
        rep     stosw                   ; 12 字节清零
        cmp     word ptr [bp-2], 1
        jne     fib_base_mark
        mov     word ptr [bx], 1        ; F(1)=1
fib_base_mark:
        mov     bx, [bp-2]
        mov     byte ptr done[bx], 1
        jmp     fib_exit

fib_check:
        mov     bx, [bp-2]
        cmp     byte ptr done[bx], 0
        jne     fib_exit                ; 已经计算过，直接返回

        mov     ax, [bp-2]              ; 先计算 F(n-1)
        dec     ax
        call    fib
        mov     ax, [bp-2]              ; 再计算 F(n-2)
        sub     ax, 2
        call    fib

        mov     ax, [bp-2]              ; DI = memo[n]
        mov     bx, 12
        mul     bx
        mov     di, offset memo
        add     di, ax
        mov     si, di
        sub     si, 12                  ; SI = memo[n-1]
        mov     bx, di
        sub     bx, 24                  ; BX = memo[n-2]

        mov     cx, 6
        clc
fib_add:
        mov     ax, [si]
        adc     ax, [bx]                ; 带进位相加
        mov     [di], ax
        lea     si, [si+2]              ; lea 不改变 CF
        lea     bx, [bx+2]
        lea     di, [di+2]
        loop    fib_add                 ; loop 不改变 CF

        mov     bx, [bp-2]
        mov     byte ptr done[bx], 1

fib_exit:
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        pop     bp
        ret
fib     endp

; ------------------------------------------------------------------
; print_big：输出 SI 指向的 12 字节小端无符号整数
; 做法：复制到 work，反复除以 10，把余数倒序存到 digits，再输出。
; 入口：SI = 12 字节整数的首地址
; 出口：AX、BX、CX、DX、SI、DI 均恢复
; ------------------------------------------------------------------
print_big proc near
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     di, offset work
        mov     cx, 6
        rep     movsw                   ; 复制 6 个字，保留 memo 原值

        mov     di, offset digits
convert_loop:
        mov     bx, 10
        xor     dx, dx                  ; 除法从最高字开始，DX 为高位余数
        mov     si, offset work+10
        mov     cx, 6
divide_words:
        mov     ax, [si]
        div     bx                      ; DX:AX / 10，AX=商，DX=余数
        mov     [si], ax
        sub     si, 2
        loop    divide_words

        mov     [di], dl                ; 本次除法的最低位余数
        inc     di

        mov     si, offset work
        mov     cx, 6
check_zero:
        cmp     word ptr [si], 0
        jne     convert_loop            ; 商还不为 0，继续除
        add     si, 2
        loop    check_zero

        mov     cx, di                  ; CX = 数字个数
        sub     cx, offset digits
        dec     di                      ; DI 指向最高位数字
output_digits:
        mov     dl, [di]
        add     dl, '0'
        mov     ah, 02h
        int     21h
        dec     di
        loop    output_digits

        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
print_big endp

code    ends
        end     start
