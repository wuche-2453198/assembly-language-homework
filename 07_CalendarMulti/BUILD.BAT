@echo off
rem 第七次作业：多模块汇编与链接
rem 四个源程序分别汇编，最后一起链接成 MAIN.EXE

masm MAIN.ASM;
masm INPUT.ASM;
masm CALC.ASM;
masm OUTPUT.ASM;
link MAIN+INPUT+CALC+OUTPUT;

rem 演示近调用/远调用的程序
masm CALLDEMO.ASM;
link CALLDEMO.OBJ;

echo.
echo Build finished.
