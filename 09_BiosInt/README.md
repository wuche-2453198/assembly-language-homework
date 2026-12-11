# 课堂作业：BIOS 中断调用

## 题目

1. 调用 BIOS 的键盘中断 `INT 16h` 和显示中断 `INT 10h`，获取按键信息并显示对应字符，直到用户按下 Shift 键（左右任意一个）后结束程序；
2. 了解 `INT 21h` 和 BIOS 中断的关系，**本作业不允许使用 21h 中断**。

## 文件

| 文件 | 说明 |
| --- | --- |
| `BIOSKEY.ASM` / `BIOSKEY.EXE` | 主程序：`INT 16h` 读键、`INT 10h` 显示 |
| `STUFF.ASM` / `STUFF.EXE` | 演示辅助：向 BIOS 键盘缓冲区预填按键（见文末说明） |
| `BUILD.BAT` | 汇编、链接 |
| `DEMO.BAT` | 先运行 `STUFF`，再运行 `BIOSKEY` |
| `assets/build.png` | 汇编、链接截图 |
| `assets/run.png` | 运行截图（输入 `abc` 后按 Shift） |

## 汇编与链接

```bat
BUILD.BAT
```

或手工：

```bat
masm BIOSKEY.ASM;
link BIOSKEY.OBJ;
masm STUFF.ASM;
link STUFF.OBJ;
```

![汇编与链接](assets/build.png)

## 运行

```bat
BIOSKEY
```

提示后依次按 `a`、`b`、`c`、回车，再按 Shift（左、右均可）：

```text
BIOS INT 16h / INT 10h demo.
Type keys; press Shift to quit.

abc

Shift pressed, bye.
```

![运行结果](assets/run.png)

## 实现说明

### 1. 用 INT 10h 显示

`INT 10h` 的 `AH=0Eh` 是“电传方式输出字符”：

```asm
        mov     ah, 0eh                 ; 功能号：显示字符并后移光标
        mov     al, [si]                ; 要显示的字符
        mov     bx, 0007h               ; BH=页号 0，BL=颜色（图形模式）
        int     10h
```

它只用到 `AL`、`AH`、`BX`，不需要 `DS:DX` 指向字符串，所以提示语要自己逐字符输出（以 `'$'` 作为结束标志）。回车换行时依次输出 `0Dh` 和 `0Ah`；退格时输出 `08h`、空格、`08h`，把光标退回并擦掉字符。

### 2. 用 INT 16h 读键

最直接的读键是 `AH=00h`：等一个按键，返回 `AH=扫描码`、`AL=ASCII`。但它有个关键问题：**单独按 Shift 不会往键盘缓冲区放字符**，Shift 只是修改 BIOS 的键盘状态字节（`0040:0017`），所以 `AH=00h` 会一直等下去，永远等不到 Shift。

正确的做法是先查、再取：

```asm
key_loop:
        mov     ah, 01h
        int     16h                     ; ZF=0 表示缓冲区里有按键
        jnz     get_key

        mov     ah, 02h
        int     16h                     ; AL = 键盘状态字节
        test    al, 03h                 ; bit0=右 Shift，bit1=左 Shift
        jnz     quit
        jmp     key_loop

get_key:
        mov     ah, 00h
        int     16h                     ; 真正取走这个按键
```

- `AH=01h`：查看缓冲区是否有键，有键时 `ZF=0`，但不取走；
- `AH=02h`：读键盘状态字节，`bit0` 是右 Shift、`bit1` 是左 Shift，左右任意一个按下都能检测到；
- `AH=00h`：真正取走按键，`AL` 是 ASCII，`AH` 是扫描码。

程序里仍保留了扫描码判断（`2Ah` 左 Shift、`36h` 右 Shift）作为兜底：有的环境会把 Shift 也放进缓冲区，这时从 `AH=00h` 直接返回就能退出。

功能键（`AL=0`）直接忽略，避免把 `0` 当字符显示出来。

### 3. 结束程序不用 INT 21h

题目禁止使用 `INT 21h`，所以程序用 `INT 20h` 结束：

```asm
done:
        int     20h                     ; 终止程序，返回 DOS
```

`INT 20h` 是 DOS 1.0 时代的“终止程序”中断，只做一件事：把控制权交回 DOS，不涉及文件、显示等 DOS 功能。

### 4. INT 21h 和 BIOS 中断的关系

- **BIOS 中断**（`INT 10h`、`INT 16h`、`INT 13h` 等）由主板 ROM 提供，直接操作硬件，不依赖操作系统，任何程序（包括 DOS 本身）都能调用；
- **DOS 中断**（`INT 21h`）由 DOS 提供，工作在 BIOS 之上，提供文件、目录、内存、字符输出等更高级的功能；
- 两者的入口都在中断向量表中，但向量指向的代码不同：`INT 21h` 最终也可能调用 `INT 10h`/`INT 16h` 完成实际的屏幕和键盘操作；
- 用 `INT 10h`/`INT 16h` 写的程序不依赖 DOS 版本，甚至可以在没有 DOS 的环境（自写引导程序）中运行，代价是要自己处理光标、滚屏、按键扫描码等细节。

## 测试

正式测试用真实按键：启动 `BIOSKEY` 后依次键入 `a`、`b`、`c`、回车，再按下左 Shift，屏幕显示 `abc` 和 `Shift pressed, bye.`，程序退出，如图 `assets/run.png`。

按键是逐字符送入 DOSBox 的（按下、抬起之间有间隔），程序通过 `INT 16h` 正常读取，没有修改键盘缓冲区。

## 关于 STUFF.EXE（可选）

`STUFF.EXE` 是备用演示工具：它把 `a`、`b`、`c`、回车、Shift 这 5 个键直接写进 BIOS 键盘缓冲区（`0040:001E` 起，头指针 `0040:001A`、尾指针 `0040:001C`），然后退出。缓冲区内容在程序退出后仍然保留，随后运行的 `BIOSKEY` 用 `INT 16h` 读到的就是这些键。

```asm
        mov     ax, 40h
        mov     es, ax                  ; BIOS 数据区
        mov     di, es:[1ch]            ; 尾指针
        mov     al, [si]                ; ASCII
        mov     es:[di], al
        inc     di
        mov     al, [si+1]              ; 扫描码
        mov     es:[di], al
        inc     di
        ...
        mov     es:[1ch], di            ; 更新尾指针
```

注意两个细节：

1. 必须先 `mov ax, cs / mov ds, ax`，否则 `[si]` 读到的是 PSP 段的数据（第一次写的时候就是因为漏了这句，屏幕上出现了乱码）；
2. 缓冲区是环形队列，尾指针到 `3Eh` 要回绕到 `1Eh`。

正常测试直接运行 `BIOSKEY` 手动按键即可，不需要 `STUFF`。
