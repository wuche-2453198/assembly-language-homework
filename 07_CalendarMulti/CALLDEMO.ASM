; 第七次作业（2）：近调用 / 远调用 / 返回的机器码与栈变化演示
; 用 DEBUG 单步观察：
;   debug CALLDEMO.EXE
;   u          ; 看 E8 xx xx（近调用）和 9A xx xx xx xx（远调用）
;   t          ; 单步进入过程，观察 CS:IP、SP 和栈中的返回地址
;   p          ; 一次执行完当前 call

stack   segment stack
        db      256 dup(0)
stack   ends

code1   segment
        assume  cs:code1, ss:stack
start:
        call    near_proc               ; 段内近调用：E8，只压返回 IP
        call    far ptr far_proc        ; 段间远调用：9A，压返回 CS 和 IP
        mov     ax, 4c00h
        int     21h

near_proc proc near
        ret                             ; C3：弹出返回 IP
near_proc endp
code1   ends

code2   segment
        assume  cs:code2
far_proc proc far
        ret                             ; CB：弹出返回 IP 和 CS
far_proc endp
code2   ends
        end     start
