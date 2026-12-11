/* 第九次作业：C 语言中的溢出检测
 * 1. 先演示 C 默认的“NB”行为：溢出后结果按补码回绕，程序不报错；
 * 2. 再用内联汇编把 OF 取出来判断（用 seto，不用 JO/JNO）。
 */
#include <stdio.h>

/* 计算 a + b，结果写入 *result；返回 1 表示有符号溢出
 * 内联汇编执行 add 后立即用 seto 把 OF 取到字节变量，
 * 没有使用 JO / JNO 跳转。
 */
static int add_overflow(int a, int b, int *result)
{
    unsigned char ov;

    __asm__ volatile (
        "movl  %2, %%eax\n\t"
        "addl  %3, %%eax\n\t"
        "movl  %%eax, %0\n\t"
        "seto  %1\n\t"
        : "=m"(*result), "=q"(ov)
        : "r"(a), "r"(b)
        : "eax", "cc"
    );

    return ov;
}

int main(void)
{
    volatile int max = 2147483647;      /* 用变量避免编译期常量折叠 */
    volatile int one = 1;
    int r;

    /* 1. C 的默认行为：不报错，结果回绕成负数 */
    r = max + one;
    printf("C default : 2147483647 + 1 = %d  (no error reported)\n", r);

    /* 2. 内联汇编检测：溢出时丢弃结果并报错 */
    if (add_overflow(max, one, &r))
        printf("inline asm: overflow detected, result discarded\n");
    else
        printf("inline asm: no overflow, result = %d\n", r);

    /* 3. 不溢出时正常返回结果 */
    if (add_overflow(100, 200, &r))
        printf("inline asm: overflow detected\n");
    else
        printf("inline asm: 100 + 200 = %d\n", r);

    return 0;
}
