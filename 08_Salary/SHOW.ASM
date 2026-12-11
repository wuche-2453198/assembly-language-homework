; 第八次作业：工资计算（输出模块）
; print_table：按行输出 table 段的 21 条记录，数字右对齐

HAVE_PRINT_TABLE EQU 1
include s8.inc

table   segment public 'TABLE'
table   ends

data    segment public 'DATA'
numbuf    db  12 dup(' ')               ; 十进制数字缓冲区
numwidth  dw  0                         ; 输出宽度
data    ends

code    segment
        assume  cs:code, ds:data, es:table
        public  print_table

; ------------------------------------------------------------------
; print_table：远过程，无参数
; 入口：DS = data 段，ES = table 段
; ------------------------------------------------------------------
print_table proc far
        push    bp
        mov     bp, sp
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     di, offset table_data
        mov     cx, 21
row_loop:
        push    cx

        ; ---- 年份：直接输出 4 个字符 ----
        mov     bx, di
        mov     cx, 4
year_loop:
        mov     dl, es:[bx]
        PUTCH
        inc     bx
        loop    year_loop

        ; ---- 收入：dword，右对齐 12 列 ----
        mov     ax, es:[di+5]
        mov     dx, es:[di+7]
        mov     cx, 12
        call    print_num

        ; ---- 雇员：word，零扩展后右对齐 12 列 ----
        mov     ax, es:[di+10]
        xor     dx, dx
        mov     cx, 12
        call    print_num

        ; ---- 人均：word，右对齐 12 列 ----
        mov     ax, es:[di+13]
        xor     dx, dx
        mov     cx, 12
        call    print_num

        NEWLINE
        add     di, 16
        pop     cx
        loop    row_loop

        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        pop     bp
        ret
print_table endp

; ------------------------------------------------------------------
; print_num：输出 DX:AX 中的无符号十进制数，右对齐到 CX 列
; 入口：DX:AX = 数值，CX = 宽度
; ------------------------------------------------------------------
print_num proc near
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     [numwidth], cx
        xor     si, si                  ; SI = 位数
        mov     di, offset numbuf+12    ; 从缓冲区末尾向前存
        mov     bx, 10

        or      ax, ax                  ; 数值为 0 时单独处理
        jnz     num_div
        or      dx, dx
        jnz     num_div
        dec     di
        mov     byte ptr [di], '0'
        inc     si
        jmp     num_pad

num_div:
        ; DX:AX / 10：先除高字，再用余数带低字除
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     bx                      ; AX = 高字/10，DX = 余数
        mov     cx, ax                  ; CX = 高字商
        pop     ax
        div     bx                      ; DX:AX / 10，AX = 低字商，DX = 余数(0~9)

        add     dl, '0'
        dec     di
        mov     [di], dl                ; 余数就是当前最低位
        inc     si
        mov     dx, cx                  ; 新的高字
        or      dx, dx
        jnz     num_div
        test    ax, ax
        jnz     num_div

num_pad:
        mov     cx, [numwidth]          ; 需要补的空格数 = 宽度 - 位数
        sub     cx, si
        jbe     num_out
pad_loop:
        PRINT_CHR ' '
        loop    pad_loop

num_out:
        mov     cx, si
        mov     bx, di
out_loop:
        mov     dl, [bx]
        PUTCH
        inc     bx
        loop    out_loop

        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
print_num endp

code    ends
        end
