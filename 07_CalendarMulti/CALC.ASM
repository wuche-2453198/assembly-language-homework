; 第七次作业：计算模块
; 提供 days_in_month、first_weekday 两个远过程，以及段内近过程 is_leap。

HAVE_DAYS_IN_MONTH  EQU 1
HAVE_FIRST_WEEKDAY  EQU 1
include cal.inc

data    segment public 'DATA'
month_days db   31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31
data    ends

code    segment
        assume  cs:code, ds:data
        public  days_in_month, first_weekday

; ------------------------------------------------------------------
; days_in_month：远过程，栈传参
; 入口：[bp+6]=year，[bp+8]=month
; 出口：AX = 该月天数
; ------------------------------------------------------------------
days_in_month proc far
        push    bp
        mov     bp, sp
        push    bx
        push    cx
        push    dx

        mov     bx, [bp+8]              ; month
        dec     bx
        mov     al, month_days[bx]
        xor     ah, ah
        mov     cx, ax                  ; CX = 天数

        cmp     bx, 1                   ; 是否二月
        jne     dim_done

        mov     ax, [bp+6]              ; year
        call    is_leap                 ; 段内近调用
        test    ax, ax
        jz      dim_done
        inc     cx                      ; 闰年二月 29 天

dim_done:
        mov     ax, cx
        pop     dx
        pop     cx
        pop     bx
        pop     bp
        ret
days_in_month endp

; ------------------------------------------------------------------
; is_leap：近过程，AX=year，返回 AX=0/1
; ------------------------------------------------------------------
is_leap proc near
        push    bx
        push    cx
        push    dx
        mov     cx, ax

        mov     ax, cx
        xor     dx, dx
        mov     bx, 4
        div     bx
        test    dx, dx
        jnz     not_leap

        mov     ax, cx
        xor     dx, dx
        mov     bx, 100
        div     bx
        test    dx, dx
        jnz     leap

        mov     ax, cx
        xor     dx, dx
        mov     bx, 400
        div     bx
        test    dx, dx
        jz      leap

not_leap:
        xor     ax, ax
        jmp     leap_done
leap:
        mov     ax, 1
leap_done:
        pop     dx
        pop     cx
        pop     bx
        ret
is_leap endp

; ------------------------------------------------------------------
; first_weekday：远过程，寄存器传参
; 入口：AX=year，BX=month
; 出口：AX=0~6（0=Sunday），Zeller 同余式
; ------------------------------------------------------------------
first_weekday proc far
        push    bp
        mov     bp, sp
        sub     sp, 8                   ; [bp-2]=year, [bp-4]=month, [bp-6]=K, [bp-8]=J
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     [bp-2], ax
        mov     [bp-4], bx
        cmp     word ptr [bp-4], 3
        jae     fw_month_ok
        add     word ptr [bp-4], 12     ; 1、2 月看作上一年的 13、14 月
        dec     word ptr [bp-2]

fw_month_ok:
        mov     ax, [bp-2]
        mov     bx, 100
        xor     dx, dx
        div     bx
        mov     [bp-8], ax              ; J = year / 100
        mov     [bp-6], dx              ; K = year % 100

        ; term1 = 13*(month+1)/5
        mov     ax, [bp-4]
        inc     ax
        mov     bx, 13
        mul     bx
        mov     bx, 5
        xor     dx, dx
        div     bx
        mov     si, ax

        ; di = K/4 + J/4 + 5*J
        mov     ax, [bp-6]
        xor     dx, dx
        mov     bx, 4
        div     bx
        mov     di, ax

        mov     ax, [bp-8]
        xor     dx, dx
        mov     bx, 4
        div     bx
        add     di, ax

        mov     ax, [bp-8]
        mov     bx, 5
        mul     bx
        add     di, ax

        ; sum = 1 + term1 + K + (K/4 + J/4 + 5*J)
        add     si, di
        add     si, [bp-6]
        inc     si

        ; weekday = (sum % 7 + 6) % 7
        mov     ax, si
        xor     dx, dx
        mov     bx, 7
        div     bx
        mov     ax, dx
        add     ax, 6
        cmp     ax, 7
        jb      fw_done
        sub     ax, 7

fw_done:
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        mov     sp, bp
        pop     bp
        ret
first_weekday endp

code    ends
        end
