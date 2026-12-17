# 汇编语言课程作业

本仓库整理汇编语言课程作业和课程项目。ScanLite 面向 Apple Silicon Mac（macOS 14 及以上）。其余作业中的汇编程序为 16 位 DOS 实模式程序，在 DOSBox + MASM 5.0 下汇编、链接和运行；C 程序用于观察编译器生成的反汇编，在 Windows 下用 `gcc -m32` 编译。

## 目录

| 目录                     | 题目             | 主要内容                                               |
| ------------------------ | ---------------- | ------------------------------------------------------ |
| [`01_Hello/`](01_Hello/) | Hello, World!    | 传统 EXE 方式、DEBUG 写内存方式、直接写显存            |
| [`02_ASCII/`](02_ASCII/) | 打印 ASCII 表    | LOOP、条件转移、C 语言及反汇编注释                     |
| [`03_Sum/`](03_Sum/)     | 求和             | 结果放在寄存器/数据段/栈、输入求和、C 语言及反汇编注释 |
| [`04_Mul/`](04_Mul/)     | 九九乘法表与纠错 | 乘法指令、双重循环、CALL/RET、C 全局/局部数组对比      |
| [`05_Fib/`](05_Fib/)     | 递归求斐波那契   | 递归、记忆化、96 位整数、栈空间与 C 反汇编             |
| [`06_Calendar/`](06_Calendar/) | 输出日历   | 多代码段、远调用、参数传递方式、Zeller 公式与 C 反汇编 |
| [`07_CalendarMulti/`](07_CalendarMulti/) | 多模块日历 | 4 个源文件、PUBLIC/EXTRN、宏汇编、call 机器码对比 |
| [`08_Salary/`](08_Salary/) | 工资计算     | data/table 双段、32 位除法防溢出、多模块声明与右对齐输出 |
| [`09_BiosInt/`](09_BiosInt/) | 课堂作业：BIOS 中断 | INT 16h 读键、INT 10h 显示、Shift 退出、不用 INT 21h |
| [`09_Overflow/`](09_Overflow/) | 重写溢出中断服务程序 | 标志寄存器、中断向量、重写 INT 4、C 内联汇编检测 OF |
| [`2453198-黄茁宇-汇编课程项目/`](2453198-黄茁宇-汇编课程项目/) | ScanLite 文档扫描与图像增强 | [开发文档](2453198-黄茁宇-汇编课程项目/01-项目开发文档/ScanLite-项目开发文档.pdf) · [源程序](2453198-黄茁宇-汇编课程项目/02-源程序/) · [可执行文件](2453198-黄茁宇-汇编课程项目/03-可执行文件/) · [相关资料](2453198-黄茁宇-汇编课程项目/04-相关资料/) |
| [`Exercise/`](Exercise/) | 小练习：进制转换 | 十六进制转十进制、十进制转十六进制                     |
| [`tools/`](tools/)       | 工具             | MASM 5.0、LINK 3.60、DEBUG                             |

## 运行环境

- DOSBox 0.74
- MASM 5.0
- LINK 3.60
- DEBUG（第一次作业查看机器码用）

## 环境准备

1. 安装 DOSBox 0.74。
2. 把仓库放到一个不含中文的路径，例如 `C:\ASM`。路径含空格时，`mount` 后面的路径要用双引号括起来。
3. 启动 DOSBox，挂载仓库并设置工具路径：

```bat
mount c C:\ASM
c:
set PATH=C:\tools;%PATH%
```

`C:\ASM` 只是示例，换成你实际存放仓库的目录。`C:\tools` 是挂载后的仓库内 `tools` 目录，不需要改成 Windows 路径。

4. 进入要运行的题目目录，例如：

```bat
cd \01_Hello
```

也可以把挂载命令写进 DOSBox 配置文件的 `[autoexec]` 段，这样每次启动 DOSBox 都会自动执行：

```ini
[autoexec]
@echo off
mount c C:\ASM
c:00
set PATH=C:\tools;%PATH%
```

## 汇编与链接

把 `tools` 加入 DOS 的 `PATH`，或把 `MASM.EXE`、`LINK.EXE`、`DEBUG.EXE` 复制到源文件所在目录：

```bat
masm HELLO.ASM;
link HELLO.OBJ;
HELLO.EXE
```
