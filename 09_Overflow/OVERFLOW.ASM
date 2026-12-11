; 第九次作业：重写溢出中断服务程序（INT 4 / INTO）
; 1. 保存原 INT 4 向量，安装新的处理程序；
; 2. 用 7FFFh + 1 置 OF，执行 INTO 触发 INT 4；
; 3. 处理程序输出提示，并把栈中保存的 FLAGS 的 OF 位清 0；
; 4. 返回后恢复原向量，正常退出。
; 全程不用 JO / JNO。

stack   segment stack
        db      256 dup(0)
stack   ends

data    segment
old_ip  dw      0
old_cs  dw      0
msg1    db      'before: 7FFFh + 1 sets OF, then INTO', 0dh, 0ah, '$'
msg2    db      'INTO returned, OF cleared, exit normally.', 0dh, 0ah, '$'
msg3    db      'second INTO did nothing: OF is 0 now.', 0dh, 0ah, '$'
msg4    db      'INT 4 handler: signed overflow detected!', 0dh, 0ah, '$'
data    ends

code    segment
        assume  cs:code, ds:data, ss:stack
start:
        mov     ax, data
        mov     ds, ax

        ; ---- 保存原 INT 4 向量 ----
        mov     ax, 3504h
        int     21h                     ; ES:BX = 原向量
        mov     [old_ip], bx
        mov     [old_cs], es

        ; ---- 安装新向量（DS:DX = 处理程序）----
        push    ds
        mov     dx, offset handler
        mov     ax, seg handler
        mov     ds, ax
        mov     ax, 2504h
        int     21h
        pop     ds

        mov     ah, 09h
        mov     dx, offset msg1
        int     21h

        ; ---- 置 OF 并触发 INTO ----
        mov     ax, 7fffh
        add     ax, 1                   ; 7FFFh+1 = 8000h，有符号溢出，OF=1
        into                            ; OF=1 时转 INT 4

        mov     ah, 09h
        mov     dx, offset msg2
        int     21h

        into                            ; 处理程序已清 OF，这次不会触发 INT 4
        mov     ah, 09h
        mov     dx, offset msg3
        int     21h

        ; ---- 恢复原向量 ----
        push    ds
        mov     ax, [old_cs]
        mov     ds, ax
        mov     dx, [old_ip]
        mov     ax, 2504h
        int     21h
        pop     ds

        mov     ax, 4c00h
        int     21h

; ------------------------------------------------------------------
; handler：新的 INT 4 处理程序（远过程，以 IRET 返回）
; 进入时栈：IP、CS、FLAGS（由 CPU 压入）
; ------------------------------------------------------------------
handler proc far
        push    ax
        push    dx
        push    ds

        mov     ax, data
        mov     ds, ax
        mov     ah, 09h
        mov     dx, offset msg4
        int     21h

        pop     ds
        pop     dx
        pop     ax

        ; 清除栈中 FLAGS 的 OF 位（第 11 位），IRET 后 OF=0
        push    bp
        mov     bp, sp
        and     word ptr [bp+6], 0f7ffh
        pop     bp

        iret
handler endp

code    ends
        end     start
