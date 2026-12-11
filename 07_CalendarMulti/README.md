# 第七次作业：多模块实现输出日历

## 题目

1. 改写作业 6，采用多模块方式（按逻辑功能至少分为 3 个以上源程序），在多模块下尝试过程调用及宏汇编（Macro）机制。
2. 比较之前在一个代码段中、多个代码段间、多个文件间 `call` 指令对应的机器码有什么不同？执行时 CS、IP 的保存和恢复方式有什么不同？单步执行时观察 `call` 和 `ret` 前后 CS、IP、SP 等寄存器和栈内容的变化。

## 文件

| 文件 | 说明 |
| --- | --- |
| `CAL.INC` | 公共包含文件：4 个宏 + 外部符号声明（条件汇编） |
| `MAIN.ASM` | 主模块：栈段、数据段、主过程 |
| `INPUT.ASM` | 输入模块：远过程 `read_number` |
| `CALC.ASM` | 计算模块：远过程 `days_in_month`、`first_weekday`，近过程 `is_leap` |
| `OUTPUT.ASM` | 输出模块：远过程 `print_calendar`，近过程 `print_year`、`print_month_name`、`print_day` |
| `CALLDEMO.ASM` | 演示近调用/远调用的机器码与栈变化，配合 DEBUG 观察 |
| `BUILD.BAT` | 汇编、链接脚本 |
| `MAIN.EXE` | 由 4 个模块链接生成 |
| `CALLDEMO.EXE` | 调用演示程序 |
| `RUN.TXT` | 输入 `2026`、`11` 的实际输出 |
| `assets/build.png` | 4 次 MASM + 2 次 LINK 的截图 |
| `assets/run.png` | 运行结果截图 |
| `assets/debug.png` | DEBUG 单步观察 CS、IP、SP 的截图 |

## 环境准备

先按根目录 [README](../README.md) 的“环境准备”把仓库挂载为 C: 盘，然后进入本题目录：

```bat
cd \07_CalendarMulti
```

## 多模块的划分

程序按功能拆成 4 个源程序，每个源程序是一个独立的模块（独立的 `.ASM`、`.OBJ`）：

```text
MAIN.ASM     主过程：初始化、读入年份月份、调用输出
INPUT.ASM    输入：read_number（远过程）
CALC.ASM     计算：days_in_month、first_weekday、is_leap
OUTPUT.ASM   输出：print_calendar、print_year、print_month_name、print_day
```

模块之间通过 `PUBLIC` / `EXTRN` 建立联系：

| 符号 | 定义模块 | 引用模块 |
| --- | --- | --- |
| `read_number` | INPUT | MAIN |
| `print_calendar` | OUTPUT | MAIN |
| `days_in_month`、`first_weekday` | CALC | OUTPUT |
| `year`、`month` | MAIN | OUTPUT |

### 数据段的合并

每个模块都有自己的 `data` 段，但段名、组合类型和类名完全相同：

```asm
data    segment public 'DATA'
```

LINK 会把同名、`PUBLIC` 组合的段拼接成一个物理段，所以 `MAIN` 开头一次 `mov ax, data / mov ds, ax` 之后，所有模块的变量都能用同一个 `DS` 访问。链接后生成的 `MAIN.MAP` 中只有一个 `DATA` 段，可以印证这一点。

非主模块不能写 `assume ss:stack`，因为栈段只定义在 `MAIN.ASM` 中；它们的 `assume` 只写 `cs:code, ds:data`。

## 宏汇编（Macro）

`CAL.INC` 中定义了 4 个宏，各模块用 `include cal.inc` 引入：

```asm
PRINT_STR MACRO text
        mov     ah, 09h
        mov     dx, offset text
        int     21h
ENDM

PRINT_CHR MACRO ch
        mov     ah, 02h
        mov     dl, ch
        int     21h
ENDM

NEWLINE MACRO
        PRINT_CHR 0dh
        PRINT_CHR 0ah
ENDM

PAD_SPACES MACRO count
        LOCAL   pad_loop, pad_done
        push    cx
        mov     cx, count
        jcxz    pad_done
pad_loop:
        PRINT_CHR ' '
        loop    pad_loop
pad_done:
        pop     cx
ENDM
```

几点说明：

- 宏在汇编时展开，不产生 `call`，所以没有调用开销；
- `PAD_SPACES` 用 `LOCAL` 声明标号，避免同一模块多次展开时标号重名；
- `PAD_SPACES` 必须先 `jcxz` 跳过循环，因为 `loop` 在 `CX=0` 时会循环 65536 次（这个坑在本程序中真实出现过：`weekday=0` 时输出了大量空格，加上 `jcxz` 后正常）；
- 宏可以嵌套，`NEWLINE` 展开成两次 `PRINT_CHR`。

`CAL.INC` 里还用条件汇编避免重复声明：

```asm
IFNDEF  HAVE_READ_NUMBER
EXTRN   READ_NUMBER:FAR
ENDIF
```

定义该符号的模块（如 `INPUT.ASM`）先写 `HAVE_READ_NUMBER EQU 1`，再 `include`，这样既不会 `EXTRN` 自己定义的符号，也不需要为每个模块写不同的声明文件。

## 参数传递

| 方式 | 使用位置 | 说明 |
| --- | --- | --- |
| 寄存器 | `first_weekday` | `AX=year`，`BX=month`，返回 `AX=weekday` |
| 数据段 | `print_calendar` | 直接读 `year`、`month`，写 `days`、`weekday` |
| 栈 | `read_number`、`days_in_month` | 调用前 `push`，过程用 `[bp+...]` 取参数 |

栈传参的偏移要注意调用类型：

- `read_number` 是远过程：`[bp+6]=min`，`[bp+8]=max`（返回地址 4 字节 + 旧 BP 2 字节）；
- `days_in_month` 是远过程：`[bp+6]=year`，`[bp+8]=month`。

## call 的机器码比较

三种情况的实际汇编结果（取自 MASM 5.0 的 `.LST` 文件）：

### 1. 同一代码段内（近调用）

`CALLDEMO.ASM` 中 `call near_proc`，两者同在 `code1` 段：

```text
 0000  E8 000D R      call    near_proc
 000D  C3             ret
```

- 机器码 3 字节：`E8` + 2 字节位移；
- 只把返回地址的 **IP** 压栈，CS 不变；
- 返回用 `C3`（`ret`），只弹出 IP。

`OUTPUT.ASM` 中的 `call print_year`、`call print_month_name`、`call print_day`，以及 `CALC.ASM` 中的 `call is_leap` 都属于这一类：

```text
 002E  E8 009E R      call    print_year
 0040  E8 00DF R      call    print_month_name
 0066  E8 00F3 R      call    print_day
 001A  E8 0029 R      call    is_leap
```

### 2. 同一文件、不同代码段（远调用）

`CALLDEMO.ASM` 中 `call far ptr far_proc`，`far_proc` 在 `code2` 段：

```text
 0003  9A 0000 ---- R  call    far ptr far_proc
 0000  CB             ret
```

- 机器码 5 字节：`9A` + 2 字节偏移 + 2 字节段值；
- 把 **CS 和 IP** 都压栈（先 CS 后 IP）；
- 返回用 `CB`（`retf`），弹出 IP 和 CS。

### 3. 不同文件（跨模块远调用）

`MAIN.ASM` 调用 `INPUT.ASM`、`OUTPUT.ASM` 中的过程：

```text
 0013  9A 0000 ---- E  call    far ptr read_number
 0029  9A 0000 ---- E  call    far ptr read_number
 0040  9A 0000 ---- E  call    far ptr print_calendar
```

`OUTPUT.ASM` 调用 `CALC.ASM` 中的过程：

```text
 0011  9A 0000 ---- E  call    far ptr days_in_month
 0023  9A 0000 ---- E  call    far ptr first_weekday
```

- 机器码形式与“同一文件不同段”完全一样，都是 `9A` + 偏移 + 段；
- 区别在汇编阶段：`----` 表示段值还不知道，MASM 生成**外部重定位记录**，由 LINK 在链接时填入对方模块的段地址（列表中的 `E` 表示 EXTRN 重定位）；
- 因为两个模块的代码段在链接后位于不同段，调用时 CS 必须改变，所以只能用远调用 + `retf`。

### 对比总结

| 情况 | 机器码 | 长度 | 压栈内容 | 返回指令 | CS 是否改变 |
| --- | --- | ---: | --- | --- | --- |
| 同一代码段 | `E8` + 位移 | 3 | IP | `C3` ret | 否 |
| 同一文件不同段 | `9A` + 偏移 + 段 | 5 | CS、IP | `CB` retf | 是 |
| 不同文件 | `9A` + 偏移 + 段 | 5 | CS、IP | `CB` retf | 是 |

关键点：**机器码只取决于“是否跨段”，与“是否跨文件”无关**。同一文件里两个代码段之间的调用，和两个文件里两个代码段之间的调用，机器码相同；后者只是多了一条由 LINK 处理的外部重定位。

## DEBUG 单步观察

用 `CALLDEMO.EXE` 观察，程序只有 6 条指令（`u` 反汇编）：

```text
077A:0000 E80A00        CALL    000D
077A:0003 9A00007B07    CALL    077B:0000
077A:0008 B8004C        MOV     AX,4C00
077A:000B CD21          INT     21
077A:000D C3            RET
077B:0000 CB            RETF
```

`E8 0A 00` 里的 `0A` 是**位移**，不是目标地址：位移相对下一条指令（`0003`）计算，`0003 + 000A = 000D`，正好是 `near_proc` 的地址。MASM 的 `.LST` 在操作数列显示的是目标地址 `000D`，DEBUG 的字节列显示的是编码后的位移 `0A`，两者含义不同，不要混淆。

单步记录（`assets/debug.png` 为实际截图）：

| 步骤 | 执行前 | 执行后 CS:IP | 执行后 SP | 栈中新增内容 |
| --- | --- | --- | --- | --- |
| 初始 | — | `077A:0000` | `0100` | — |
| `t` 执行 `CALL 000D` | `077A:0000` | `077A:000D` | `00FE` | 返回 IP `0003`（2 字节） |
| `t` 执行 `RET` | `077A:000D` | `077A:0003` | `0100` | 弹出 IP，SP 复原 |
| `t` 执行 `CALL 077B:0000` | `077A:0003` | `077B:0000` | `00FC` | 返回 CS `077A`、IP `0008`（4 字节） |
| `t` 执行 `RETF` | `077B:0000` | `077A:0008` | `0100` | 弹出 IP、CS，SP 复原 |

![DEBUG 单步观察](assets/debug.png)

从截图可以读到：

- 近调用后 `CS` 仍是 `077A`，`SP` 只减 2；
- 远调用后 `CS` 变成 `077B`，`SP` 减 4；
- 两次返回后 `SP` 都回到 `0100`，说明栈平衡；
- 远调用指令在 DEBUG 中显示为 `9A00007B07`，即 `9A` + 偏移 `0000` + 段 `077B`，与 `.LST` 中的形式一致。

## 运行

```bat
MAIN.EXE
```

输入 `2026`、`11`：

```text
Please input year (1900-2099): 2026
Please input month (1-12): 11

2026  November
Su Mo Tu We Th Fr Sa
 1  2  3  4  5  6  7
 8  9 10 11 12 13 14
15 16 17 18 19 20 21
22 23 24 25 26 27 28
29 30
```

![运行结果](assets/run.png)

`RUN.TXT` 是程序的实际输出（每个日期后面有一个空格，因此行末有不可见空格）。

## 汇编与链接

```bat
BUILD.BAT
```

或手工执行：

```bat
masm MAIN.ASM;
masm INPUT.ASM;
masm CALC.ASM;
masm OUTPUT.ASM;
link MAIN+INPUT+CALC+OUTPUT;

masm CALLDEMO.ASM;
link CALLDEMO.OBJ;
```

四个模块分别汇编成 `.OBJ`，`link` 时用 `+` 把它们连在一起，生成 `MAIN.EXE`。链接顺序决定各段的排列，`MAIN` 必须放在第一个，因为入口 `start` 在它里面（`end start`）。

![汇编与链接](assets/build.png)

## 与作业 6 的比较

| 项目 | 作业 6 | 作业 7 |
| --- | --- | --- |
| 源程序数量 | 1 个 | 4 个 + 1 个 include |
| 代码段 | 2 个（同一文件） | 4 个（分属 4 个文件） |
| 跨段调用 | `call far ptr`，段值在汇编时已知 | `call far ptr`，段值由 LINK 重定位 |
| 公共代码 | 直接写在过程里 | 用宏封装（打印字符串、字符、换行、空格） |
| 数据段 | 1 个 | 4 个同名 `public 'DATA'` 段，由 LINK 合并 |

多模块的好处是每个文件只负责一件事，便于分工和复用；代价是要维护 `PUBLIC`/`EXTRN` 声明、`include` 文件和链接顺序，跨模块调用也只能用远调用，开销比段内近调用大。
