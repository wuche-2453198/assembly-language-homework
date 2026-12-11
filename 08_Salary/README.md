# 第八次作业：工资计算

## 题目

某公司 1975~1995 年共 21 年的总收入（千美元）和雇员人数如下，要求计算每年的**人均收入**（取整），并把年份、收入、雇员数、人均收入写入 `table` 段，最后按行输出。

数据已定义在 `data` 段：

- 21 个年份字符串，每个 4 字节；
- 21 个总收入，`dd`（dword，32 位）；
- 21 个雇员人数，`dw`（word，16 位）。

`table` 段每条记录 16 字节：

| 偏移 | 内容 | 长度 |
| ---: | --- | ---: |
| 0 | 年份字符串 | 4 |
| 4 | 空格 | 1 |
| 5 | 总收入 | 4（dword） |
| 9 | 空格 | 1 |
| 10 | 雇员数 | 2（word） |
| 12 | 空格 | 1 |
| 13 | 人均收入 | 2（word） |
| 15 | 空格 | 1 |

要求用多个源程序实现，注意各模块之间相互引用的声明问题，以及数据类型和除法溢出问题。

## 文件

| 文件 | 说明 |
| --- | --- |
| `S8.INC` | 公共包含文件：宏 + 外部符号声明 |
| `DATA.ASM` | 数据模块：`data` 段（年份、收入、雇员）和 `table` 段 |
| `FILL.ASM` | 计算模块：`fill_table` 把数据写入 `table` 并计算人均收入 |
| `SHOW.ASM` | 输出模块：`print_table` 按行输出 |
| `MAIN.ASM` | 主模块：栈段、初始化 DS/ES、调用两个远过程 |
| `BUILD.BAT` | 汇编、链接脚本 |
| `MAIN.EXE` | 由 4 个模块链接生成 |
| `RUN.TXT` | 实际输出 |
| `assets/build.png` | 汇编、链接截图 |
| `assets/run.png` | 运行结果截图 |

## 环境准备

先按根目录 [README](../README.md) 的“环境准备”把仓库挂载为 C: 盘，然后进入本题目录：

```bat
cd \08_Salary
```

## 运行

```bat
MAIN.EXE
```

输出：

```text
1975          16           3           5
1976          22           7           3
1977         382           9          42
1978        1356          13         104
1979        2390          28          85
1980        8000          38         210
1981       16000         130         123
1982       24486         220         111
1983       50065         476         105
1984       97479         778         125
1985      140417        1001         140
1986      197514        1442         136
1987      345980        2258         153
1988      590827        2793         211
1989      803530        4037         199
1990     1183000        5635         209
1991     1843000        8226         224
1992     2759000       11542         239
1993     3753000       14430         260
1994     4649000       15257         304
1995     5937000       17800         333
```

![运行结果](assets/run.png)

每行格式为：年份 4 列，收入、雇员、人均各右对齐 12 列。

## 模块划分

```text
DATA.ASM   data 段 + table 段（原始数据、空表）
FILL.ASM   fill_table：写表 + 算人均
SHOW.ASM   print_table：输出表格
MAIN.ASM   栈段、初始化、调用
```

`MAIN` 只负责准备环境并调用两个远过程，具体工作都在各自模块中。

## 模块间的声明

### 1. 过程和变量用 PUBLIC / EXTRN

定义方：

```asm
        public  years, revenues, employees
years     db  '1975','1976',...
revenues  dd  16,22,...
employees dw  3,7,...
```

```asm
        public  fill_table
fill_table proc far
```

引用方通过 `S8.INC` 统一声明：

```asm
EXTRN   FILL_TABLE:FAR
EXTRN   PRINT_TABLE:FAR
EXTRN   TABLE_DATA:BYTE
EXTRN   YEARS:BYTE
EXTRN   REVENUES:DWORD
EXTRN   EMPLOYEES:WORD
```

`EXTRN` 的类型必须和定义一致：`revenues` 是 `DWORD`，`employees` 是 `WORD`，写错类型会让 `[bx+revenues+2]` 之类的地址计算出错。

### 2. 段名也要声明

`table` 段定义在 `DATA.ASM`，其他模块要访问它，必须先声明同名段：

```asm
table   segment public 'TABLE'
table   ends
```

这是一个**空段声明**，只告诉汇编器“有这个段”，不产生任何字节；LINK 会把它和 `DATA.ASM` 中的 `table` 段合并。配合：

```asm
        assume  cs:code, ds:data, es:table
```

才能写 `offset table_data` 和 `es:[di]`。

主模块用 `seg` 取段地址：

```asm
        mov     ax, seg table_data
        mov     es, ax
```

这样 `ES` 指向 `table` 段，后续模块不用重复设置。

### 3. 条件汇编避免重复声明

`S8.INC` 中的 `EXTRN` 都包在 `IFNDEF` 里，定义该符号的模块先写 `HAVE_xxx EQU 1` 再 `include`：

```asm
IFNDEF  HAVE_FILL_TABLE
EXTRN   FILL_TABLE:FAR
ENDIF
```

否则 `FILL.ASM` 会同时“定义并 `EXTRN`”自己，MASM 报符号重定义。

### 4. 数据段和表段分开

`data` 段和 `table` 段是两个不同的段，访问时分别用 `DS` 和 `ES`：

- `years`、`revenues`、`employees` 在 `data` 段，用 `DS:[bx+...]`；
- 表格在 `table` 段，用 `ES:[di+...]`。

## 数据类型问题

- 收入是 32 位 `dd`，要用 `DX:AX` 保存，复制到 `table` 时写 4 个字节（两个 `mov` 字）；
- 雇员和人均是 16 位 `dw`，写 2 个字节；
- 打印雇员、人均时，要把 16 位值零扩展成 32 位（`xor dx, dx`）再送 `print_num`，否则高 16 位是垃圾数据，会打印出错误的巨大数字；
- 年份是 4 个 ASCII 字符，不是数字，直接按字节复制、按字符输出。

## 除法溢出问题

计算人均收入是“32 位被除数 ÷ 16 位除数”。如果直接写：

```asm
mov ax, word ptr [收入]
mov dx, word ptr [收入+2]
div word ptr [雇员]        ; DX:AX / 除数
```

当商大于 `0xFFFF` 时，`div` 会触发**除法溢出**（INT 0 或结果截断）。本题中：

```text
5937000 / 17800 = 333      ; 商很小
```

但 1975 年收入 16、雇员 3，商 5；而如果某年收入很大、雇员很少（例如 5937000 / 3 = 1979000），商就超过 16 位，直接 `div` 会出错。

正确做法是**分两步除**，把 32 位商拆成高、低两个 16 位部分：

```asm
        ; DX:AX = 收入，CX = 雇员数
        mov     bx, ax          ; 保存低字
        mov     ax, dx          ; AX = 高字
        xor     dx, dx
        div     cx              ; AX = 高字/除数，DX = 余数
        mov     ax, bx          ; AX = 低字
        div     cx              ; DX:AX / 除数，AX = 商的低 16 位
```

第一次除法处理高 16 位，第二次用“余数:低字”继续除，商不会溢出。本题的商都小于 65536，所以只取 `AX` 存入 `table`；如果商确实超过 16 位，还要保存第一次得到的商的高位。

`print_num` 里把 32 位数转十进制时，除以 10 也用了同样的两步除法：

```asm
        push    ax
        mov     ax, dx
        xor     dx, dx
        div     bx              ; 高字 / 10
        mov     cx, ax
        pop     ax
        div     bx              ; 余数:低字 / 10，DX = 当前最低位
```

这样即使收入是 7 位数（如 `5937000`）也不会溢出。

## 输出格式

`print_num` 的入口是 `DX:AX = 数值`、`CX = 宽度`：

1. 反复除以 10，把余数从缓冲区末尾向前存，得到倒序的数字；
2. 用 `宽度 - 位数` 计算需要补的空格数，先输出空格；
3. 再从缓冲区头到尾输出数字。

所以每个数字都右对齐到 12 列，表格看起来整齐。

## 汇编与链接

```bat
BUILD.BAT
```

或手工执行：

```bat
masm DATA.ASM;
masm FILL.ASM;
masm SHOW.ASM;
masm MAIN.ASM;
link MAIN+DATA+FILL+SHOW;
```

`MAIN` 必须放在链接命令的第一个，因为入口 `start` 在 `MAIN.ASM` 中（`end start`）。

![汇编与链接](assets/build.png)

## 结果核对

前几年可以手算验证：

| 年份 | 收入 | 雇员 | 收入/雇员 | 输出 |
| --- | ---: | ---: | ---: | ---: |
| 1975 | 16 | 3 | 5.33 | 5 |
| 1976 | 22 | 7 | 3.14 | 3 |
| 1977 | 382 | 9 | 42.4 | 42 |
| 1978 | 1356 | 13 | 104.3 | 104 |
| 1984 | 97479 | 778 | 125.3 | 125 |
| 1995 | 5937000 | 17800 | 333.5 | 333 |

全部 21 行都与题目给出的样例一致。
