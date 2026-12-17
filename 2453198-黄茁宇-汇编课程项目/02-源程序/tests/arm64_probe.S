// Darwin arm64 C ABI: uint32_t scanlite_arm64_probe(uint32_t value).
// w0 holds the argument and the result. v0 is caller-saved. Leaf function,
// no stack frame or callee-saved registers. Four 32-bit lanes, no loop or tail.
.text
.p2align 2
.globl _scanlite_arm64_probe
_scanlite_arm64_probe:
    dup     v0.4s, w0
    add     v0.4s, v0.4s, v0.4s
    umov    w0, v0.s[3]
    ret
