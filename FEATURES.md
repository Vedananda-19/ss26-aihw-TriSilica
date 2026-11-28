# Phase 2 features

Each feature is on by default and turned off with `DEFINES="XTC_NO_<NAME>"` (RTL and
firmware). With any feature off, `make test` still passes.

| Feature | Switch | Files | What it does |
|---|---|---|---|
| PIPE | `XTC_NO_PIPE` | `rtl/xtc_coproc.sv`, `rtl/xtc_pipes.sv` | XMAC4 and XRQ run over a few cycles through pipelined units (2-stage 16-lane dot product, 2-stage 32x32 multiply) instead of one long single-cycle path. Shorter critical path, less area. |
| ENGINE | `XTC_NO_ENGINE` | `rtl/xe_engine.sv`, `sw/kernels/xe.h`, `matvec.c`, `attention.c`, `argmax.c`, `model.c` | CUSTOM-2 (0x5B) streaming matrix-vector engine (`XE.CFG`, `XE.Q`, `XE.GO`): one instruction runs a whole requantized matvec, reading one 16-byte weight row per cycle from DTCM port B. Used for the linear layers, attention scores and P*V, the V-cache transpose and the LM-head argmax. |
| SOFTMAX | `XTC_NO_SOFTMAX` | `rtl/xsmx.sv`, `sw/kernels/softmax.c` | CUSTOM-3 (0x7B) `XEXPM` (masked exp lookup) and `XPROB` (probability per lane): softmax stays in vector registers instead of a scalar loop over 64 positions. |

CUSTOM-0 and CUSTOM-1 keep the exact semantics of `docs/ISA_SPEC.md`; only cycle counts change.
