# Attribution

## Code we did not write
- **PicoRV32** (`rtl/picorv32.v`) by Claire Xenia Wolf, ISC license: provided by the kit, unchanged.
- Kit infrastructure, unchanged: `rtl/soc_top.sv`, `rtl/mmio.sv`, `rtl/tcm.sv`, `tests/`, `sim/`,
  `synth/`, `docker/`, `ref/`, `iss/`, `docs/`, and the firmware skeleton in `sw/`
  (`model.c`, `kernels/`, `xtc.h`, `crt0.S`, `link.ld`, `Makefile`).

## Our additions and changes
- RTL: `rtl/xtc_coproc.sv` (coprocessor), the arithmetic units `xadd_b`, `xmax`, `xsum`,
  `xexp`, `xmac4`, `xrq`, `xrcp`, `xisqrt`, and the Phase 2 units `xtc_pipes.sv`,
  `xe_engine.sv`, `xsmx.sv`.
- Phase 2 optimizations 1-4 (see `FEATURES.md`), including our custom instructions:
  CUSTOM-2 matrix-vector instructions (`XE.CFG`, `XE.Q`, `XE.GO`) and CUSTOM-3 softmax
  instructions (`XEXPM`, `XPROB`).
- Firmware changes in `sw/`: new `kernels/xe.h` (intrinsics for the new instructions);
  kit kernels `matvec.c`, `attention.c`, `softmax.c`, `argmax.c`, `kernels.h` and `model.c`
  changed to use them behind the `XTC_NO_*` switches; `sw/Makefile` rebuilds the firmware
  when `DEFINES` change.

## Algorithms followed (textbook methods, our own RTL)
- XRCP: restoring binary long division, one quotient bit per cycle.
- XISQRT: digit-by-digit (bit-by-bit) integer square root.
- Adder trees, pipelining, saturation and fixed-point requantization: standard
  digital-design techniques; exact behaviour taken from `docs/ISA_SPEC.md` and
  `ref/model_int.py`.

## AI assistance
We used an AI assistant (Claude, by Anthropic) to explain concepts, plan the design, draft
and review RTL and firmware, run the kit's tests, and write documentation. The team reviewed
and can explain every design decision; every module was checked against the kit's tests and
the golden model `ref/model_int.py`.
