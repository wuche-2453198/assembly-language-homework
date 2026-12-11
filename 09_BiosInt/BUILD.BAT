@echo off
rem 课堂作业：BIOS 中断调用
masm BIOSKEY.ASM;
link BIOSKEY.OBJ;
masm STUFF.ASM;
link STUFF.OBJ;
echo.
echo Build finished.
