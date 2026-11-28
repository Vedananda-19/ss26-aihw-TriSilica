# Phase 2 optimizations

Each optimization is on by default and turned off with `DEFINES="XTC_NO_OPT<n>"` (RTL and
firmware). With any of them off, `make test` still passes. `sw/Makefile` rebuilds the firmware
whenever `DEFINES` change, so a switched-off build never runs stale firmware.

| # | Switch | What it does |
|---|---|---|
| 1 | `XTC_NO_OPT1` | Pipelined XMAC4 and XRQ |
| 2 | `XTC_NO_OPT2` | Matrix-vector engine (custom instructions in CUSTOM-2) |
| 3 | `XTC_NO_OPT3` | Softmax instructions (custom instructions in CUSTOM-3) |
| 4 | `XTC_NO_OPT4` | Fanout buffering, comparator/adder trees, registered trace |

## Optimization 1: pipelined XMAC4 and XRQ (`XTC_NO_OPT1`)
- **Hardware** (`rtl/xtc_coproc.sv`, `rtl/xtc_pipes.sv`): XMAC4 and XRQ run over a few cycles
  through pipelined units (2-stage 16-lane dot product, 2-stage 32x32 multiply, 3-stage
  requant) instead of one long single-cycle path. Shorter paths, about 300k um^2 less area.
- **Software:** none. Same instructions, same results, only more cycles per XMAC4/XRQ.

## Optimization 2: matrix-vector engine, custom instructions in CUSTOM-2 (`XTC_NO_OPT2`)
- **Hardware** (`rtl/xe_engine.sv`): one instruction runs a whole requantized matrix x vector,
  reading one 16-byte weight row per cycle from DTCM port B; the CPU waits on `pcpi_wait`.
  - `XE.CFG w, stride`: weight base address, bytes between output rows
  - `XE.Q q, r`: requant table (+ RMSNorm fold `r`), or a constant M, S
  - `XE.GO rd, y, shape`: run; `rd` = argmax index in ARGMAX mode
- **Software:**
  - `sw/kernels/xe.h` (new): C macros that emit the three instructions with `.insn`, the
    shape-word flags, and helpers `xe_load_x` (inputs into vector registers) and `xe_matvec`.
  - `sw/kernels/matvec.c`: each matvec is one `xe_matvec` call (load x, CFG, Q, GO) instead of
    the XLD/XMAC4/XRQ loop. Prefill (`matmul.c`) reuses it per token.
  - `sw/kernels/attention.c`: attention scores and P*V are one engine run each (const requant,
    -128 padding for scores).
  - `sw/kernels/argmax.c`: the LM head runs in ARGMAX mode and returns the token index.
  - `sw/model.c`: V is written straight into the transposed V cache (TSTORE byte stores),
    replacing the 64-iteration transpose loop.
  - `sw/kernels/kernels.h`: `XE_ON` = Xtc build and not `XTC_NO_OPT2`; off restores the kit kernels.

## Optimization 3: softmax instructions, custom instructions in CUSTOM-3 (`XTC_NO_OPT3`)
- **Hardware** (`rtl/xsmx.sv`, `rtl/xtc_coproc.sv`):
  - `XEXPM vd, vs, m, n`: XEXP on 16 lanes, lanes >= n forced to 0
  - `XPROB vd, vs, r`: `min(127, (e*r + 2^23) >> 24)` on 16 lanes (uint32 arithmetic)
- **Software:**
  - `sw/kernels/xe.h`: `XEXPM` and `XPROB` macros.
  - `sw/kernels/softmax.c`: softmax stays in vector registers (XLD, XMAX, XEXPM, XSUM, XRCP,
    XPROB, XST) instead of a scalar C loop over 64 positions.
  - `sw/kernels/kernels.h`: `XSMX_ON` = Xtc build and not `XTC_NO_OPT3`.

## Optimization 4: fanout buffering and trees (`XTC_NO_OPT4`)
- **Hardware** (`rtl/xtc_coproc.sv`, `rtl/xmax.sv`, `rtl/xsum.sv`):
  - Buffer points: `pcpi_insn`, `pcpi_rs1/rs2`, `pcpi_valid`, the FSM state and the EXEC
    counter pass through an AND with `rst_n`. The kit's synthesis buffers gate outputs but
    never flip-flop outputs, and `pcpi_insn[25]` alone drives ~1500-2000 multiplexer inputs.
    The gate lets the tool build the buffer tree a real place-and-route flow would.
    Logically a no-op (rst_n is 1 after reset).
  - XMAX and XSUM use balanced trees (5 levels) instead of chains of 16.
  - The trace output comes from a register holding the last written value instead of a
    16:1 multiplexer on a timed output port.
- **Software:** none.

## Measured (make perf)

| Build | Cycles | Clock period | T | Points |
|---|---|---|---|---|
| all optimizations off | 15,923,782 | ~49.6 ns | ~790 ms | 0 |
| 1 + 2 + 3 | 1,345,283 | 54.2 ns | 73.0 ms | 24.1 |
| 1 + 2 + 3 + 4 | 1,345,283 | 17.2 ns | 27.5 ms | 39.4 |

CUSTOM-0 and CUSTOM-1 keep the exact semantics of `docs/ISA_SPEC.md` in every
configuration; only cycle counts change.


