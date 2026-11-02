# 第四次作业：乘法指令和过程调用

本目录包含第四次作业的两个部分：

- 第一部分：输出九九乘法表；
- 第二部分：九九乘法表纠错。

## 第一部分：输出九九乘法表

输出九九乘法表：

1. 用 `call` 和 `ret` 实现过程调用，过程中使用主过程的寄存器资源，并掌握调用前后的寄存器保存和恢复；
2. 复习双重循环；
3. 用 C 语言实现，查看反汇编代码并加注释。

## 文件

### 第一部分

| 文件 | 说明 |
| --- | --- |
| `MUL9.ASM` / `MUL9.EXE` | 汇编实现，`print_row` 输出一行，`print_dec` 输出十进制乘积 |
| `MUL9.C` | C 语言实现 |
| `MUL9_C.TXT` | `gcc -m32 -O0` 反汇编后的逐行注释 |
| `RUN.TXT` | DOSBox 中 `MUL9.EXE` 的实际输出文本，便于核对 |
| `assets/build.png` | DOSBox 中汇编、链接 `MUL9.ASM` 的截图 |
| `assets/run.png` | DOSBox 中运行 `MUL9.EXE` 的截图 |

### 第二部分

| 文件 | 说明 |
| --- | --- |
| `MUL9CHK.ASM` / `MUL9CHK.EXE` | 汇编实现，检查 9×9 表并输出错误位置 |
| `MUL9CHK_GLOBAL.C` | C 实现，乘法表定义为全局数组 |
| `MUL9CHK_LOCAL.C` | C 实现，乘法表定义为 `main` 的局部数组 |
| `MUL9CHK_GLOBAL_C.TXT` | 全局数组版本的反汇编逐行注释 |
| `MUL9CHK_LOCAL_C.TXT` | 局部数组版本的反汇编逐行注释 |
| `RUN_CHK.TXT` | DOSBox 中 `MUL9CHK.EXE` 的实际输出文本 |
| `assets/build_chk.png` | DOSBox 中汇编、链接 `MUL9CHK.ASM` 的截图 |
| `assets/run_chk.png` | DOSBox 中运行 `MUL9CHK.EXE` 的截图 |

## 环境准备

先按根目录 [README](../README.md) 的“环境准备”把仓库挂载为 C: 盘并设置 `PATH`，然后进入本题目录：

```bat
cd \04_Mul
```

## 第一部分：汇编与链接

```bat
masm MUL9.ASM;
link MUL9.OBJ;
```

`masm` 末尾的分号表示对象文件等提示项取默认值。汇编成功时显示 `0 Warning Errors`、`0 Severe Errors`，`link` 生成 `MUL9.EXE`。

![汇编和链接 MUL9.ASM](assets/build.png)

## 第一部分：运行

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

## 第一部分：汇编实现说明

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

## 第一部分：C 语言实现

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

## 第二部分：九九乘法表纠错

### 题目

给定一个按行优先存放的 9×9 乘法表 `table`，检查每个元素是否等于“行号 × 列号”。发现错误时输出该位置：

```text
行 列    error
```

全部检查完后输出 `accomplish!`。

题目给出的数据中，错误位置是：

| 行 | 列 | 表中的值 | 正确值 |
| --- | --- | --- | --- |
| 1 | 1 | 7 | 1 |
| 2 | 3 | 7 | 6 |
| 4 | 5 | 7 | 20 |
| 6 | 6 | 7 | 36 |
| 8 | 8 | 7 | 64 |

### 汇编程序

#### 汇编与链接

```bat
masm MUL9CHK.ASM;
link MUL9CHK.OBJ;
```

![汇编和链接 MUL9CHK.ASM](assets/build_chk.png)

#### 运行

```bat
MUL9CHK.EXE
```

输出：

```text
x y
1 1    error
2 3    error
4 5    error
6 6    error
8 8    error
accomplish!
```

![第二部分运行结果](assets/run_chk.png)

#### 实现说明

表在数据段中按行优先连续存放，`table[0]` 是第 1 行第 1 列，`table[8]` 是第 1 行第 9 列，依此类推。第 `row` 行第 `col` 列的下标是：

```text
(row - 1) * 9 + (col - 1)
```

主过程用 `BX` 保存行号，从 1 到 9 逐行调用 `check_row`：

```asm
        mov     bx, 1
row_loop:
        call    check_row
        inc     bx
        cmp     bx, 9
        jbe     row_loop
```

`check_row` 的入口参数是 `BX=行号`。它先把 `(BX-1)*9` 算到 `DI`：

```asm
        mov     al, bl
        dec     al
        mov     ah, 9
        mul     ah                  ; AX = (行号 - 1) * 9
        mov     di, ax
```

之后 `DI` 就是本行首项在 `table` 中的下标。这里 `mul ah` 把 `AL`（行号减 1）与 `AH=9` 相乘，最大是 `8*9=72`，结果放在 `AX` 中，同时 `AH` 变为 0。每行都检查 9 列，因此总共检查 81 个元素。

内层用 `CL` 保存列号，从 1 到 9：

```asm
        mov     al, bl
        mul     cl                  ; AX = 行号 * 列号
        cmp     al, table[di]       ; 和数据段中的表项比较
        je      next_column
        call    print_error         ; 位置错误，输出行号和列号
```

这里 `table[di]` 是数据段相对寻址：`DS` 在程序开始时初始化为 `data` 段，`DI` 提供表内下标。`check_row` 和 `print_error` 都在入口保存自己用到的寄存器，在出口恢复，因此主过程使用的 `BX` 不会被破坏；`print_error` 使用 `BL`、`CL` 输出位置，也保证返回后 `check_row` 的内层循环仍能继续。

### C 语言实现：全局数组和局部数组

为了观察数据定义位置对反汇编的影响，分别写了两个 C 程序，逻辑完全相同，只是 `table` 的定义位置不同：

- `MUL9CHK_GLOBAL.C`：`table` 定义在 `main` 外面，是全局数组；
- `MUL9CHK_LOCAL.C`：`table` 定义在 `main` 内部，是局部数组。

两者都用 `unsigned char` 保存 9×9 表，和汇编里的 `db` 对应。编译、反汇编命令：

```bat
gcc -m32 -O0 -c MUL9CHK_GLOBAL.C -o MUL9CHK_GLOBAL.O
gcc -m32 -O0 -c MUL9CHK_LOCAL.C -o MUL9CHK_LOCAL.O
objdump -dr -Mintel --insn-width=16 MUL9CHK_GLOBAL.O
objdump -dr -Mintel --insn-width=16 MUL9CHK_LOCAL.O
```

逐行注释分别保存在 `MUL9CHK_GLOBAL_C.TXT` 和 `MUL9CHK_LOCAL_C.TXT` 中。

如果只需要运行 C 版，可以直接用 64 位 GCC：

```bat
gcc -O0 MUL9CHK_GLOBAL.C -o MUL9CHK_GLOBAL.EXE
gcc -O0 MUL9CHK_LOCAL.C -o MUL9CHK_LOCAL.EXE
MUL9CHK_GLOBAL.EXE
MUL9CHK_LOCAL.EXE
```

两个程序的输出都与汇编版相同。

#### 全局数组版本

全局 `table` 链接后位于 `.data` 段，程序直接使用它的固定地址。关键指令是：

```asm
  49:  05 00 00 00 00        add    eax,0x0        ; 加上 table 的基地址（.data 重定位）
  4e:  0f b6 00              movzx  eax,BYTE PTR [eax]
```

`eax` 先算出 `row*9+col`，再加上 `table` 的地址，最后读出字节。全局表在 `.data` 中只保存一份，程序运行时不需要把整张表复制到栈上，因此全局版本没有 `rep movs` 初始化数组的指令。

#### 局部数组版本

局部 `table` 位于 `main` 的栈帧中。`main` 先分配 0x70 字节栈空间，局部数组占 `[esp+0x17]` 到 `[esp+0x67]`，共 81 字节；`col` 位于 `[esp+0x68]`，`row` 位于 `[esp+0x6c]`。

局部数组的初值先由编译器放在 `.data` 的常量模板中；程序运行时再把模板复制到栈上：

```asm
  10:  8d 44 24 17           lea    eax,[esp+0x17]
  14:  ba 00 00 00 00        mov    edx,0x0           ; .data 中的初始化模板
  19:  b9 14 00 00 00        mov    ecx,0x14          ; 20 个双字 = 80 字节
  22:  f3 a5                 rep movs DWORD PTR es:[edi],DWORD PTR ds:[esi]
  28:  0f b6 0a              movzx  ecx,BYTE PTR [edx] ; 再复制最后 1 个字节
  2b:  88 08                 mov    BYTE PTR [eax],cl
```

访问元素时也要用 `esp` 相对地址：

```asm
  68:  8d 74 24 70           lea    esi,[esp+0x70]
  6c:  8d 14 06              lea    edx,[esi+eax*1]
  73:  01 d0                 add    eax,edx
  75:  83 e8 59              sub    eax,0x59          ; esp+0x70-0x59 = esp+0x17
  78:  0f b6 00              movzx  eax,BYTE PTR [eax]
```

因此局部版本比全局版本多了数组复制、`push edi`/`push esi`、`sub esp,0x70` 等指令；函数返回前还要恢复 `EDI`、`ESI`。

#### 两种定义的对比

| 项目 | 全局数组 | 局部数组 |
| --- | --- | --- |
| 存储位置 | `.data` 段 | `main` 的栈帧 |
| 初始化 | 静态初始化，运行时不需要复制 | 运行时从 `.data` 模板复制 81 字节到栈 |
| 元素寻址 | `table` 固定地址 + 下标 | `esp` 相对地址 |
| 额外开销 | 无数组复制 | `rep movs`、保存 `EDI`/`ESI`、分配栈空间 |
| 生命周期 | 整个程序 | `main` 执行期间 |

两种写法输出的错误位置完全一致，说明数据放在全局区还是局部栈上只影响存储位置和寻址方式，不改变检查逻辑。
