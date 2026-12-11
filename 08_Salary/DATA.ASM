; 第八次作业：工资计算（数据模块）
; data 段：21 年的年份字符串、总收入（dword）、雇员数（word）
; table 段：21 条记录，每条 16 字节，由 FILL.ASM 填写

HAVE_TABLE_DATA  EQU 1
HAVE_YEARS       EQU 1
HAVE_REVENUES    EQU 1
HAVE_EMPLOYEES   EQU 1
include s8.inc

data    segment public 'DATA'
        public  years, revenues, employees
years     db  '1975','1976','1977','1978','1979','1980','1981'
          db  '1982','1983','1984','1985','1986','1987','1988'
          db  '1989','1990','1991','1992','1993','1994','1995'

revenues  dd  16,22,382,1356,2390,8000,16000,24486,50065,97479
          dd  140417,197514,345980,590827,803530,1183000
          dd  1843000,2759000,3753000,4649000,5937000

employees dw  3,7,9,13,28,38,130,220,476,778,1001,1442
          dw  2258,2793,4037,5635,8226,11542,14430,15257,17800
data    ends

; 每条记录 16 字节：
;   +0  年份（4 字节）      +4  空格
;   +5  收入（dword 4 字节） +9  空格
;   +10 雇员（word 2 字节）  +12 空格
;   +13 人均（word 2 字节）  +15 空格
table   segment public 'TABLE'
        public  table_data
table_data db 21*16 dup(0)
table   ends
        end
