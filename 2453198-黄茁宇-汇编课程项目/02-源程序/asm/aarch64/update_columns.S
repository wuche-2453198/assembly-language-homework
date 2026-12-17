// Darwin arm64, void. x0/x1 = leaving/entering row (may coincide),
// x2/x3 = uint32_t sums/square sums, x4 = number of columns.
// Leaf: only caller-saved x0-x9 and v0-v7, no stack or x18 use.
.text
.p2align 4
.globl _scan_update_columns_u8
_scan_update_columns_u8:
    cmp     x4, #8
    b.lo    Ltail
.p2align 4
Lcolumns:
    ldr     d0, [x0], #8
    ldr     d1, [x1], #8
    ldp     q4, q5, [x2]
    ldp     q6, q7, [x3]
    // Eight signed differences in [-255,255], eight sums in [0,510].
    usubl   v2.8h, v1.8b, v0.8b
    uaddl   v3.8h, v1.8b, v0.8b
    saddw   v4.4s, v4.4s, v2.4h
    saddw2  v5.4s, v5.4s, v2.8h
    // new^2 - old^2 = (new - old) * (new + old), signed 32-bit product.
    smlal   v6.4s, v2.4h, v3.4h
    smlal2  v7.4s, v2.8h, v3.8h
    stp     q4, q5, [x2], #32
    stp     q6, q7, [x3], #32
    sub     x4, x4, #8
    cmp     x4, #8
    b.hs    Lcolumns
Ltail:
    cbz     x4, Ldone
Lscalar: // 1..7 columns. Never touch row padding.
    ldrb    w5, [x0], #1
    ldrb    w6, [x1], #1
    ldr     w7, [x2]
    ldr     w8, [x3]
    sub     w9, w6, w5
    add     w5, w5, w6
    add     w7, w7, w9
    madd    w8, w9, w5, w8
    str     w7, [x2], #4
    str     w8, [x3], #4
    subs    x4, x4, #1
    b.ne    Lscalar
Ldone:
    ret
