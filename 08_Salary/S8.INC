; ==================================================================
; S8.INC —— 第八次作业公共包含文件
; 宏定义 + 外部符号声明（用条件汇编避免重复定义）
; ==================================================================

; ---------- 宏：输出 DL 中的字符 ----------
PUTCH   MACRO
        mov     ah, 02h
        int     21h
ENDM

; ---------- 宏：输出一个字符常量 ----------
PRINT_CHR MACRO ch
        mov     dl, ch
        PUTCH
ENDM

; ---------- 宏：回车换行 ----------
NEWLINE MACRO
        PRINT_CHR 0dh
        PRINT_CHR 0ah
ENDM

; ---------- 外部符号 ----------
IFNDEF  HAVE_FILL_TABLE
EXTRN   FILL_TABLE:FAR
ENDIF

IFNDEF  HAVE_PRINT_TABLE
EXTRN   PRINT_TABLE:FAR
ENDIF

IFNDEF  HAVE_TABLE_DATA
EXTRN   TABLE_DATA:BYTE
ENDIF

IFNDEF  HAVE_YEARS
EXTRN   YEARS:BYTE
ENDIF

IFNDEF  HAVE_REVENUES
EXTRN   REVENUES:DWORD
ENDIF

IFNDEF  HAVE_EMPLOYEES
EXTRN   EMPLOYEES:WORD
ENDIF
