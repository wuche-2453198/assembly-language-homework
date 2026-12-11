; 第七次作业：多模块实现输出日历（主模块）
; 本模块：栈段、数据段、主过程；调用输入模块和输出模块的远过程。

HAVE_YEAR       EQU 1
HAVE_MONTH      EQU 1
include cal.inc

stack   segment stack
        db      4096 dup(0)
stack   ends

data    segment public 'DATA'
        public  year, month
year    dw      0
month   dw      0
msg_year  db    'Please input year (1900-2099): $'
msg_month db    'Please input month (1-12): $'
data    ends

code    segment
        assume  cs:code, ds:data, ss:stack
start:
        mov     ax, data                ; 合并后的数据段
        mov     ds, ax
        mov     es, ax
        cld

        ; 远调用 read_number，范围参数用栈传递
        mov     ax, 2099
        push    ax
        mov     ax, 1900
        push    ax
        mov     dx, offset msg_year
        call    far ptr read_number
        add     sp, 4
        mov     [year], ax

        mov     ax, 12
        push    ax
        mov     ax, 1
        push    ax
        mov     dx, offset msg_month
        call    far ptr read_number
        add     sp, 4
        mov     [month], ax

        NEWLINE                         ; 月份输入后空一行

        call    far ptr print_calendar  ; 输出模块的远过程

        mov     ax, 4c00h
        int     21h
code    ends
        end     start
