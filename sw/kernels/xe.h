// Phase 2 intrinsics: engine (CUSTOM-2) and softmax helpers (CUSTOM-3)
#pragma once
#include <stdint.h>
#include "../xtc.h"
#include "kernels.h"

// engine
//   XE.CFG w, stride   weight base, bytes between output rows
//   XE.Q   q, r        table: q = rq_t table, r = RMSNorm fold (0 = none) / const: M, S
//   XE.GO  rd, y, shape run; rd = argmax index
#define XE_CFG(w, stride)                                                          \
    __asm__ volatile(".insn r 0x5B, 0, 0, x0, %0, %1"                              \
                     : : "r"((uint32_t)(w)), "r"((uint32_t)(stride)))
#define XE_Q(q, r)                                                                 \
    __asm__ volatile(".insn r 0x5B, 1, 0, x0, %0, %1"                              \
                     : : "r"((uint32_t)(q)), "r"((uint32_t)(r)))
#define XE_GO(y, shape) __extension__({                                            \
    uint32_t _rd;                                                                  \
    __asm__ volatile(".insn r 0x5B, 2, 0, %0, %1, %2"                              \
                     : "=r"(_rd) : "r"((uint32_t)(y)), "r"((uint32_t)(shape))      \
                     : "memory");                                                  \
    _rd; })

#define XE_SHAPE(n_out, nch, xb) \
    ((uint32_t)(n_out) | ((uint32_t)((nch) - 1) << 9) | ((uint32_t)(xb) << 13))
#define XE_RELU   (1u << 17)
#define XE_TSTORE (1u << 18)   // byte o -> y + 64*o
#define XE_RQC    (1u << 19)   // const requant
#define XE_PAD    (1u << 20)   // pad last row with -128
#define XE_AMAX   (1u << 21)   // argmax only

// x chunks -> V0..V(n-1)
static inline void xe_load_x(const int8_t *x, int n) {
    XLD(V0, x, 0);
    if (n > 1)  XLD(V1, x, 16);
    if (n > 2)  XLD(V2, x, 32);
    if (n > 3)  XLD(V3, x, 48);
    if (n > 4)  XLD(V4, x, 64);
    if (n > 5)  XLD(V5, x, 80);
    if (n > 6)  XLD(V6, x, 96);
    if (n > 7)  XLD(V7, x, 112);
    if (n > 8)  XLD(V8, x, 128);
    if (n > 9)  XLD(V9, x, 144);
    if (n > 10) XLD(V10, x, 160);
    if (n > 11) XLD(V11, x, 176);
    if (n > 12) XLD(V12, x, 192);
    if (n > 13) XLD(V13, x, 208);
    if (n > 14) XLD(V14, x, 224);
    if (n > 15) XLD(V15, x, 240);
}

// y = requant(W . x), rq per 4 outputs, folded with r
static inline void xe_matvec(const int8_t *x, int n_in, const int8_t *w, int n_out,
                             const rq_t *rq, uint32_t r, uint32_t flags, int8_t *y) {
    xe_load_x(x, n_in / 16);
    XE_CFG(w, n_in);
    XE_Q(rq, r);
    (void)XE_GO(y, XE_SHAPE(n_out, n_in / 16, 0) | flags);
}

// softmax helpers
//   XEXPM vd, vs, m, n : vd.b[i] = i < n ? EXP_LUT[clamp(m - vs.b[i])] : 0
//   XPROB vd, vs, r    : vd.b[i] = min(127, (u8(vs.b[i]) * r + 2^23) >> 24)
#define XEXPM(vd, vs, m, n)                                                        \
    __asm__ volatile(".insn r 0x7B, 0, %1, x%0, %2, %3"                            \
                     : : "i"(vd), "i"(vs), "r"((int32_t)(m)), "r"((uint32_t)(n)))
#define XPROB(vd, vs, r)                                                           \
    __asm__ volatile(".insn r 0x7B, 1, %1, x%0, %2, x0"                            \
                     : : "i"(vd), "i"(vs), "r"((uint32_t)(r)))
