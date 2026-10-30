# 第四次作业：乘法指令和过程调用

## 题目

输出九九乘法表：

1. 用 `call` 和 `ret` 实现过程调用，过程中使用主过程的寄存器资源，并掌握调用前后的寄存器保存和恢复；
2. 复习双重循环；
3. 用 C 语言实现，查看反汇编代码并加注释。

## 文件

| 文件 | 说明 |
| --- | --- |
| `MUL9.ASM` / `MUL9.EXE` | 汇编实现，`print_row` 输出一行，`print_dec` 输出十进制乘积 |
| `MUL9.C` | C 语言实现 |
| `MUL9_C.TXT` | `gcc -m32 -O0` 反汇编后的逐行注释 |
| `RUN.TXT` | DOSBox 中 `MUL9.EXE` 的实际输出文本，便于核对 |
| `assets/build.png` | DOSBox 中汇编、链接 `MUL9.ASM` 的截图 |
| `assets/run.png` | DOSBox 中运行 `MUL9.EXE` 的截图 |

## 环境准备

先按根目录 [README](../README.md) 的“环境准备”把仓库挂载为 C: 盘并设置 `PATH`，然后进入本题目录：

```bat
cd \04_Mul
```

## 汇编与链接

```bat
masm MUL9.ASM;
link MUL9.OBJ;
```

`masm` 末尾的分号表示对象文件等提示项取默认值。汇编成功时显示 `0 Warning Errors`、`0 Severe Errors`，`link` 生成 `MUL9.EXE`。

![汇编和链接 MUL9.ASM](assets/build.png)

## 运行

```bat
MUL9.EXE
```

输出：

```text
The 9mul9 table:
9*1=9   9*2=18  9*3=27  9*4=36  9*5=45  9*6=54  9*7=63  9*8=72  9*9=81
8*1=8   8*2=16  8*3=24  8*4=32  8*5=40  8*6=48  8*7=56  8*8=64
7*1=7   7*2=14  7*3=21  7*4=28  7*5=35  7*6=42  7*7=49
6*1=6   6*2=12  6*3=18  6*4=24  6*5=30  6*6=36
5*1=5   5*2=10  5*3=15  5*4=20  5*5=25
4*1=4   4*2=8   4*3=12  4*4=16
3*1=3   3*2=6   3*3=9
2*1=2   2*2=4
1*1=1
```

表头按题目样例写成 `The 9mul9 table:`。每一项固定占 8 列：乘积为一位数时补 3 个空格，为两位数时补 2 个空格，因此各列能够对齐；每行最后一列后面不再补空格。

![DOSBox 中运行 MUL9.EXE](assets/run.png)

## 汇编实现说明

### 1. 主过程与双重循环

外循环在主过程中，`BX` 保存当前行号，从 9 递减到 1。每一行开始前把列数送入 `CX`，然后调用 `print_row`：

```asm
        mov     bx, 9
row_loop:
        mov     cx, bx                  ; 本行有 BX 列
        call    print_row
        dec     bx
        jnz     row_loop
```

内循环在 `print_row` 中，用 `loop column_loop` 控制；`BH` 是列号，从 1 递增到 `BL`（行号），`CX` 是主过程送来的本行列数，每次 `loop` 自动减 1。外层行号放在 `BL` 中，内层循环计数放在 `CX` 中，两者互不干扰。

### 2. 乘法指令

`print_row` 中计算当前项：

```asm
        mov     al, bl                  ; AL = 行号
        mul     bh                      ; AX = AL * BH
```

`mul bh` 是 8 位无符号乘法，隐含使用 `AL`，乘积放在 `AX` 中。本题最大乘积是 `9*9=81`，不会超出 `AX` 的范围。

### 3. 过程调用和寄存器保护

`print_row` 使用了主过程设置的 `BX`（行号）和 `CX`（列数）。为了不破坏主过程的状态，它在入口先把用到的寄存器压栈，在出口按相反顺序弹出：

```asm
print_row proc near
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        ...
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
print_row endp
```

`call print_row` 会把返回地址压入栈，过程末尾的 `ret` 弹出返回地址并返回到 `call` 的下一条指令。由于 `print_row` 恢复了自己用到的寄存器，主过程在调用前后 `BX`、`CX` 的值保持不变。

`print_row` 内部又用 `call print_dec` 输出乘积，形成过程嵌套。`print_dec` 同样在入口保存 `AX`、`BX`、`CX`、`DX`，出口恢复，所以调用者不需要关心它内部使用的寄存器。

### 4. 十进制输出

`print_dec` 用 `div bx`（`BX=10`）反复除以 10：

- 每次除法得到一位余数，压入栈；
- 商为 0 时停止；
- 再依次弹出余数，加 `'0'` 转成 ASCII 字符输出。

余数先得到的是个位，压栈后再弹出，顺序正好反过来，因此屏幕上是从高位到低位。

## C 语言实现

`MUL9.C` 用两层 `for` 循环实现同样的表，每项用 `printf("%d*%d=%-2d  ", ...)` 输出，`%-2d` 使一位数乘积后也补一个空格，再加 2 个空格，正好是 8 列。

在 Windows 命令行中生成 32 位目标文件并反汇编：

```bat
gcc -m32 -O0 -c MUL9.C -o MUL9.O
objdump -dr -Mintel --insn-width=16 MUL9.O
```

`-O0` 不做优化，保留源码中的两层循环，方便和汇编对照。反汇编结果已经逐行加注释，保存在 `MUL9_C.TXT` 中。不同 GCC 版本的栈布局和指令可能略有差异，注释按本机 GCC 8.1.0 的实际结果给出。

反汇编中值得对照的几点：

- `_main` 开头 `push ebp` / `mov ebp,esp` / `sub esp,0x20` 建立栈帧；
- `row` 位于 `[esp+0x1c]`，`col` 位于 `[esp+0x18]`；
- `imul eax,DWORD PTR [esp+0x18]` 完成 `row * col`；C 的 `int` 是有符号数，所以用 `imul`，本题结果为正，与汇编的 `mul` 等价；
- `printf` 的第 2、3、4 个参数分别是 `row`、`col`、乘积，放在 `[esp+0x4]`、`[esp+0x8]`、`[esp+0xc]`；
- 内层循环结束后用 `putchar('\n')` 换行，然后 `row--` 回到外层条件。

如果本机只有 64 位 MinGW，`gcc -m32 -c` 可以生成 32 位目标文件，但链接时可能缺少 32 位运行库（会出现 `cannot find -lmingw32` 等错误）。这不影响反汇编作业；只想运行 C 版时，可以直接用 64 位 GCC：

```bat
gcc -O0 MUL9.C -o MUL9_C.EXE
MUL9_C.EXE
```

C 版每行末尾会保留 2 个空格（最后一项也按固定宽度输出），汇编版最后一项不补空格；两者在屏幕上的可见结果相同。
