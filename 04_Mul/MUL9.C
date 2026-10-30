/* 第四次作业（3）：用 C 输出九九乘法表 */
#include <stdio.h>

int main(void)
{
    int row, col;

    puts("The 9mul9 table:");
    for (row = 9; row >= 1; row--) {
        for (col = 1; col <= row; col++) {
            /* 每项占 8 列：%-2d 使一位数乘积后也带一个空格 */
            printf("%d*%d=%-2d  ", row, col, row * col);
        }
        putchar('\n');
    }
    return 0;
}
