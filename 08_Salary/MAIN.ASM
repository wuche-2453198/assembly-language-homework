; 第八次作业：工资计算（主模块）
; 设置 DS、ES，调用 fill_table 填表，再调用 print_table 输出

include s8.inc

stack   segment stack
        db      4096 dup(0)
stack   ends

table   segment public 'TABLE'
table   ends

data    segment public 'DATA'
data    ends

code    segment
        assume  cs:code, ds:data, es:table, ss:stack
start:
        mov     ax, data
        mov     ds, ax
        mov     ax, seg table_data      ; table 段由 DATA.ASM 定义
        mov     es, ax

        call    far ptr fill_table
        call    far ptr print_table

        mov     ax, 4c00h
        int     21h
code    ends
        end     start
