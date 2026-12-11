/* 第六次作业：输出指定年份、月份的日历
 * 年份 1900~2099，月份 1~12。
 * 用 Zeller 同余式计算每月 1 日是星期几。
 */
#include <stdio.h>

static const char *month_names[12] = {
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
};

static const int month_days[12] = {
    31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31
};

static int is_leap(int year)
{
    if (year % 4 != 0)
        return 0;
    if (year % 100 != 0)
        return 1;
    return year % 400 == 0;
}

static int days_in_month(int year, int month)
{
    int days = month_days[month - 1];

    if (month == 2 && is_leap(year))
        days++;
    return days;
}

/* 返回 0~6，0 表示星期日 */
static int first_weekday(int year, int month)
{
    int k, j, h;

    if (month < 3) {
        month += 12;
        year--;
    }

    k = year % 100;
    j = year / 100;
    h = (1 + 13 * (month + 1) / 5 + k + k / 4 + j / 4 + 5 * j) % 7;

    /* Zeller：0=Saturday, 1=Sunday, ..., 6=Friday */
    return (h + 6) % 7;
}

int main(void)
{
    int year, month, days, weekday, day, i;

    printf("Please input year (1900-2099): ");
    if (scanf("%d", &year) != 1 || year < 1900 || year > 2099) {
        printf("Invalid year.\n");
        return 1;
    }

    printf("Please input month (1-12): ");
    if (scanf("%d", &month) != 1 || month < 1 || month > 12) {
        printf("Invalid month.\n");
        return 1;
    }

    days = days_in_month(year, month);
    weekday = first_weekday(year, month);

    printf("\n%d  %s\n", year, month_names[month - 1]);
    printf("Su Mo Tu We Th Fr Sa\n");

    for (i = 0; i < weekday; i++)
        printf("   ");

    for (day = 1; day <= days; day++) {
        printf("%2d ", day);
        if (++weekday == 7) {
            putchar('\n');
            weekday = 0;
        }
    }
    if (weekday != 0)
        putchar('\n');

    return 0;
}
