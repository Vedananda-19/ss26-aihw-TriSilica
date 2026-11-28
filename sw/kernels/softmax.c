#include "kernels.h"
#include "scalar.h"
#include "../mmio.h"

#if !USE_XTC
// m = max s; e = EXP_LUT[clamp(m - s, 0, 255)]; p = min(127, (e * XRCP(sum e) + 2^23) >> 24)
void k_softmax(const int8_t *s, int t, const uint8_t *exp_lut, int8_t *p) {
    prof(PROF_SOFTMAX);
    uint8_t e[CTX];
    int32_t m = -128;
    for (int i = 0; i <= t; i++) if (s[i] > m) m = s[i];
    uint32_t sum = 0;
    for (int i = 0; i <= t; i++) {
        int32_t d = m - s[i];
        e[i] = exp_lut[d < 0 ? 0 : d > 255 ? 255 : d];
        sum += e[i];
    }
    uint32_t r = rcp32(sum);
    for (int i = 0; i < CTX; i++) {
        uint32_t v = i <= t ? (e[i] * r + (1u << 23)) >> 24 : 0;
        p[i] = (int8_t)(v > 127 ? 127 : v);
    }
    prof(PROF_OTHER);
}
#elif XSMX_ON
#include "xe.h"
// softmax instructions: V0..V3 scores, V4..V7 exp (XEXPM), XPROB -> p
void k_softmax(const int8_t *s, int t, const uint8_t *exp_lut, int8_t *p) {
    (void)exp_lut;
    prof(PROF_SOFTMAX);
    int nc = t / 16 + 1;
    int nl = t - 16 * (nc - 1) + 1;        // valid lanes, last chunk
    int32_t m = -128;
    XLD(V0, s, 0);                m = XMAX(V0, m);
    if (nc > 1) { XLD(V1, s, 16); m = XMAX(V1, m); }
    if (nc > 2) { XLD(V2, s, 32); m = XMAX(V2, m); }
    if (nc > 3) { XLD(V3, s, 48); m = XMAX(V3, m); }
    uint32_t sum;
    XEXPM(V4, V0, m, nc > 1 ? 16 : nl);                 sum = XSUM(V4, 0);
    if (nc > 1) { XEXPM(V5, V1, m, nc > 2 ? 16 : nl);  sum = XSUM(V5, sum); }
    if (nc > 2) { XEXPM(V6, V2, m, nc > 3 ? 16 : nl);  sum = XSUM(V6, sum); }
    if (nc > 3) { XEXPM(V7, V3, m, nl);                sum = XSUM(V7, sum); }
    uint32_t r = XRCP(sum);
    XPROB(V0, V4, r);                XST(V0, p, 0);
    if (nc > 1) { XPROB(V1, V5, r);  XST(V1, p, 16); }
    if (nc > 2) { XPROB(V2, V6, r);  XST(V2, p, 32); }
    if (nc > 3) { XPROB(V3, V7, r);  XST(V3, p, 48); }
    prof(PROF_OTHER);
}
#else
#include "xtc_util.h"
void k_softmax(const int8_t *s, int t, const uint8_t *exp_lut, int8_t *p) {
    (void)exp_lut;                        // XEXP has the table built in
    prof(PROF_SOFTMAX);
    uint8_t e[CTX] __attribute__((aligned(16)));
    int n_chunk = t / 16 + 1;
    int32_t m = -128;
    for (int c = 0; c < n_chunk; c++) {
        XLD(V0, s, 16 * c);
        m = XMAX(V0, m);
    }
    for (int c = 0; c < n_chunk; c++) {
        XLD(V0, s, 16 * c);
        XEXP(V1, V0, m);
        XST(V1, e, 16 * c);
    }
    for (int i = t + 1; i < 16 * n_chunk; i++) e[i] = 0;   // positions past t
    uint32_t sum = 0;
    for (int c = 0; c < n_chunk; c++) {
        XLD(V1, e, 16 * c);
        sum = XSUM(V1, sum);
    }
    uint32_t r = XRCP(sum);
    for (int i = 0; i < CTX; i++) {
        uint32_t v = i < 16 * n_chunk ? (e[i] * r + (1u << 23)) >> 24 : 0;
        p[i] = (int8_t)(v > 127 ? 127 : v);
    }
    prof(PROF_OTHER);
}
#endif
