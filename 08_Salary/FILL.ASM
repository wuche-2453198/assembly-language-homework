; 第八次作业：工资计算（计算模块）
; fill_table：把 data 段的数据写入 table 段，并计算人均收入（取整）
; 32 位收入除以 16 位雇员数，用两步除法避免商超过 16 位时溢出

HAVE_FILL_TABLE EQU 1
include s8.inc

table   segment public 'TABLE'
table   ends

data    segment public 'DATA'
data    ends

code    segment
        assume  cs:code, ds:data, es:table
        public  fill_table

; ------------------------------------------------------------------
; fill_table：远过程，无参数
; 入口：DS = data 段，ES = table 段
; 出口：table 段填好 21 条记录
; ------------------------------------------------------------------
fill_table proc far
        push    bp
        mov     bp, sp
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     di, offset table_data   ; ES:DI 指向 table 记录
        xor     si, si                  ; SI = 记录序号 0~20
        mov     cx, 21
fill_loop:
        push    cx                      ; 保存循环计数

        ; ---- 年份：4 字节 ----
        mov     bx, si
        shl     bx, 1
        shl     bx, 1                   ; BX = 4*i
        mov     ax, [bx+years]
        mov     es:[di], ax
        mov     ax, [bx+years+2]
        mov     es:[di+2], ax
        mov     byte ptr es:[di+4], ' '

        ; ---- 收入：dword 4 字节 ----
        mov     ax, [bx+revenues]
        mov     es:[di+5], ax
        mov     ax, [bx+revenues+2]
        mov     es:[di+7], ax
        mov     byte ptr es:[di+9], ' '

        ; ---- 雇员：word 2 字节 ----
        mov     ax, si
        shl     ax, 1                   ; AX = 2*i
        mov     bx, ax
        mov     ax, [bx+employees]
        mov     es:[di+10], ax
        mov     byte ptr es:[di+12], ' '

        ; ---- 人均 = 收入 / 雇员 ----
        ; 除数在 CX 中；被除数是 32 位，先除高字，再用余数带低字除一次
        mov     cx, ax                  ; CX = 雇员数（除数）
        mov     ax, si
        shl     ax, 1
        shl     ax, 1                   ; AX = 4*i
        mov     bx, ax
        mov     ax, [bx+revenues]       ; AX = 收入低 16 位
        mov     dx, [bx+revenues+2]     ; DX = 收入高 16 位

        mov     bx, ax                  ; BX = 低字
        mov     ax, dx                  ; AX = 高字
        xor     dx, dx
        div     cx                      ; AX = 高字/除数，DX = 余数
        mov     ax, bx                  ; AX = 低字
        div     cx                      ; DX:AX / 除数，商在 AX
        mov     es:[di+13], ax          ; 人均收入（取整）
        mov     byte ptr es:[di+15], ' '

        add     di, 16
        inc     si
        pop     cx
        loop    fill_loop

        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        pop     bp
        ret
fill_table endp

code    ends
        end
