/* 第五次作业：递归求斐波那契数列 F(n)，1 <= n <= 100
 * 用 6 个 16 位无符号数保存 96 位结果，低字在前。
 * 递归函数 fib 使用记忆化：每个 n 只真正计算一次。
 */
#include <stdio.h>

#define LIMBS 6

static unsigned short memo[101][LIMBS];
static unsigned char done[101];

/* dst = a + b，按 16 位分段相加，carry 保存段间进位 */
static void add_big(unsigned short dst[LIMBS],
                    const unsigned short a[LIMBS],
                    const unsigned short b[LIMBS])
{
    unsigned int carry = 0;
    int i;

    for (i = 0; i < LIMBS; i++) {
        unsigned int sum = (unsigned int)a[i] + b[i] + carry;
        dst[i] = (unsigned short)sum;
        carry = sum >> 16;
    }
}

static int is_zero(const unsigned short a[LIMBS])
{
    int i;

    for (i = 0; i < LIMBS; i++) {
        if (a[i] != 0)
            return 0;
    }
    return 1;
}

/* 递归计算 F(n)，结果存入 memo[n]；done[n] 防止重复计算 */
static void fib(int n)
{
    if (done[n])
        return;

    if (n <= 1) {
        int i;
        for (i = 0; i < LIMBS; i++)
            memo[n][i] = 0;
        memo[n][0] = (unsigned short)n;
        done[n] = 1;
        return;
    }

    fib(n - 1);
    fib(n - 2);
    add_big(memo[n], memo[n - 1], memo[n - 2]);
    done[n] = 1;
}

/* 输出 96 位整数：复制到 work，反复除以 10，倒序输出余数 */
static void print_big(const unsigned short a[LIMBS])
{
    unsigned short work[LIMBS];
    unsigned char digits[24];
    int count = 0;
    int i;

    for (i = 0; i < LIMBS; i++)
        work[i] = a[i];

    do {
        unsigned int rem = 0;
        for (i = LIMBS - 1; i >= 0; i--) {
            unsigned int cur = (rem << 16) + work[i];
            work[i] = (unsigned short)(cur / 10);
            rem = cur % 10;
        }
        digits[count++] = (unsigned char)rem;
    } while (!is_zero(work));

    while (count > 0) {
        --count;
        putchar('0' + digits[count]);
    }
}

int main(void)
{
    int n;

    printf("n = ");
    if (scanf("%d", &n) != 1 || n < 1 || n > 100) {
        printf("n must be 1..100\n");
        return 1;
    }

    fib(n);
    printf("F(n) = ");
    print_big(memo[n]);
    putchar('\n');
    return 0;
}
