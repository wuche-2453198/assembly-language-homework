// Darwin arm64 C ABI, void. x0 packed opaque RGBA, x1 output gray row,
// x2/x3 source width/height >= 2, x4 output pairs, x5 Projection*, d0 unit y.
// Process two columns in FP64 lanes. C++ handles an odd last column.
// Leaf: save the ABI-preserved low halves of v8-v15. No x18 or x19-x29 use.
// The 64-byte frame preserves 16-byte alignment.
.text
.p2align 4
.globl _scan_warp_rgba_pairs
_scan_warp_rgba_pairs:
    cbz     x4, Lempty
    stp     d8, d9, [sp, #-64]!
    stp     d10, d11, [sp, #16]
    stp     d12, d13, [sp, #32]
    stp     d14, d15, [sp, #48]

    ldr     x6, [x5]
    sub     x6, x6, #1
    ucvtf   d13, x6
    dup     v13.2d, v13.d[0]
    // Projection: two size_t dimensions followed by a,b,c,d,e,f,g,h.
    add     x5, x5, #16
    ld1r    {v1.2d}, [x5], #8
    ld1r    {v2.2d}, [x5], #8
    ld1r    {v3.2d}, [x5], #8
    ld1r    {v4.2d}, [x5], #8
    ld1r    {v5.2d}, [x5], #8
    ld1r    {v6.2d}, [x5], #8
    ld1r    {v7.2d}, [x5], #8
    ld1r    {v22.2d}, [x5]
    dup     v0.2d, v0.d[0]
    fmul    v2.2d, v2.2d, v0.2d
    fmul    v5.2d, v5.2d, v0.2d
    fmov    v12.2d, #1.0
    fmov    v17.2d, #2.0
    fmov    v25.2d, #0.5
    movi    v24.16b, #0
    movi    v16.16b, #0
    mov     v16.d[1], v12.d[0]
    sub     x6, x2, #1
    sub     x7, x3, #1
    ucvtf   d8, x6
    ucvtf   d9, x7
    dup     v8.2d, v8.d[0]
    dup     v9.2d, v9.d[0]
    fsub    v10.2d, v8.2d, v12.2d
    fsub    v11.2d, v9.2d, v12.2d
    lsl     x3, x2, #2
    // TBL selects the two left or right channel bytes, zeroing other bytes.
    adr     x6, Lmasks
    ldp     q14, q15, [x6]

.p2align 4
Lwarp:
    fdiv    v18.2d, v16.2d, v13.2d
    fadd    v16.2d, v16.2d, v17.2d
    mov     v19.16b, v12.16b
    mov     v20.16b, v2.16b
    mov     v21.16b, v5.16b
    fmla    v19.2d, v7.2d, v18.2d
    fmla    v20.2d, v1.2d, v18.2d
    fmla    v21.2d, v4.2d, v18.2d
    fmla    v19.2d, v22.2d, v0.2d
    fadd    v20.2d, v20.2d, v3.2d
    fadd    v21.2d, v21.2d, v6.2d
    fdiv    v20.2d, v20.2d, v19.2d
    fdiv    v21.2d, v21.2d, v19.2d
    fmax    v20.2d, v20.2d, v24.2d
    fmax    v21.2d, v21.2d, v24.2d
    fmin    v20.2d, v20.2d, v8.2d
    fmin    v21.2d, v21.2d, v9.2d
    // At the right/bottom border use the penultimate cell with fraction 1.
    // Both 8-byte gathers are thus inside the row, even at the last corner.
    fmin    v23.2d, v20.2d, v10.2d
    fmin    v26.2d, v21.2d, v11.2d
    frintm  v23.2d, v23.2d
    frintm  v26.2d, v26.2d
    fsub    v20.2d, v20.2d, v23.2d
    fsub    v21.2d, v21.2d, v26.2d
    fcvtzu  v23.2d, v23.2d
    fcvtzu  v26.2d, v26.2d
    umov    x6, v23.d[0]
    umov    x7, v23.d[1]
    umov    x8, v26.d[0]
    umov    x9, v26.d[1]
    madd    x6, x8, x2, x6
    madd    x7, x9, x2, x7
    add     x6, x0, x6, lsl #2
    add     x7, x0, x7, lsl #2
    ldr     d18, [x6]
    ld1     {v18.d}[1], [x7]
    ldr     d19, [x6, x3]
    add     x7, x7, x3
    ld1     {v19.d}[1], [x7]
    movi    v30.2s, #128
    // Exact same fused interpolation and rounding order as the C++ path.
    .irp weight, 77, 150, 29
    tbl     v26.16b, {v18.16b}, v14.16b
    tbl     v27.16b, {v18.16b}, v15.16b
    tbl     v28.16b, {v19.16b}, v14.16b
    tbl     v29.16b, {v19.16b}, v15.16b
    ucvtf   v26.2d, v26.2d
    ucvtf   v27.2d, v27.2d
    ucvtf   v28.2d, v28.2d
    ucvtf   v29.2d, v29.2d
    fsub    v27.2d, v27.2d, v26.2d
    fsub    v29.2d, v29.2d, v28.2d
    fmla    v26.2d, v27.2d, v20.2d
    fmla    v28.2d, v29.2d, v20.2d
    fsub    v28.2d, v28.2d, v26.2d
    fmla    v26.2d, v28.2d, v21.2d
    fadd    v26.2d, v26.2d, v25.2d
    fcvtzu  v26.2d, v26.2d
    xtn     v26.2s, v26.2d
    movi    v31.2s, #\weight
    mla     v30.2s, v26.2s, v31.2s
    .if \weight != 29
    ushr    v18.2d, v18.2d, #8
    ushr    v19.2d, v19.2d, #8
    .endif
    .endr
    xtn     v30.4h, v30.4s
    shrn    v30.8b, v30.8h, #8
    str     h30, [x1], #2
    subs    x4, x4, #1
    b.ne    Lwarp
    ldp     d14, d15, [sp, #48]
    ldp     d12, d13, [sp, #32]
    ldp     d10, d11, [sp, #16]
    ldp     d8, d9, [sp], #64
Lempty:
    ret
.p2align 4
Lmasks:
    .quad   0xffffffffffffff00, 0xffffffffffffff08
    .quad   0xffffffffffffff04, 0xffffffffffffff0c
