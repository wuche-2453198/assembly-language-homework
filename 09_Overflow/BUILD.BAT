@echo off
rem 第九次作业：重写溢出中断服务程序
masm OVERFLOW.ASM;
link OVERFLOW.OBJ;
echo.
echo Build finished.
