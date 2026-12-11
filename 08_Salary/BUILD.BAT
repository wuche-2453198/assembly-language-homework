@echo off
rem 第八次作业：多模块汇编与链接
rem 四个源程序分别汇编，最后一起链接成 MAIN.EXE

masm DATA.ASM;
masm FILL.ASM;
masm SHOW.ASM;
masm MAIN.ASM;
link MAIN+DATA+FILL+SHOW;

echo.
echo Build finished.
