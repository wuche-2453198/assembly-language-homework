; 第七次作业：输出模块
; 提供远过程 print_calendar，以及段内近过程 print_year、print_month_name、print_day。

HAVE_PRINT_CALENDAR EQU 1
include cal.inc

data    segment public 'DATA'
msg_crlf  db    0dh, 0ah, '$'
msg_days  db    'Su Mo Tu We Th Fr Sa', 0dh, 0ah, '$'
days      dw    0
weekday   dw    0
month_tab dw    m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12
m1      db      'January$'
m2      db      'February$'
m3      db      'March$'
m4      db      'April$'
m5      db      'May$'
m6      db      'June$'
m7      db      'July$'
m8      db      'August$'
m9      db      'September$'
m10     db      'October$'
m11     db      'November$'
m12     db      'December$'
data    ends

code    segment
        assume  cs:code, ds:data
        public  print_calendar

; ------------------------------------------------------------------
; print_calendar：远过程，无参数，从数据段读取 year、month
; ------------------------------------------------------------------
print_calendar proc far
        push    bp
        mov     bp, sp
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        ; days_in_month(year, month)：远过程，栈传参
        mov     ax, [month]
        push    ax                      ; 先压 month
        mov     ax, [year]
        push    ax                      ; 再压 year
        call    far ptr days_in_month
        add     sp, 4
        mov     [days], ax

        ; first_weekday(year, month)：远过程，寄存器传参
        mov     ax, [year]
        mov     bx, [month]
        call    far ptr first_weekday
        mov     [weekday], ax

        ; 年份 + 两个空格 + 月份名
        mov     ax, [year]
        call    print_year
        PRINT_CHR ' '
        PRINT_CHR ' '
        mov     ax, [month]
        call    print_month_name
        PRINT_STR msg_crlf

        PRINT_STR msg_days

        ; 第一行前的空格：weekday * 3
        PAD_SPACES [weekday]

        mov     bx, 1                   ; BX = 日期
day_loop:
        mov     ax, bx
        call    print_day
        inc     bx
        inc     word ptr [weekday]
        cmp     word ptr [weekday], 7
        jb      no_wrap
        PRINT_STR msg_crlf
        mov     word ptr [weekday], 0
no_wrap:
        cmp     bx, [days]
        jbe     day_loop

        cmp     word ptr [weekday], 0   ; 最后一行未满 7 天
        je      cal_done
        PRINT_STR msg_crlf

cal_done:
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        pop     bp
        ret
print_calendar endp

; ------------------------------------------------------------------
; print_year：AX=年份，输出 4 位十进制（段内近过程）
; ------------------------------------------------------------------
print_year proc near
        push    bx
        push    dx

        mov     bx, 1000
        xor     dx, dx
        div     bx
        push    dx                      ; INT 21h 会改变 DX，先保存余数
        add     al, '0'
        mov     dl, al
        mov     ah, 02h
        int     21h
        pop     ax
        xor     dx, dx
        mov     bx, 100
        div     bx
        push    dx
        add     al, '0'
        mov     dl, al
        mov     ah, 02h
        int     21h
        pop     ax
        xor     dx, dx
        mov     bx, 10
        div     bx
        mov     bl, dl
        add     al, '0'
        mov     dl, al
        mov     ah, 02h
        int     21h
        mov     dl, bl
        add     dl, '0'
        mov     ah, 02h
        int     21h

        pop     dx
        pop     bx
        ret
print_year endp

; ------------------------------------------------------------------
; print_month_name：AX=月份，输出英文月份名（段内近过程）
; ------------------------------------------------------------------
print_month_name proc near
        push    ax
        push    bx
        push    dx
        dec     ax
        shl     ax, 1
        mov     bx, ax
        mov     dx, month_tab[bx]
        mov     ah, 09h
        int     21h
        pop     dx
        pop     bx
        pop     ax
        ret
print_month_name endp

; ------------------------------------------------------------------
; print_day：AX=日期，输出 "%2d "（段内近过程）
; ------------------------------------------------------------------
print_day proc near
        push    bx
        push    dx
        mov     bl, 10
        div     bl                      ; AL=十位，AH=个位
        mov     bh, ah
        cmp     al, 0
        jne     pd_tens
        mov     dl, ' '
        jmp     pd_tens_done
pd_tens:
        mov     dl, al
        add     dl, '0'
pd_tens_done:
        mov     ah, 02h
        int     21h

        mov     dl, bh
        add     dl, '0'
        mov     ah, 02h
        int     21h

        PRINT_CHR ' '
        pop     dx
        pop     bx
        ret
print_day endp

code    ends
        end
