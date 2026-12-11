; 课堂作业辅助程序：向 BIOS 键盘缓冲区预填按键
; 仅用于自动演示/截图：填好后立即退出，缓冲区内容保留，
; 随后运行的 BIOSKEY.EXE 会用 INT 16h 依次读到这些键。

stack   segment stack
        db      64 dup(0)
stack   ends

code    segment
        assume  cs:code, ss:stack
start:
        mov     ax, cs
        mov     ds, ax                  ; DS = 代码段，才能读 keys
        mov     ax, 40h
        mov     es, ax                  ; ES = BIOS 数据区
        mov     di, es:[1ch]            ; DI = 缓冲区尾指针
        mov     si, offset keys
        mov     cx, 5
copy_loop:
        mov     al, [si]
        mov     es:[di], al             ; ASCII
        inc     di
        mov     al, [si+1]
        mov     es:[di], al             ; 扫描码
        inc     di
        add     si, 2
        cmp     di, 3eh                 ; 缓冲区末尾 3Eh
        jb      no_wrap
        mov     di, 1eh                 ; 回绕到缓冲区开头
no_wrap:
        loop    copy_loop
        mov     es:[1ch], di            ; 更新尾指针

        mov     ax, 4c00h
        int     21h

; ASCII, 扫描码
keys    db      'a',1eh, 'b',30h, 'c',2eh, 0dh,1ch, 0,2ah
code    ends
        end     start
