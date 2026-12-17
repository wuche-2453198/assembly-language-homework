// Darwin arm64, void. x0/x1: first interior pixel/output, x2/x3: column
// sums/square sums at the first leaving column, x4: window, x5: pair count,
// x6: previous Moments {uint64_t S,Q}, updated on return. d0: area, d1: k.
// Leaf uses only caller-saved x0-x9, v0-v7, v16-v31. SP and x18 untouched.
// C++ handles replicated edges, narrow images and any unpaired final pixel.
.text
.p2align 4
.globl _scan_sauvola_pairs
_scan_sauvola_pairs:
    cbz     x5, Ldone
    add     x7, x2, x4, lsl #2
    add     x8, x3, x4, lsl #2
    ldr     q2, [x6]
    // Maximum Q = 255^4 < 2^32. Modular 32-bit prefix sums are exact.
    dup     v16.2s, v2.s[0]
    dup     v17.2s, v2.s[2]
    dup     v0.2d, v0.d[0]
    dup     v1.2d, v1.d[0]
    movi    v2.16b, #0
    fmov    v3.2d, #1.0
    mov     x9, #0x3f80000000000000   // 1 / 128
    dup     v4.2d, x9
.p2align 4
Lpairs:
    ldr     d18, [x2], #8
    ldr     d19, [x3], #8
    ldr     d20, [x7], #8
    ldr     d21, [x8], #8
    ldr     h22, [x0], #2
    // Add (delta0, delta0 + delta1) to the previous window in both lanes.
    sub     v20.2s, v20.2s, v18.2s
    sub     v21.2s, v21.2s, v19.2s
    ext     v18.8b, v2.8b, v20.8b, #4
    ext     v19.8b, v2.8b, v21.8b, #4
    add     v20.2s, v20.2s, v18.2s
    add     v21.2s, v21.2s, v19.2s
    add     v20.2s, v20.2s, v16.2s
    add     v21.2s, v21.2s, v17.2s
    dup     v16.2s, v20.s[1]
    dup     v17.2s, v21.s[1]
    uxtl    v20.2d, v20.2s
    uxtl    v21.2d, v21.2s
    ucvtf   v20.2d, v20.2d
    ucvtf   v21.2d, v21.2d
    fdiv    v20.2d, v20.2d, v0.2d
    fdiv    v21.2d, v21.2d, v0.2d
    fmls    v21.2d, v20.2d, v20.2d
    fmaxnm  v21.2d, v21.2d, v2.2d
    fsqrt   v21.2d, v21.2d
    fmul    v21.2d, v21.2d, v4.2d
    fsub    v21.2d, v21.2d, v3.2d
    mov     v23.16b, v3.16b
    fmla    v23.2d, v21.2d, v1.2d
    fmul    v20.2d, v20.2d, v23.2d
    frinti  v20.2d, v20.2d
    // For 0 <= k <= 1 and 8-bit samples the threshold is in [0,255].
    fcvtzu  v20.2d, v20.2d
    xtn     v20.2s, v20.2d
    xtn     v20.4h, v20.4s
    xtn     v20.8b, v20.8h
    cmhi    v22.8b, v22.8b, v20.8b
    str     h22, [x1], #2
    subs    x5, x5, #1
    b.ne    Lpairs
    zip1    v16.2s, v16.2s, v17.2s
    uxtl    v16.2d, v16.2s
    str     q16, [x6]
Ldone:
    ret
