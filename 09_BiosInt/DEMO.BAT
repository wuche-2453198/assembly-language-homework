@echo off
rem 演示用：先用 STUFF 向 BIOS 键盘缓冲区预填 "abc"、回车、Shift，
rem 再运行 BIOSKEY，效果与手动按键相同。
STUFF
BIOSKEY
