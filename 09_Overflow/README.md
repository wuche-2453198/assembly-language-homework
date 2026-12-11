# 第九次作业：重写溢出中断服务程序

## 题目

1. 了解标志寄存器；
2. 了解中断服务程序的调用过程，中断号和中断向量在实模式下的对应关系；
3. 了解重写中断服务程序的基本流程；
4. 理解一次计算会同时根据运算结果置进位/借位标志 CF（无符号数）和溢出标志 OF（有符号数），当 OF 被置 1 表示运算结果错误；
5. 分析“除零中断”和“溢出中断”异常时，硬件层、操作系统层、语言层（C、Java、Python 等）各自怎么处理；
6. C 语言对溢出是“NB”行为，程序有一定风险。

基本要求：

1. C 语言中用内联汇编解决溢出报错；
2. 不用 `JO` 或 `JNO` 逻辑；
3. 重写 `INTO`（4 号中断）的中断服务程序。

## 文件

| 文件 | 说明 |
| --- | --- |
| `OVERFLOW.ASM` / `OVERFLOW.EXE` | 16 位 DOS 程序：保存原 INT 4 向量、安装新处理程序、用 INTO 触发、恢复向量 |
| `OVERFLOW.C` | C 语言：先演示默认的“NB”行为，再用内联汇编（`seto`）检测溢出 |
| `OVERFLOW_C.TXT` | C 程序的运行结果和 `add_overflow` 的 32 位反汇编 |
| `BUILD.BAT` | 汇编、链接 |
| `assets/build.png` | 汇编、链接截图 |
| `assets/run.png` | `OVERFLOW.EXE` 运行截图 |

## 运行

```bat
OVERFLOW
```

输出：

```text
before: 7FFFh + 1 sets OF, then INTO
INT 4 handler: signed overflow detected!
INTO returned, OF cleared, exit normally.
second INTO did nothing: OF is 0 now.
```

![运行结果](assets/run.png)

C 程序：

```bat
gcc -O0 OVERFLOW.C -o OVERFLOW_C.EXE
OVERFLOW_C.EXE
```

```text
C default : 2147483647 + 1 = -2147483648  (no error reported)
inline asm: overflow detected, result discarded
inline asm: 100 + 200 = 300
```

## 一、标志寄存器

8086 的 FLAGS 寄存器中与本作业有关的两位：

| 位 | 名称 | 含义 |
| ---: | --- | --- |
| 0 | CF | 进位/借位，**无符号数**运算溢出时为 1 |
| 11 | OF | 溢出，**有符号数**结果超出范围时为 1 |

同一次加法会同时更新两位，但含义不同。例如：

```asm
mov  al, 0ffh
add  al, 1          ; CF=1, OF=0：无符号 255+1 进位，有符号 -1+1=0 正确
mov  al, 7fh
add  al, 1          ; CF=0, OF=1：无符号 127+1=128 正常，有符号 127+1 溢出
```

判断“结果是否错误”要看数据是有符号还是无符号：有符号看 OF，无符号看 CF。

## 二、中断号和中断向量

实模式下，中断向量表固定在内存最低的 1 KB（`0000:0000`~`0000:03FF`），每个中断占 4 字节：

```text
向量地址 = 中断号 × 4
低 2 字节 = 处理程序入口的 IP
高 2 字节 = 处理程序入口的 CS
```

| 中断号 | 向量地址 | 用途 |
| ---: | --- | --- |
| 0 | `0000:0000` | 除法错误（除零、商溢出） |
| 4 | `0000:0010` | 溢出（`INTO`，OF=1 时触发） |
| 21h | `0000:0084` | DOS 功能调用 |

用 DEBUG 可以查看：

```text
-d 0:0 L 10          ; 看 0~3 号中断的向量
-d 0:10 L 4          ; 看 4 号中断（INTO）的向量
```

题目截图里 `0070:0008` 处的 `FE38 / 2C00 / CF` 就是某个环境下 4 号中断处理程序的机器码，它没有实际内容，执行到 `IRET` 就返回，所以默认的 `INTO` 什么也不做。

## 三、中断服务程序的调用过程

以 `INTO` 为例，CPU 发现 OF=1 时：

1. 取中断号 4，查向量表 `0000:0010`，得到处理程序的 CS:IP；
2. 依次把 **FLAGS、CS、IP** 压栈（顺序：先 FLAGS，再 CS，最后 IP，所以栈顶是 IP）；
3. 清除 IF 和 TF（进入中断处理，禁止可屏蔽中断和单步）；
4. 跳转到处理程序执行。

处理程序末尾的 `IRET` 依次弹出 **IP、CS、FLAGS**，回到被中断的指令继续执行。

因此处理程序入口处的栈是：

```text
[SP]   = 返回 IP
[SP+2] = 返回 CS
[SP+4] = 保存的 FLAGS
```

本程序正是利用这一点，把 `[bp+6]` 处的 FLAGS 副本的 OF 位清 0，`IRET` 之后 OF 就变成 0 了。

## 四、重写中断服务程序的流程

```asm
; 1. 保存原向量
mov  ax, 3504h          ; AH=35h 取向量，AL=中断号
int  21h                ; 返回 ES:BX
mov  [old_ip], bx
mov  [old_cs], es

; 2. 安装新向量（DS:DX = 处理程序）
push ds
mov  dx, offset handler
mov  ax, seg handler
mov  ds, ax
mov  ax, 2504h          ; AH=25h 设向量，AL=中断号
int  21h
pop  ds

; 3. 触发
mov  ax, 7fffh
add  ax, 1              ; OF=1
into                    ; 转 INT 4

; 4. 恢复原向量
push ds
mov  ax, [old_cs]
mov  ds, ax
mov  dx, [old_ip]
mov  ax, 2504h
int  21h
pop  ds
```

处理程序：

```asm
handler proc far
        push    ax
        push    dx
        push    ds
        ...                     ; 输出提示
        pop     ds
        pop     dx
        pop     ax

        ; 清掉栈中 FLAGS 的 OF（第 11 位）
        push    bp
        mov     bp, sp
        and     word ptr [bp+6], 0f7ffh
        pop     bp

        iret
handler endp
```

要点：

- 处理程序必须是 `far`，用 `IRET` 返回；
- 入口保存、出口恢复自己用到的寄存器；
- 栈上的 FLAGS 是 CPU 压入的副本，改它就能改变 `IRET` 后的标志；
- 改完向量后一定要恢复，否则程序退出后 4 号中断仍指向已被释放的代码，后续程序执行 `INTO` 会崩溃。

程序运行结果里，第二次 `INTO` 没有任何输出，说明 OF 确实被清 0 了，也说明处理程序正确修改了栈上的 FLAGS。

## 五、不用 JO / JNO

`JO`/`JNO` 是根据 OF 跳转的指令，题目要求不用它们。本程序的做法是：

- **汇编程序**：用 `INTO` 让硬件自己判断 OF，OF=1 时自动进入 4 号中断，不写任何条件跳转；
- **C 程序**：用 `seto` 把 OF 取到一个字节变量，再由 C 的 `if` 判断，同样没有 `JO`/`JNO`。

`seto` 只是把标志位复制到操作数，不改变程序流程，属于“读标志”而不是“按标志跳转”。

## 六、除零中断和溢出中断的三层处理

### 硬件层

- `DIV`/`IDIV` 的商超出目标寄存器范围（除零或商太大）时，CPU 产生 **0 号中断**（除法错误）；
- `INTO` 在 OF=1 时产生 **4 号中断**；
- CPU 只负责“查向量、压栈、跳转”，处理程序里做什么由软件决定。默认的 0 号处理程序通常是打印 `Divide overflow` 并终止程序。

### 操作系统层

- DOS 把 0 号中断指向自己的处理程序：显示 `Divide overflow`，终止当前程序，回到命令提示符；
- Windows/Linux 把除零、溢出映射成异常（`#DE`、`#OF`），交给内核的异常处理，再转成信号或结构化异常（Linux 的 `SIGFPE`、Windows 的 `EXCEPTION_INT_DIVIDE_BY_ZERO`），默认终止进程；
- 操作系统保护模式下不允许用户程序随意改中断向量/IDT，改写处理程序要通过系统提供的接口（如 DOS 的 25h/35h，Windows 的 VEH/SEH）。

### 语言层

| 语言 | 整数溢出 | 除零 |
| --- | --- | --- |
| C/C++ | 有符号溢出是**未定义行为**，通常静默回绕，不报错 | 整数除零是未定义行为，通常崩溃（`SIGFPE`） |
| Java | 静默回绕（`int` 溢出得到错误结果，不抛异常） | 抛 `ArithmeticException` |
| Python | 整数是任意精度，不会溢出 | 抛 `ZeroDivisionError` |

C 的“NB”行为就是指：有符号溢出不做检查，结果直接回绕，程序继续跑，错误可能传播到很远的地方才暴露。所以要求 1 让我们用内联汇编主动检查 OF。

## 七、C 语言用内联汇编解决溢出报错

`OVERFLOW.C` 中的核心函数：

```c
static int add_overflow(int a, int b, int *result)
{
    unsigned char ov;

    __asm__ volatile (
        "movl  %2, %%eax\n\t"
        "addl  %3, %%eax\n\t"
        "movl  %%eax, %0\n\t"
        "seto  %1\n\t"
        : "=m"(*result), "=q"(ov)
        : "r"(a), "r"(b)
        : "eax", "cc"
    );

    return ov;
}
```

- `addl` 执行加法并按结果设置 OF；
- `seto` 紧接着把 OF 复制到 `ov`（0 或 1），**没有跳转**；
- 返回 `ov`，调用者据此决定是否采用结果。

`main` 里先演示 C 的默认行为：

```c
r = max + one;      /* 2147483647 + 1，结果回绕成 -2147483648，不报错 */
```

再用 `add_overflow` 检测并丢弃错误结果。反汇编（`OVERFLOW_C.TXT`）中可以看到：

```text
  12:  01 d8          add    eax,ebx
  14:  89 01          mov    DWORD PTR [ecx],eax
  16:  0f 90 c2       seto   dl
```

`add` 之后紧跟 `seto`，整个函数里没有 `jo`/`jno`。

## 汇编与链接

```bat
BUILD.BAT
```

或：

```bat
masm OVERFLOW.ASM;
link OVERFLOW.OBJ;
```

![汇编与链接](assets/build.png)

## 小结

- 有符号溢出看 OF，无符号进位看 CF；
- `INTO` 是硬件根据 OF 触发 4 号中断的指令，用它就不需要 `JO`/`JNO`；
- 中断向量 = 中断号 × 4，处理程序入口是 4 字节的 CS:IP；
- 重写向量的四步：取旧向量、设新向量、使用、恢复旧向量；
- 处理程序里改栈上的 FLAGS 可以改变 `IRET` 后的标志；
- C 默认不检查溢出，用内联汇编读 OF 才能可靠地发现错误。
