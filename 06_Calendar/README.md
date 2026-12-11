# 第六次作业：输出日历

## 题目

输入年份（1900~2099）和月份（1~12），输出该月的日历。

要求：

1. 从键盘输入年份和月份；
2. 功能尽量封装为过程，过程中使用寄存器；
3. 过程参数尝试用寄存器、数据段、栈等不同方式传递，并比较优缺点；
4. 至少使用两个代码段，处理段间跳转和调用的细节；
5. 注意条件转移指令的跳转范围只有 1 个字节（-128~127）；
6. 体会短跳转、近跳转、远跳转的区别；
7. 用 C 语言实现并查看反汇编、加注释。

## 文件

| 文件 | 说明 |
| --- | --- |
| `CALENDAR.ASM` / `CALENDAR.EXE` | 16 位 DOS 汇编实现，两个代码段 |
| `CALENDAR.C` | C 语言实现 |
| `CALENDAR_C.TXT` | `gcc -m32 -O0` 反汇编后的逐行注释 |
| `RUN.TXT` | 输入 `2026`、`11` 后的实际输出（行末空格省略） |
| `assets/build.png` | MASM 汇编、LINK 链接截图 |
| `assets/run.png` | 输入 2026 年 11 月的运行截图 |

## 环境准备

先按根目录 [README](../README.md) 的“环境准备”把仓库挂载为 C: 盘并设置 `PATH`，然后进入本题目录：

```bat
cd \06_Calendar
```

## 汇编与链接

```bat
masm CALENDAR.ASM;
link CALENDAR.OBJ;
```

MASM 5.0 结果为 `0 Warning Errors`、`0 Severe Errors`，LINK 3.60 生成 `CALENDAR.EXE`。

![汇编和链接 CALENDAR.ASM](assets/build.png)

## 运行

```bat
CALENDAR.EXE
```

输入 `2026` 和 `11`：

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

![2026 年 11 月的日历](assets/run.png)

表头 `Su Mo Tu We Th Fr Sa` 每列宽 3 个字符，日期用 `"%2d "` 输出。由于每天后面有一个空格，行末可能残留一个不可见空格；`RUN.TXT` 中省略了行末空格。

## 实现说明

### 1. 两个代码段

程序分为：

- `code1`：主过程 `start`，负责初始化数据段、读入年份和月份、调用日历过程；
- `code2`：`read_number`、`print_calendar` 等过程，负责输入解析和日历输出。

两个代码段各自使用自己的 `assume cs:...`：

```asm
code1   segment
        assume  cs:code1, ds:data, ss:stack
...
code1   ends

code2   segment
        assume  cs:code2, ds:data, ss:stack
...
code2   ends
```

`read_number` 和 `print_calendar` 定义为 `proc far`，主过程用：

```asm
call    far ptr read_number
...
call    far ptr print_calendar
```

进行段间调用。远过程末尾使用 `retf`，它从栈上弹出返回的 IP 和 CS，回到 `code1`。`code2` 内部的过程使用普通 `call`，只改变 IP，不改变 CS。

### 2. 参数传递方式

程序有意使用了三种方式：

| 方式 | 使用位置 | 做法 | 优点 | 缺点 |
| --- | --- | --- | --- | --- |
| 寄存器 | `calc_weekday` | `AX=year`，`BX=month`，返回 `AX=weekday` | 最快，代码短 | 寄存器数量有限，递归或嵌套调用时要保存 |
| 数据段 | `print_calendar` | 直接读 `year`、`month`，结果写 `days`、`weekday` | 简单，适合全局状态 | 过程之间耦合数据段变量，不便于复用 |
| 栈 | `read_number`、`days_in_month` | 调用前 `push`，过程用 `[bp+...]` 取参数 | 参数个数不受寄存器限制，适合远过程和递归 | 要维护 BP，返回后要 `add sp,n` 清栈 |

`read_number` 是远过程，参数在栈上的位置是：

```text
[bp+6] = min
[bp+8] = max
```

因为远调用先压入返回地址（IP、CS），`push bp`、`mov bp,sp` 后，参数从 `[bp+6]` 开始。`days_in_month` 是近过程：

```text
[bp+4] = month
[bp+6] = year
```

### 3. 日期算法

#### 闰年

```text
能被 4 整除，且不能被 100 整除；或者能被 400 整除
```

`is_leap` 依次用 `div` 求 `year%4`、`year%100`、`year%400`，返回 `AX=0/1`。

#### 每月天数

`month_days` 表中保存 12 个月的天数，二月先按 28 天查表；如果是闰年，`days_in_month` 再给二月加 1。

#### 每月 1 日是星期几

`calc_weekday` 使用 Zeller 同余式。设：

```text
year，month 为输入值
month < 3 时：month += 12，year -= 1
K = year % 100
J = year / 100
h = (1 + 13*(month+1)/5 + K + K/4 + J/4 + 5*J) % 7
```

Zeller 的 `h` 中 `0=Saturday, 1=Sunday, ..., 6=Friday`，所以最后再计算：

```text
weekday = (h + 6) % 7
```

得到 `0=Sunday, 1=Monday, ..., 6=Saturday`。例如 2026 年 11 月 1 日算出的 `weekday=0`，所以日历从星期日开始。

### 4. 跳转范围

8086 的条件转移指令（`jz`、`jnz`、`jb`、`ja` 等）编码是 2 字节，位移只有 8 位，范围是 `-128~127`。条件转移目标太远时，MASM 会报 `jump out of range`。

处理办法：

1. 把循环体安排紧凑，使条件转移只跳到附近；
2. 远距离跳转改用近 `jmp`（3 字节），或把条件取反：

```asm
; 原意：条件成立时跳到很远的 far_label
jcc     near_skip
jmp     far_label
near_skip:
```

本程序的循环条件都在附近；`jmp read_again`、`jmp number_ok` 等较长距离的无条件转移使用近 `jmp`。

### 5. 短跳转、近跳转和远跳转

| 类型 | 本程序中的例子 | 机器码长度 | 作用范围 |
| --- | --- | ---: | --- |
| 短条件跳转 | `jcxz`、`jb`、`ja`、`jbe` | 2 字节 | 当前 IP 的 -128~127 |
| 近跳转 | `jmp number_ok`、`jmp read_again` | 3 字节 | 同一代码段 |
| 近调用 | `call days_in_month`、`call print_year` | 3 字节 | 同一代码段 |
| 远调用 | `call far ptr read_number`、`call far ptr print_calendar` | 5 字节 | 跨代码段，压入 IP 和 CS |
| 远返回 | `retf` | 1 字节 | 弹出 IP 和 CS |

远调用的机器码形式是 `9A offset segment`，而远返回 `CB`。近调用只把返回 IP 压栈，远调用还要压入 CS，所以段间调用必须用 `far` 过程并用 `retf` 返回。

### 6. 栈

程序没有递归，栈的主要用途是：

- 远调用的返回地址（IP、CS）；
- `push` 传入的参数；
- 各过程保存的 `BP` 和寄存器。

栈段分配 4096 字节，嵌套调用的层数很少，足够使用。

## C 语言实现

`CALENDAR.C` 使用同样的算法：

- `is_leap(year)`：闰年判断；
- `days_in_month(year, month)`：查表并处理二月；
- `first_weekday(year, month)`：Zeller 同余式；
- `main`：输入、校验、输出。

编译、反汇编：

```bat
gcc -m32 -O0 -c CALENDAR.C -o CALENDAR.O
objdump -dr -Mintel --insn-width=16 CALENDAR.O
```

`-O0` 保留函数调用和循环结构。GCC 仍会把除以 100、400、7 等常数优化成“乘法 + 移位 + 修正”，`CALENDAR_C.TXT` 中对这些块做了说明。

C 版输出同样是：

```text
2026  November
Su Mo Tu We Th Fr Sa
 1  2  3  4  5  6  7
...
```

如果只需要运行 C 版：

```bat
gcc -O0 CALENDAR.C -o CALENDAR_C.EXE
CALENDAR_C.EXE
```

`CALENDAR_C.TXT` 中可以看到：

- `is_leap` 的 `year & 3`、`year % 100`、`year % 400` 检查；
- `days_in_month` 的 `month_days[month-1]` 查表；
- `first_weekday` 的 Zeller 计算和最后的 `%7`；
- `main` 中 `scanf`、`printf("%2d ", day)` 的参数和栈帧布局。

## 验证

- MASM 5.0：`0 Warning Errors`、`0 Severe Errors`
- LINK 3.60 成功生成 `CALENDAR.EXE`
- 输入 `2026`、`11`，输出与题目样例一致
- `2026-11-01` 是星期日，日历从 `Su` 列开始，最后一行是 `29 30`
- C 版本用 `gcc -O0` 运行，结果与汇编版一致
- `CALENDAR_C.TXT` 中的 270 条指令已与实际 `objdump` 输出核对

> 说明：汇编版在输入不合法时会提示 `Invalid input, try again.` 并重新输入；C 版对非法输入直接输出 `Invalid year.` 或 `Invalid month.` 后退出。
