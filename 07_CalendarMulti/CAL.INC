; ==================================================================
; CAL.INC —— 第七次作业公共包含文件
; 内容：宏定义 + 外部符号声明（用条件汇编避免重复定义）
; ==================================================================

; ---------- 宏：输出以 '$' 结尾的字符串 ----------
PRINT_STR MACRO text
        mov     ah, 09h
        mov     dx, offset text
        int     21h
ENDM

; ---------- 宏：输出一个字符 ----------
PRINT_CHR MACRO ch
        mov     ah, 02h
        mov     dl, ch
        int     21h
ENDM

; ---------- 宏：回车换行 ----------
NEWLINE MACRO
        PRINT_CHR 0dh
        PRINT_CHR 0ah
ENDM

; ---------- 宏：输出 count 个空格 ----------
PAD_SPACES MACRO count
        LOCAL   pad_loop, pad_done
        push    cx
        mov     cx, count
        jcxz    pad_done                ; count=0 时 loop 会循环 65536 次
pad_loop:
        PRINT_CHR ' '
        loop    pad_loop
pad_done:
        pop     cx
ENDM

; ---------- 外部符号 ----------
; 定义某个符号的模块先定义 HAVE_xxx，本文件就不再 EXTRN 它
IFNDEF  HAVE_READ_NUMBER
EXTRN   READ_NUMBER:FAR
ENDIF

IFNDEF  HAVE_PRINT_CALENDAR
EXTRN   PRINT_CALENDAR:FAR
ENDIF

IFNDEF  HAVE_DAYS_IN_MONTH
EXTRN   DAYS_IN_MONTH:FAR
ENDIF

IFNDEF  HAVE_FIRST_WEEKDAY
EXTRN   FIRST_WEEKDAY:FAR
ENDIF

IFNDEF  HAVE_YEAR
EXTRN   YEAR:WORD
ENDIF

IFNDEF  HAVE_MONTH
EXTRN   MONTH:WORD
ENDIF
