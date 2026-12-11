; 第七次作业：输入模块
; 提供远过程 read_number：读入 min~max 的十进制整数。

HAVE_READ_NUMBER EQU 1
include cal.inc

data    segment public 'DATA'
buf     db      5, 0, 5 dup(0)          ; 最多 4 位数字 + 回车
msg_bad db      'Invalid input, try again.', 0dh, 0ah, '$'
msg_lf  db      0ah, '$'
data    ends

code    segment
        assume  cs:code, ds:data
        public  read_number

; ------------------------------------------------------------------
; read_number：远过程
; 入口：DX = 提示串偏移；栈上 [bp+6]=min，[bp+8]=max
; 出口：AX = 读入的数值
; 说明：远调用先压 IP、CS，再压 BP，所以参数从 [bp+6] 开始。
; ------------------------------------------------------------------
read_number proc far
        push    bp
        mov     bp, sp
        push    bx
        push    cx
        push    dx
        push    si

        mov     si, dx                  ; SI 保存提示串偏移

read_again:
        mov     ah, 09h
        mov     dx, si
        int     21h

        mov     ah, 0ah                 ; 读一行
        mov     dx, offset buf
        int     21h

        mov     ah, 09h                 ; 回显已带回车，只补 LF
        mov     dx, offset msg_lf
        int     21h

        mov     cl, [buf+1]
        xor     ch, ch
        cmp     cx, 0
        je      bad_number
        cmp     cx, 4
        ja      bad_number

        mov     di, offset buf+2
        xor     ax, ax
parse_number:
        mov     bx, 10
        mul     bx                      ; AX = AX * 10
        mov     bl, [di]
        sub     bl, '0'
        cmp     bl, 9
        ja      bad_number
        xor     bh, bh
        add     ax, bx
        inc     di
        loop    parse_number

        cmp     ax, [bp+6]              ; 小于下界
        jb      bad_number
        cmp     ax, [bp+8]              ; 大于上界
        ja      bad_number
        jmp     number_ok

bad_number:
        PRINT_STR msg_bad
        jmp     read_again

number_ok:
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     bp
        ret                             ; 远过程，汇编为 retf
read_number endp

code    ends
        end
