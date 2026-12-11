; 第六次作业：输出日历
; 输入年份 1900~2099、月份 1~12，输出该月日历。
; 程序分成两个代码段：
;   code1：主过程，负责输入参数和调用
;   code2：日历相关过程（read_number、print_calendar 等）
; 参数传递分别使用寄存器、数据段变量和栈，见各过程注释。

stack   segment stack
        db      4096 dup(0)
stack   ends

data    segment
year    dw      0
month   dw      0
days    dw      0
weekday dw      0
buf     db      5, 0, 5 dup(0)          ; 最多 4 位数字 + 回车

msg_year db     'Please input year (1900-2099): $'
msg_month db    'Please input month (1-12): $'
msg_bad db      'Invalid input, try again.', 0dh, 0ah, '$'
msg_lf  db      0ah, '$'
msg_crlf db     0dh, 0ah, '$'
msg_days db     'Su Mo Tu We Th Fr Sa', 0dh, 0ah, '$'
msg_2sp db      '  $'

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

month_days db   31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31
data    ends

; ==================================================================
; 第一个代码段：主过程
; ==================================================================
code1   segment
        assume  cs:code1, ds:data, ss:stack
start:
        mov     ax, data
        mov     ds, ax
        mov     es, ax
        cld

        ; 寄存器/栈混合传参：DX=提示串，栈上是 min、max
        mov     dx, offset msg_year
        mov     ax, 2099
        push    ax
        mov     ax, 1900
        push    ax
        call    far ptr read_number
        add     sp, 4
        mov     [year], ax

        mov     dx, offset msg_month
        mov     ax, 12
        push    ax
        mov     ax, 1
        push    ax
        call    far ptr read_number
        add     sp, 4
        mov     [month], ax

        mov     ah, 09h                 ; 月份输入后空一行
        mov     dx, offset msg_crlf
        int     21h

        call    far ptr print_calendar  ; code2 中的远过程

        mov     ax, 4c00h
        int     21h
code1   ends

; ==================================================================
; 第二个代码段：输入和日历输出过程
; ==================================================================
code2   segment
        assume  cs:code2, ds:data, ss:stack

; ------------------------------------------------------------------
; read_number：远过程，读入 min~max 的十进制整数
; 入口：DX = 提示串偏移；栈上 [bp+6]=min，[bp+8]=max（远过程参数）
; 出口：AX = 读入的数值
; 说明：提示串用寄存器 DX 传递，范围用栈传递。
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

        mov     ah, 09h                 ; 回显已经带回车，只补 LF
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
        mov     ah, 09h
        mov     dx, offset msg_bad
        int     21h
        jmp     read_again

number_ok:
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     bp
        retf
read_number endp

; ------------------------------------------------------------------
; print_calendar：远过程，没有参数，从数据段读取 year/month
; 说明：年份和月份通过数据段变量传递。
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

        ; days_in_month 使用栈传参：[bp+4]=month，[bp+6]=year
        mov     ax, [year]
        push    ax
        mov     ax, [month]
        push    ax
        call    days_in_month
        add     sp, 4
        mov     [days], ax

        ; calc_weekday 使用寄存器传参：AX=year，BX=month
        mov     ax, [year]
        mov     bx, [month]
        call    calc_weekday
        mov     [weekday], ax

        ; 年份、两个空格、月份名
        mov     ax, [year]
        call    print_year
        mov     ah, 09h
        mov     dx, offset msg_2sp
        int     21h
        mov     ax, [month]
        call    print_month_name
        mov     ah, 09h
        mov     dx, offset msg_crlf
        int     21h

        ; 星期表头
        mov     ah, 09h
        mov     dx, offset msg_days
        int     21h

        ; 第一行前面的空格：weekday * 3 个空格
        mov     cx, [weekday]
        jcxz    no_leading
leading_loop:
        mov     dl, ' '
        mov     ah, 02h
        int     21h
        mov     dl, ' '
        mov     ah, 02h
        int     21h
        mov     dl, ' '
        mov     ah, 02h
        int     21h
        loop    leading_loop

no_leading:
        mov     bx, 1                   ; BX = 日期
day_loop:
        mov     ax, bx
        call    print_day
        inc     bx
        inc     word ptr [weekday]
        cmp     word ptr [weekday], 7
        jb      no_wrap
        mov     ah, 09h
        mov     dx, offset msg_crlf
        int     21h
        mov     word ptr [weekday], 0
no_wrap:
        cmp     bx, [days]
        jbe     day_loop

        cmp     word ptr [weekday], 0   ; 最后一行未满 7 天
        je      calendar_done
        mov     ah, 09h
        mov     dx, offset msg_crlf
        int     21h

calendar_done:
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        pop     bp
        retf
print_calendar endp

; ------------------------------------------------------------------
; days_in_month：近过程，栈传参
; 入口：[bp+4]=month，[bp+6]=year
; 出口：AX = 该月天数
; ------------------------------------------------------------------
days_in_month proc near
        push    bp
        mov     bp, sp
        push    bx
        push    cx

        mov     bx, [bp+4]              ; month
        dec     bx
        mov     al, month_days[bx]
        xor     ah, ah
        mov     cx, ax                  ; CX = 天数

        cmp     bx, 1                   ; 是否二月
        jne     days_done
        mov     ax, [bp+6]              ; year
        call    is_leap
        test    ax, ax
        jz      days_done
        inc     cx

days_done:
        mov     ax, cx
        pop     cx
        pop     bx
        pop     bp
        ret
days_in_month endp

; ------------------------------------------------------------------
; is_leap：近过程，AX 传入年份，AX 返回 0/1
; ------------------------------------------------------------------
is_leap proc near
        push    bx
        push    cx
        push    dx
        mov     cx, ax                  ; CX = year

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
; calc_weekday：近过程，寄存器传参
; 入口：AX=year，BX=month
; 出口：AX=0~6（0=星期日），使用 Zeller 同余式计算
; ------------------------------------------------------------------
calc_weekday proc near
        push    bp
        mov     bp, sp
        sub     sp, 8                   ; [bp-2]=year, [bp-4]=month, [bp-6]=K, [bp-8]=J
        push    bx
        push    cx
        push    dx
        push    si
        push    di

        mov     [bp-2], ax              ; year
        mov     [bp-4], bx              ; month
        cmp     word ptr [bp-4], 3
        jae     month_ok
        add     word ptr [bp-4], 12     ; 一月、二月看作上一年的 13、14 月
        dec     word ptr [bp-2]

month_ok:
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

        ; term2 = K/4
        mov     ax, [bp-6]
        xor     dx, dx
        mov     bx, 4
        div     bx
        mov     di, ax

        ; di = K/4 + J/4 + 5*J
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

        ; h = sum % 7，再转换为 0=Sunday..6=Saturday
        mov     ax, si
        xor     dx, dx
        mov     bx, 7
        div     bx
        mov     ax, dx
        add     ax, 6
        cmp     ax, 7
        jb      weekday_done
        sub     ax, 7

weekday_done:
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        mov     sp, bp
        pop     bp
        ret
calc_weekday endp

; ------------------------------------------------------------------
; print_year：AX=年份，输出 4 位十进制
; ------------------------------------------------------------------
print_year proc near
        push    bx
        push    dx

        mov     bx, 1000
        xor     dx, dx
        div     bx
        push    dx                      ; 保存余数，INT 21h 可能改变 DX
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
        mov     bl, dl                  ; 保存个位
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
; print_month_name：AX=月份，输出英文月份名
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
; print_day：AX=日期，输出 "%2d "（两位右对齐加一个空格）
; ------------------------------------------------------------------
print_day proc near
        push    bx
        mov     bl, 10
        div     bl                      ; AL=十位，AH=个位
        mov     bh, ah                  ; 保存个位
        cmp     al, 0
        jne     print_tens
        mov     dl, ' '
        jmp     print_tens_done
print_tens:
        mov     dl, al
        add     dl, '0'
print_tens_done:
        mov     ah, 02h
        int     21h

        mov     dl, bh
        add     dl, '0'
        mov     ah, 02h
        int     21h

        mov     dl, ' '
        mov     ah, 02h
        int     21h
        pop     bx
        ret
print_day endp

code2   ends
        end     start
