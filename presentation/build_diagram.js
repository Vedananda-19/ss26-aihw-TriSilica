// Architecture diagram (one editable slide, deck style). Built from the team's sketch.
const pptxgen = require("pptxgenjs");
const pres = new pptxgen();
pres.layout = "LAYOUT_16x9";
const COL = { ink: "1C232B", slate: "2B3540", mute: "6B7785", line: "8A97A5", soft: "EEF1F4",
  copper: "C8742B", teal: "3C7A89", white: "FFFFFF" };
const s = pres.addSlide();
s.background = { color: COL.white };

function rbox(x, y, w, h, fill, line, dash) {
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.06,
    fill: fill ? { color: fill } : { type: "none" },
    line: line ? { color: line, width: 1, dashType: dash || "solid" } : { type: "none" } });
}
function txt(runs, x, y, w, h, o = {}) {
  s.addText(runs, Object.assign({ x, y, w, h, margin: 0, fontFace: "Calibri", valign: "top",
    isTextBox: true }, o));
}
function arrow(x, y, w, h, color, both) {
  s.addShape(pres.shapes.LINE, { x, y, w, h, line: { color, width: 1.75,
    endArrowType: "triangle", beginArrowType: both ? "triangle" : undefined } });
}
const T = (t, o) => ({ text: t, options: o });

// GPT program (outside the chip)
rbox(7.25, 0.15, 2.3, 0.45, COL.soft, COL.line);
txt([T("GPT model  (C program)", { bold: true, fontSize: 11, color: COL.ink })], 7.25, 0.15, 2.3, 0.45, { align: "center", valign: "middle" });

// top-level module frame
rbox(0.3, 0.8, 9.4, 4.65, null, COL.line, "dash");
txt([T("soc_top  (top-level module)", { bold: true, fontSize: 10, color: COL.mute })], 0.45, 0.86, 3, 0.25);

// coprocessor
rbox(0.5, 1.2, 4.6, 4.05, COL.soft, null);
txt([T("xtc_coproc  ·  our coprocessor", { bold: true, fontSize: 12, color: COL.ink })], 0.68, 1.27, 4.2, 0.3);

rbox(0.7, 1.62, 4.2, 0.5, COL.white, COL.line);
txt([T("Decoder", { bold: true, fontSize: 11, color: COL.ink }), T("   which of our instructions?  legal encoding?", { fontSize: 10, color: COL.mute })],
  0.85, 1.62, 4.0, 0.5, { valign: "middle" });

rbox(0.7, 2.3, 1.95, 1.3, COL.white, COL.line);
txt([T("Control unit (FSM)", { bold: true, fontSize: 11, color: COL.ink, breakLine: true }),
  T("decides when each unit runs and when to answer", { fontSize: 9, color: COL.mute, breakLine: true }),
  T(" ", { fontSize: 5, breakLine: true }),
  T("IDLE", { fontSize: 10, bold: true, color: COL.copper, breakLine: true }), T("→ MEM / EXEC / ITER / ENG", { fontSize: 9.5, bold: true, color: COL.copper, breakLine: true }), T("→ RESP (ready)", { fontSize: 10, bold: true, color: COL.copper })],
  0.82, 2.38, 1.75, 1.15);

rbox(0.7, 3.75, 1.95, 1.3, COL.white, COL.line);
txt([T("Vector registers", { bold: true, fontSize: 11, color: COL.ink, breakLine: true }),
  T("16 × 128 bit", { fontSize: 10, color: COL.mute })], 0.82, 3.83, 1.75, 0.5);
for (let r = 0; r < 2; r++) for (let i = 0; i < 8; i++)
  s.addShape(pres.shapes.RECTANGLE, { x: 0.84 + i * 0.205, y: 4.38 + r * 0.25, w: 0.185, h: 0.2,
    fill: { color: (i + r * 8) % 4 === 0 ? COL.copper : COL.soft }, line: { color: COL.line, width: 0.5 } });

rbox(2.85, 2.3, 2.05, 2.75, COL.white, COL.line);
txt([T("Vector ALU", { bold: true, fontSize: 11, color: COL.ink, breakLine: true }),
  T("dedicated maths modules", { fontSize: 9, color: COL.mute, breakLine: true }),
  T(" ", { fontSize: 5, breakLine: true }),
  T("XMAC4  dot products", { fontSize: 9.5, color: COL.slate, breakLine: true }),
  T("XRQ  requantize", { fontSize: 9.5, color: COL.slate, breakLine: true }),
  T("XADD.B · XMAX · XSUM · XEXP", { fontSize: 9.5, color: COL.slate, breakLine: true }),
  T("XRCP · XISQRT  (iterative)", { fontSize: 9.5, color: COL.slate })],
  2.97, 2.38, 1.85, 2.6);

// inner arrows
arrow(1.67, 2.12, 0, 0.18, COL.line);                 // decoder -> FSM
arrow(2.65, 4.4, 0.2, 0, COL.line, true);             // registers <-> ALU

// memories
rbox(5.55, 1.2, 2.0, 1.15, COL.teal, null);
txt([T("DTCM", { bold: true, fontSize: 12, color: COL.white, breakLine: true }),
  T("data memory", { fontSize: 9.5, color: COL.white, breakLine: true }),
  T("weights · KV cache · activations", { fontSize: 9, color: COL.white })], 5.65, 1.28, 1.85, 1.0);

rbox(7.85, 1.2, 1.7, 0.85, COL.slate, null);
txt([T("ITCM", { bold: true, fontSize: 12, color: COL.white, breakLine: true }),
  T("instruction memory", { fontSize: 9.5, color: COL.white })], 7.95, 1.28, 1.55, 0.7);

// CPU
rbox(7.35, 2.85, 2.2, 1.35, COL.ink, null);
txt([T("PicoRV32", { bold: true, fontSize: 14, color: COL.white, breakLine: true }),
  T("RISC-V CPU (RV32IM)", { fontSize: 10, color: "B8C2CC" })], 7.35, 2.85, 2.2, 1.35, { align: "center", valign: "middle" });

// MMIO
rbox(7.35, 4.55, 2.2, 0.6, COL.white, COL.line);
txt([T("MMIO", { bold: true, fontSize: 10, color: COL.ink }), T("   UART · HALT · cycle counter", { fontSize: 9, color: COL.mute })],
  7.45, 4.55, 2.05, 0.6, { valign: "middle" });

// connections
arrow(8.7, 0.6, 0, 0.6, COL.mute);
txt([T("compiled with GCC", { fontSize: 9, color: COL.mute, italic: true })], 7.3, 0.6, 1.3, 0.2, { align: "right" });
arrow(8.7, 2.05, 0, 0.8, COL.mute);
txt([T("fetch", { fontSize: 9, color: COL.mute, italic: true })], 8.78, 2.33, 0.6, 0.25);
arrow(8.45, 4.2, 0, 0.35, COL.mute, true);

arrow(5.1, 1.78, 0.45, 0, COL.teal, true);
txt([T("port B", { fontSize: 8.5, bold: true, color: COL.teal, breakLine: true }), T("128-bit", { fontSize: 8.5, bold: true, color: COL.teal })], 5.1, 1.88, 0.45, 0.4, { align: "center" });
arrow(7.05, 2.35, 0.45, 0.5, COL.teal, true);
txt([T("port A · 32-bit", { fontSize: 9, bold: true, color: COL.teal })], 6.05, 2.55, 1.1, 0.22);

// PCPI
arrow(5.1, 3.8, 2.25, 0, COL.copper);
s.addShape(pres.shapes.LINE, { x: 5.1, y: 3.35, w: 2.25, h: 0, line: { color: COL.copper, width: 1.75, beginArrowType: "triangle" } });
txt([T("PCPI", { bold: true, fontSize: 12, color: COL.copper })], 5.1, 2.98, 2.25, 0.3, { align: "center" });
txt([T("valid · insn · rs1 · rs2", { fontSize: 9, color: COL.slate })], 5.1, 3.4, 2.25, 0.22, { align: "center" });
txt([T("ready · wait · wr · rd", { fontSize: 9, color: COL.slate })], 5.1, 3.85, 2.25, 0.22, { align: "center" });

(async () => { await pres.writeFile({ fileName: "architecture.pptx" }); console.log("ok"); })();
