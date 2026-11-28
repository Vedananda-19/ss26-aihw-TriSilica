const pptxgen = require("pptxgenjs");
const { applyTheme } = require(process.env.SKILL + "/scripts/apply_theme.js");

const THEME = {
  name: "Silicon", headFontFace: "Calibri", bodyFontFace: "Calibri",
  colors: { dk1: "1C232B", lt1: "FFFFFF", dk2: "2B3540", lt2: "EEF1F4",
    accent1: "C8742B", accent2: "3C7A89", accent3: "8A97A5", accent4: "5B8C5A",
    accent5: "B5473A", accent6: "D9B26F", hlink: "3C7A89", folHlink: "8A97A5" },
};
const HEX = THEME.colors;
// canvas-style colours (dark diagram)
const CV = { bg: "1E1F22", card: "26282C", text: "E6E6E6", mute: "A0A4AA", green: "4CAF6E",
  teal: "3FB6B2", red: "C0504D", purple: "8C6BD9", orange: "D08A3C", yellow: "C9B458", gray: "7C8087" };

const pres = new pptxgen();
pres.layout = "LAYOUT_16x9";
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "Tensor coprocessor for PicoRV32";
const C = pres.SchemeColor;
const W = 10, M = 0.55;

pres.defineSlideMaster({ title: "Dark", background: { color: C.text1 },
  slideNumber: { x: 9.2, y: 5.25, w: 0.5, h: 0.25, color: C.accent3, fontSize: 10, align: "right" } });
pres.defineSlideMaster({ title: "Canvas", background: { color: CV.bg },
  slideNumber: { x: 9.2, y: 5.25, w: 0.5, h: 0.25, color: CV.mute, fontSize: 10, align: "right" } });
pres.defineSlideMaster({ title: "Content", background: { color: C.background1 },
  objects: [{ placeholder: { options: { name: "title", type: "title", x: M, y: 0.3, w: W - 2 * M, h: 0.6,
    fontSize: 26, bold: true, color: C.text1, valign: "top", align: "left", margin: 0 }, text: "" } }],
  slideNumber: { x: 9.2, y: 5.25, w: 0.5, h: 0.25, color: C.accent3, fontSize: 10, align: "right" } });

const T = (text, options = {}) => ({ text, options });
function pad(s, x, y, sz = 0.14, color = C.accent1) {
  s.addShape(pres.shapes.RECTANGLE, { x, y, w: sz, h: sz, fill: { color }, line: { type: "none" } });
}
function label(s, text, x, y, w, color = C.accent1) {
  pad(s, x, y + 0.06, 0.12, color);
  s.addText(text, { x: x + 0.22, y, w, h: 0.26, fontSize: 11, bold: true, color, margin: 0, charSpacing: 1, isTextBox: true });
}
function box(s, x, y, w, h, fill, line, lw = 1) {
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.06,
    fill: fill ? { color: fill } : { type: "none" }, line: line ? { color: line, width: lw } : { type: "none" } });
}
function txt(s, runs, x, y, w, h, o = {}) {
  s.addText(runs, Object.assign({ x, y, w, h, margin: 0, valign: "top", isTextBox: true }, o));
}
function arrow(s, x, y, w, h, color, both, width = 1.5) {
  const fh = w < 0, fv = h < 0;
  if (fh) { x += w; w = -w; }
  if (fv) { y += h; h = -h; }
  s.addShape(pres.shapes.LINE, { x, y, w, h, flipH: fh, flipV: fv,
    line: { color, width, endArrowType: "triangle", beginArrowType: both ? "triangle" : undefined } });
}
function sub(s, text) {  // one-line message under the title
  txt(s, text, M, 0.88, W - 2 * M, 0.35, { fontSize: 13, color: C.text2 });
}

// ============================================================ 1 title
pres.addSection({ title: "Intro" });
let s = pres.addSlide({ masterName: "Dark", sectionTitle: "Intro" });
label(s, "SILICONSPRINT 2026  ·  TENSOR-CORE TRACK", M, 0.6, 6);
txt(s, "A tensor coprocessor for a tiny RISC-V chip", M, 1.25, 8.2, 1.5, { fontSize: 40, bold: true, color: C.background1 });
txt(s, "How we built it, how we checked it, and how we made it 34× faster", M, 2.85, 8.4, 0.5, { fontSize: 18, color: C.accent3 });
txt(s, [T("[Team name]", { bold: true, color: C.background1, breakLine: true }),
  T("[Member 1]  ·  [Member 2]  ·  [Member 3]", { color: C.accent3, breakLine: true }),
  T("[College]", { color: C.accent3 })], M, 4.0, 7, 1.0, { fontSize: 14 });
for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++)
  pad(s, 8.0 + c * 0.32, 3.9 + r * 0.32, 0.16, (r + c) % 3 === 0 ? C.accent1 : C.text2);
s.addNotes("Introduce the team. We built the coprocessor that runs a tiny GPT's custom AI instructions on a small RISC-V CPU, checked it against the reference model, then made the whole chip about 34x faster.");

// ============================================================ 2 task
s = pres.addSlide({ masterName: "Content", sectionTitle: "Intro" });
s.addText("What we were asked to build", { placeholder: "title" });
txt(s, [
  T("A tiny GPT (TinyChar-GPT: 2 layers, 64-dim, int8) is written in C and runs on PicoRV32, a small RISC-V CPU.", { breakLine: true }),
  T("Its maths kernels use 12 custom instructions, the Xtc set. The CPU doesn't implement them: it hands each one to a coprocessor over a handshake called PCPI.", { breakLine: true }),
  T("Our job: design that coprocessor in Verilog, so the model prints exactly what the reference Python model prints, then make the whole chip as fast as we can.", {}),
], M, 1.1, 4.7, 2.9, { fontSize: 14, color: C.text2, paraSpaceAfter: 10 });
box(s, M, 4.1, 4.7, 0.8, C.background2);
txt(s, [T("Public prompt → output", { bold: true, fontSize: 11, color: C.text1, breakLine: true }),
  T("ROMEO: But soft, the shall be the strange of the world of the st", { italic: true, fontSize: 12, color: C.accent2 })],
  M + 0.2, 4.18, 4.4, 0.65);
[["12", "custom instructions to implement (loads, dot products, requantize, softmax steps…)", C.accent1],
 ["35", "points for correctness: public and hidden prompts, all or nothing", C.accent2],
 ["40", "points for speed: T = cycles × clock period, area under 1.06 mm²", C.text2]].forEach(([big, small, col], i) => {
  const y = 1.1 + i * 1.28;
  box(s, 5.6, y, 3.85, 1.1, C.background2);
  txt(s, big, 5.8, y + 0.12, 0.9, 0.86, { fontSize: 34, bold: true, color: col, valign: "middle" });
  txt(s, small, 6.75, y + 0.12, 2.55, 0.86, { fontSize: 12, color: C.text2, valign: "middle" });
});
s.addNotes("The kit gives us the CPU, memories, firmware, tests and a Python golden model. We write rtl/xtc_coproc.sv. Phase 1 is correctness (35 points), Phase 2 is speed (40 points).");

// ============================================================ 3 architecture (canvas style)
pres.addSection({ title: "Architecture" });
s = pres.addSlide({ masterName: "Canvas", sectionTitle: "Architecture" });
txt(s, "Architecture", M, 0.3, 5, 0.55, { fontSize: 26, bold: true, color: CV.text });
txt(s, "Our design notes, drawn as one system", M, 0.82, 5, 0.3, { fontSize: 12, color: CV.mute });
function cbox(x, y, w, h, color, runs, o = {}) {
  box(s, x, y, w, h, CV.card, color, 1.25);
  txt(s, runs, x + 0.12, y + 0.08, w - 0.24, h - 0.14, Object.assign({ fontSize: 9.5, color: CV.text }, o));
}
const B = (t) => T(t, { bold: true, fontSize: 15, color: CV.text, breakLine: true });
const L = (t, last) => T(t, { fontSize: 11, color: CV.mute, breakLine: !last });
// soc frame label
box(s, 0.4, 1.2, 9.2, 4.0, null, "3A3D42", 1);
txt(s, "soc_top", 0.5, 1.24, 1.5, 0.25, { fontSize: 10, bold: true, color: CV.mute });
// right column
cbox(7.2, 0.2, 2.25, 0.62, CV.green, [B("GPT model"), L("C program", true)]);
cbox(7.2, 1.4, 2.25, 0.62, CV.teal, [B("ITCM"), L("instruction memory", true)]);
cbox(7.2, 2.3, 2.25, 0.8, CV.red, [B("PicoRV32"), L("RISC-V CPU", true)], { valign: "middle" });
cbox(7.2, 4.5, 2.25, 0.6, CV.gray, [B("MMIO"), L("UART · halt · cycles", true)]);
// DTCM
cbox(3.25, 1.4, 2.7, 0.72, CV.teal, [B("DTCM"), L("data memory", true)]);
// coprocessor
box(s, 0.6, 2.5, 6.15, 2.6, null, CV.purple, 1.5);
s.addShape(pres.shapes.RECTANGLE, { x: 0.6, y: 2.36, w: 2.55, h: 0.28, fill: { color: CV.purple }, line: { type: "none" } });
txt(s, "xtc_coproc · our coprocessor", 0.68, 2.37, 2.45, 0.26, { fontSize: 11, bold: true, color: "FFFFFF", valign: "middle" });
cbox(0.75, 2.75, 5.85, 0.5, CV.purple, [T("Decoder", { bold: true, fontSize: 15, color: CV.text })], { valign: "middle" });
cbox(0.75, 3.38, 1.85, 0.75, CV.orange, [B("Control unit"), L("FSM", true)]);
cbox(0.75, 4.3, 1.85, 0.75, CV.green, [B("Vector registers"), L("16 × 128 bit", true)]);
cbox(4.0, 3.38, 2.6, 1.67, CV.yellow, [B("Vector ALU"), L("XMAC4 · XRQ"), L("XADD.B · XMAX"), L("XSUM · XEXP"), L("XRCP · XISQRT", true)]);
// arrows
arrow(s, 8.32, 0.82, 0, 0.58, CV.mute);
txt(s, "compiled", 8.4, 0.98, 1.0, 0.25, { fontSize: 9.5, color: CV.mute, italic: true });
arrow(s, 8.32, 2.02, 0, 0.28, CV.mute);
txt(s, "fetch", 8.4, 2.03, 0.6, 0.22, { fontSize: 9.5, color: CV.mute, italic: true });
arrow(s, 5.95, 1.85, 1.25, 0.65, CV.teal, true);
txt(s, "port A", 6.2, 1.62, 1.0, 0.22, { fontSize: 10, bold: true, color: CV.teal });
arrow(s, 4.6, 2.12, 0, 0.63, CV.teal, true);
txt(s, "port B", 3.55, 2.32, 0.95, 0.22, { fontSize: 10, bold: true, color: CV.teal, align: "right" });
arrow(s, 7.2, 3.0, -0.6, 0.6, CV.orange, true);
txt(s, [T("PCPI", { bold: true, fontSize: 14, color: CV.orange, breakLine: true }), T("valid · ready · wait", { fontSize: 10.5, color: CV.text })], 7.32, 3.35, 2.05, 0.7);
arrow(s, 2.6, 4.68, 1.4, -0.3, CV.green, true);
arrow(s, 2.6, 3.75, 1.4, 0, CV.orange);
arrow(s, 1.67, 3.25, 0, 0.13, CV.mute);
arrow(s, 9.15, 3.1, 0, 1.4, CV.mute, true);
s.addNotes("Read it as a flow: the C program is compiled into ITCM; the CPU fetches and runs it. When it meets one of our instructions it raises pcpi_valid. Our decoder checks it, the FSM schedules it, the ALU computes on the vector registers, and we answer with pcpi_ready. We also have our own 128-bit port into data memory.");

// ============================================================ 4 decoder
s = pres.addSlide({ masterName: "Content", sectionTitle: "Architecture" });
s.addText("Decoder: from 32 bits to one of 12 instructions", { placeholder: "title" });
sub(s, "Every Xtc instruction is a standard RISC-V R-type word. Pulling out the fields is just wiring; only three checks need gates.");
const fields = [["funct7", "31:25", 2.1, C.accent3], ["rs2", "24:20", 1.4, C.accent3], ["rs1", "19:15", 1.4, C.accent3],
  ["funct3", "14:12", 1.0, C.accent1], ["rd", "11:7", 1.4, C.accent3], ["opcode", "6:0", 1.6, C.accent2]];
let fx = M;
fields.forEach(([n, bits, w, col]) => {
  s.addShape(pres.shapes.RECTANGLE, { x: fx, y: 1.4, w: w - 0.04, h: 0.5, fill: { color: col }, line: { type: "none" } });
  txt(s, n, fx, 1.4, w - 0.04, 0.5, { fontSize: 13, bold: true, color: C.background1, align: "center", valign: "middle" });
  txt(s, "bits " + bits, fx, 1.93, w - 0.04, 0.22, { fontSize: 9, color: C.text2, align: "center" });
  fx += w;
});
const th = (t) => ({ text: t, options: { bold: true, color: HEX.lt1, fill: { color: HEX.dk2 }, fontSize: 10.5 } });
const td = (t, o = {}) => ({ text: t, options: Object.assign({ fontSize: 10.5, color: HEX.dk2 }, o) });
s.addTable([
  [th("funct3"), th("CUSTOM-0  (0x0B) · writes a vector"), th("CUSTOM-1  (0x2B) · writes a scalar")],
  [td("000"), td("XLD  vector load"), td("XST  vector store")],
  [td("001"), td("XBC.W  broadcast word"), td("XMV.X  word → scalar")],
  [td("010"), td("XMAC4  4 dot products"), td("XMAX  max of 16 bytes")],
  [td("011"), td("XADD.B  saturating add"), td("XSUM  sum of 16 bytes")],
  [td("100"), td("XRQ  requantize int32 → int8"), td("XRCP  reciprocal")],
  [td("101"), td("XEXP  exp lookup"), td("XISQRT  square root")],
  [td("110 / 111"), td("reserved → trap", { color: HEX.accent5 }), td("reserved → trap", { color: HEX.accent5 })],
], { x: M, y: 2.35, w: 5.6, colW: [0.9, 2.35, 2.35], rowH: 0.3, fontFace: "Calibri",
  border: { type: "solid", color: "D5DAE0", pt: 0.75 }, valign: "middle" });
box(s, 6.4, 2.35, 3.05, 2.65, C.background2);
txt(s, [T("The three checks", { bold: true, fontSize: 13, color: C.text1, breakLine: true }),
  T("1. Opcode = 0x0B or 0x2B?  (two comparators)", { fontSize: 11, color: C.text2, breakLine: true }),
  T("2. funct3 → which instruction  (3-to-8 decoder)", { fontSize: 11, color: C.text2, breakLine: true }),
  T("3. Must-be-zero fields really zero?  (rules R1–R28)", { fontSize: 11, color: C.text2, breakLine: true }),
  T(" ", { fontSize: 6, breakLine: true }),
  T("A MUL and a reserved encoding are handled the same way: we never answer, so the CPU traps after 16 cycles. No trap logic needed.", { fontSize: 11, color: C.accent2 })],
  6.6, 2.48, 2.7, 2.45, { paraSpaceAfter: 4 });
s.addNotes("Vector registers are named by numbers in the instruction; scalar values arrive as values on pcpi_rs1/rs2. The source vector vs lives in funct7 so rs1/rs2 stay free for scalars. Phase 2 adds CUSTOM-2 and CUSTOM-3 for our own instructions.");

// ============================================================ 5 FSM
s = pres.addSlide({ masterName: "Content", sectionTitle: "Architecture" });
s.addText("Control unit: one state machine for every instruction", { placeholder: "title" });
sub(s, "A Moore FSM: every output to the CPU comes from a flip-flop, so no long path runs back into the CPU.");
function state(x, y, name, col) {
  s.addShape(pres.shapes.OVAL, { x, y, w: 1.05, h: 0.62, fill: { color: col }, line: { type: "none" } });
  txt(s, name, x, y, 1.05, 0.62, { fontSize: 12, bold: true, color: C.background1, align: "center", valign: "middle" });
}
state(0.6, 2.85, "IDLE", C.text2);
state(4.3, 2.85, "RESP", C.accent2);
[["MEM", 1.35], ["EXEC", 2.0], ["ITER", 3.95], ["ENG", 4.6]].forEach(([n, y], i) => {
  const yy = i < 2 ? y : y - 0.05;
  state(2.45, i < 2 ? 1.3 + i * 0.75 : 3.7 + (i - 2) * 0.75, n, C.accent1);
});
// arrows idle -> states -> resp
[[1.3, 1.61], [2.05, 1.61]].forEach(() => {});
arrow(s, 1.65, 3.0, 0.8, -1.4, HEX.accent3);
arrow(s, 1.65, 3.05, 0.8, -0.7, HEX.accent3);
arrow(s, 1.65, 3.3, 0.8, 0.7, HEX.accent3);
arrow(s, 1.65, 3.35, 0.8, 1.4, HEX.accent3);
arrow(s, 1.65, 3.16, 2.65, 0, HEX.accent3);
arrow(s, 3.5, 1.6, 0.85, 1.35, HEX.accent3);
arrow(s, 3.5, 2.35, 0.85, 0.65, HEX.accent3);
arrow(s, 3.5, 4.0, 0.85, -0.7, HEX.accent3);
arrow(s, 3.5, 4.75, 0.85, -1.4, HEX.accent3);
txt(s, "1-cycle ops", 2.2, 2.92, 1.5, 0.22, { fontSize: 9, color: C.text2, align: "center", italic: true });
s.addShape(pres.shapes.LINE, { x: 1.12, y: 3.5, w: 0, h: 1.65, line: { color: HEX.accent2, width: 1.25, dashType: "dash" } });
s.addShape(pres.shapes.LINE, { x: 1.12, y: 5.15, w: 3.7, h: 0, line: { color: HEX.accent2, width: 1.25, dashType: "dash" } });
s.addShape(pres.shapes.LINE, { x: 4.82, y: 3.5, w: 0, h: 1.65, line: { color: HEX.accent2, width: 1.25, dashType: "dash", beginArrowType: "triangle" } });
txt(s, "ready for exactly one cycle, then back to IDLE", 1.3, 5.18, 3.4, 0.22, { fontSize: 9, color: C.accent2, italic: true });
s.addTable([
  [th("State"), th("Used by"), th("Why"), th("wait")],
  [td("IDLE", { bold: true }), td("all"), td("accept: valid + legal"), td("–")],
  [td("MEM", { bold: true }), td("XLD"), td("memory answers 1 cycle late"), td("–")],
  [td("EXEC", { bold: true }), td("XMAC4, XRQ, XPROB"), td("pipelined, 4 steps"), td("1")],
  [td("ITER", { bold: true }), td("XRCP, XISQRT"), td("1 result bit per cycle"), td("1")],
  [td("ENG", { bold: true }), td("XE.GO"), td("whole matrix × vector"), td("1")],
  [td("RESP", { bold: true }), td("all"), td("ready, result, trace"), td("–")],
], { x: 5.45, y: 1.35, w: 4.0, colW: [0.65, 1.3, 1.5, 0.55], rowH: 0.3, fontSize: 9.5, fontFace: "Calibri",
  border: { type: "solid", color: "D5DAE0", pt: 0.75 }, valign: "middle" });
box(s, 5.45, 4.35, 4.0, 0.75, C.background2);
txt(s, [T("Why RESP is its own state: ", { bold: true, color: C.text1 }),
  T("valid is still high in the ready cycle. RESP ignores it, so the same instruction is never started twice.", { color: C.text2 })],
  5.6, 4.38, 3.75, 0.7, { fontSize: 10.5, valign: "middle" });
s.addNotes("Every path ends in RESP. pcpi_wait is high in EXEC, ITER and ENG so the CPU's 16-cycle timeout never fires for a legal instruction, and it is never raised for a reserved one.");

// ============================================================ 6 datapath
s = pres.addSlide({ masterName: "Content", sectionTitle: "Architecture" });
s.addText("Datapath: registers, lanes and memory", { placeholder: "title" });
sub(s, "One vector register holds exactly one 16-byte memory row, so loads, maths and stores line up.");
// register bar
txt(s, "One vector register (128 bit)", M, 1.4, 5, 0.25, { fontSize: 11, bold: true, color: C.text1 });
for (let i = 0; i < 16; i++) {
  s.addShape(pres.shapes.RECTANGLE, { x: M + i * 0.27, y: 1.72, w: 0.25, h: 0.36, fill: { color: Math.floor(i / 4) % 2 ? HEX.lt2 : "DDE6EA" }, line: { color: HEX.accent3, width: 0.5 } });
  txt(s, "b" + i, M + i * 0.27, 1.72, 0.25, 0.36, { fontSize: 7, color: C.text2, align: "center", valign: "middle" });
}
for (let k = 0; k < 4; k++) {
  s.addShape(pres.shapes.RECTANGLE, { x: M + k * 1.08, y: 2.14, w: 1.06, h: 0.3, fill: { color: HEX.accent2 }, line: { type: "none" } });
  txt(s, "w" + k + " (int32)", M + k * 1.08, 2.14, 1.06, 0.3, { fontSize: 9, color: C.background1, align: "center", valign: "middle" });
}
txt(s, "16 signed int8 lanes (.b) or 4 int32 lanes (.w): the same bits, two views.", M, 2.5, 4.4, 0.3, { fontSize: 10, color: C.text2, italic: true });
// register file facts
box(s, M, 2.95, 4.3, 2.1, C.background2);
txt(s, [T("Register file: 16 × 128 bit, in flip-flops", { bold: true, fontSize: 12, color: C.text1, breakLine: true }),
  T("Read ports are 16:1 multiplexers: vs1, vs2, vs, vd (XMAC4 also reads the accumulator).", { bullet: true, fontSize: 11, color: C.text2, breakLine: true }),
  T("One write port: a 4-to-16 decoder picks the register; data comes from a maths unit, the DTCM, or a multi-cycle result.", { bullet: true, fontSize: 11, color: C.text2, breakLine: true }),
  T("No reset on data flops: software always writes before it reads (saves area).", { bullet: true, fontSize: 11, color: C.text2 })],
  M + 0.18, 3.05, 3.95, 1.95, { paraSpaceAfter: 4 });
// memory port side
txt(s, "Our 128-bit port into DTCM", 5.35, 1.4, 4.1, 0.25, { fontSize: 11, bold: true, color: C.text1 });
const memsteps = [
  ["XLD", "cycle 0: send address (rs1 + rs2, low 4 bits cleared)\ncycle 1: row arrives → write vd (MEM state)"],
  ["XST", "cycle 0: send address + data + write enable;\nthe row is stored before we say ready"],
];
memsteps.forEach(([n, d], i) => {
  const y = 1.75 + i * 1.05;
  box(s, 5.35, y, 4.1, 0.9, C.background2);
  txt(s, n, 5.5, y, 0.8, 0.9, { fontSize: 16, bold: true, color: C.accent1, valign: "middle" });
  txt(s, d, 6.3, y + 0.08, 3.05, 0.75, { fontSize: 10.5, color: C.text2, valign: "middle" });
});
box(s, 5.35, 3.95, 4.1, 1.1, C.text1);
txt(s, [T("Ordering rule (test 4): ", { bold: true, color: C.accent1 }),
  T("an XST must be visible to the next CPU load, and a CPU store to the next XLD. Because our store finishes before ready, and the CPU waits for ready, the order always holds.", { color: C.background1 })],
  5.5, 4.02, 3.85, 0.98, { fontSize: 10.5, valign: "middle" });
s.addNotes("The DTCM is dual-ported: the CPU has port A (32-bit), we have port B (128-bit). Memory is synchronous, which is why XLD needs the extra MEM state.");

// ============================================================ 7 maths units
s = pres.addSlide({ masterName: "Content", sectionTitle: "Architecture" });
s.addText("The maths units", { placeholder: "title" });
sub(s, "Six are pure gates (answer in the same cycle); two are small loops that make one result bit per clock.");
s.addTable([
  [th("Unit"), th("What it computes"), th("Hardware inside"), th("Cycles")],
  [td("XMAC4", { bold: true }), td("4 dot products of 16 int8 pairs, added to 4 int32 accumulators"), td("16 multipliers + adder tree, 4 steps (pipelined)"), td("~7")],
  [td("XRQ", { bold: true }), td("int32 → int8: sat8((x·M + round) >> S), optional ReLU"), td("32×32 multiplier, 65-bit add, shifter, clamp"), td("~8")],
  [td("XADD.B", { bold: true }), td("16 saturating int8 adds (residual connection)"), td("16 nine-bit adders + clamps"), td("2")],
  [td("XMAX", { bold: true }), td("largest of 16 bytes and a scalar (softmax step 1)"), td("comparator tree, 5 levels"), td("2")],
  [td("XEXP", { bold: true }), td("exp(−(max − s)/16) for 16 lanes (softmax step 2)"), td("33-bit subtract, clamp, 256-entry table"), td("2")],
  [td("XSUM", { bold: true }), td("scalar + sum of 16 unsigned bytes"), td("adder tree, 4 levels"), td("2")],
  [td("XRCP", { bold: true }), td("⌊2³¹ / x⌋ (softmax, RMSNorm)"), td("binary long division, 1 bit per cycle"), td("~34")],
  [td("XISQRT", { bold: true }), td("⌊√x⌋ (RMSNorm)"), td("digit-by-digit square root"), td("~18")],
], { x: M, y: 1.35, w: W - 2 * M, colW: [0.9, 3.85, 3.25, 0.9], rowH: 0.38, fontFace: "Calibri",
  border: { type: "solid", color: "D5DAE0", pt: 0.75 }, valign: "middle" });
s.addNotes("XRCP and XISQRT take more than 16 cycles, so they hold pcpi_wait. XRQ uses 65 bits because x times M plus the rounding term can reach 2^63.");

// ============================================================ 8 how we built it
pres.addSection({ title: "Building" });
s = pres.addSlide({ masterName: "Content", sectionTitle: "Building" });
s.addText("How we built and checked it", { placeholder: "title" });
sub(s, "Six small steps, each one tested before the next. The unit tests tell us which instruction groups pass.");
const build = [["1", "Decoder, FSM, registers, XBC.W, XMV.X"], ["2", "XLD / XST and the memory state"],
  ["3", "XADD.B, XMAX, XSUM, XEXP"], ["4", "XMAC4"], ["5", "XRQ"], ["6", "XRCP, XISQRT (wait)"]];
build.forEach(([n, t], i) => {
  const y = 1.4 + i * 0.6;
  s.addShape(pres.shapes.OVAL, { x: M, y, w: 0.42, h: 0.42, fill: { color: i === 5 ? C.accent2 : C.accent1 }, line: { type: "none" } });
  txt(s, n, M, y, 0.42, 0.42, { fontSize: 13, bold: true, color: C.background1, align: "center", valign: "middle" });
  txt(s, t, M + 0.6, y, 3.6, 0.42, { fontSize: 12.5, color: C.text1, valign: "middle" });
});
const st = [["5 / 5", "kit tests"], ["28 / 28", "reserved encodings trap"], ["16 / 16", "our own extra prompts"]];
st.forEach(([b, l], i) => {
  const x = 4.95 + i * 1.5;
  box(s, x, 1.4, 1.38, 1.25, C.background2);
  txt(s, b, x, 1.5, 1.38, 0.6, { fontSize: 22, bold: true, color: i === 0 ? C.accent1 : C.text1, align: "center" });
  txt(s, l, x + 0.08, 2.1, 1.22, 0.5, { fontSize: 10, color: C.text2, align: "center" });
});
box(s, 4.95, 2.85, 4.5, 2.2, C.text1);
txt(s, [T("How we test", { bold: true, fontSize: 13, color: C.accent1, breakLine: true }),
  T("Kit tests: every instruction group, one attention head, the full model, load/store ordering, reserved encodings.", { bullet: true, breakLine: true }),
  T("Hidden prompts are scored too, so we generate our own prompts of different lengths and compare with ref/model_int.py.", { bullet: true, breakLine: true }),
  T("Every optimization can be switched off (XTC_NO_OPT1 … OPT4) and the design must still pass.", { bullet: true })],
  5.12, 2.95, 4.2, 2.0, { fontSize: 11, color: C.background1, paraSpaceAfter: 4 });
s.addNotes("make trace compares our chip with an instruction-set simulator and shows the first wrong instruction; we used it when a test failed. Full model output: 15.9 million cycles, exact text.");

// ============================================================ 9 measure
pres.addSection({ title: "Speed" });
s = pres.addSlide({ masterName: "Content", sectionTitle: "Speed" });
s.addText("We measured before optimizing", { placeholder: "title" });
sub(s, "make run shows cycles per kernel; make synth shows the clock period. T = cycles × period.");
s.addChart(pres.charts.BAR, [{ name: "Share of cycles", labels: ["matrix × vector", "softmax", "prefill", "attention", "other"], values: [53.6, 17.7, 17.6, 6.4, 4.7] }], {
  x: M, y: 1.3, w: 5.2, h: 3.8, barDir: "bar", catAxisOrientation: "maxMin",
  chartColors: [HEX.accent1], showValue: true, dataLabelPosition: "outEnd", dataLabelFormatCode: "0\"%\"",
  dataLabelColor: HEX.dk2, dataLabelFontSize: 11, dataLabelFontFace: "+mn-lt",
  catAxisLabelColor: HEX.dk2, catAxisLabelFontSize: 12, catAxisLabelFontFace: "+mn-lt",
  valAxisHidden: true, valGridLine: { style: "none" }, catGridLine: { style: "none" },
  showLegend: false, showTitle: true, title: "Phase 1: where the 15.9 M cycles go", titleFontSize: 12,
  titleColor: HEX.dk2, titleFontFace: "+mn-lt", barGapWidthPct: 60 });
box(s, 6.0, 1.35, 3.45, 3.7, C.background2);
txt(s, [T("15.9 M", { fontSize: 32, bold: true, color: C.text1, breakLine: true }),
  T("cycles for the public run", { fontSize: 11, color: C.text2, breakLine: true }),
  T(" ", { fontSize: 6, breakLine: true }),
  T("49.6 ns", { fontSize: 32, bold: true, color: C.accent5, breakLine: true }),
  T("clock period (the CPU on its own: 17.2 ns)", { fontSize: 11, color: C.text2, breakLine: true }),
  T(" ", { fontSize: 6, breakLine: true }),
  T("T ≈ 790 ms", { fontSize: 20, bold: true, color: C.text1, breakLine: true }),
  T("slower than the kit's 443 ms baseline: 0 speed points", { fontSize: 11, color: C.text2 })],
  6.2, 1.5, 3.1, 3.45);
s.addNotes("Two separate problems: too many cycles (the CPU spends them in matrix-vector loops) and a slow clock (one long path in our coprocessor).");

// ============================================================ 9b overview
s = pres.addSlide({ masterName: "Content", sectionTitle: "Speed" });
s.addText("The four optimizations we made", { placeholder: "title" });
sub(s, "Two attack the clock period, two attack the cycle count. Each one can be switched off to measure it.");
const opts = [
  ["1", "Pipelined XMAC4 and XRQ", "clock", "long multiply paths split into short stages"],
  ["2", "Matrix-vector instructions", "cycles", "the hardware runs the whole inner loop: 16 bytes per cycle"],
  ["3", "Softmax instructions", "cycles", "a 64-step scalar loop becomes 16-lane vector steps"],
  ["4", "Fanout buffering + trees", "clock", "buffer one huge-fanout wire; compare and add in trees"],
];
opts.forEach(([n, t, kind, d], i) => {
  const y = 1.4 + i * 0.9;
  box(s, M, y, W - 2 * M, 0.78, C.background2);
  s.addShape(pres.shapes.OVAL, { x: M + 0.18, y: y + 0.14, w: 0.5, h: 0.5, fill: { color: kind === "clock" ? C.accent1 : C.accent2 }, line: { type: "none" } });
  txt(s, n, M + 0.18, y + 0.14, 0.5, 0.5, { fontSize: 16, bold: true, color: C.background1, align: "center", valign: "middle" });
  txt(s, t, M + 0.9, y, 3.3, 0.78, { fontSize: 15, bold: true, color: C.text1, valign: "middle" });
  txt(s, kind === "clock" ? "faster clock" : "fewer cycles", M + 4.2, y, 1.3, 0.78, { fontSize: 11, bold: true, color: kind === "clock" ? C.accent1 : C.accent2, valign: "middle" });
  txt(s, d, M + 5.5, y, 3.3, 0.78, { fontSize: 11.5, color: C.text2, valign: "middle" });
});
s.addNotes("We number them 1 to 4; switches XTC_NO_OPT1 to XTC_NO_OPT4. Next two slides explain each.");

// ============================================================ 10 clock
s = pres.addSlide({ masterName: "Content", sectionTitle: "Speed" });
s.addText("Fixing the clock: what we expected vs what we found", { placeholder: "title" });
sub(s, "The slowest path anywhere in the chip sets the clock for every instruction.");
const fx3 = [
  ["1 · Pipelining", "We expected XMAC4 to be the problem: 64 multiplies, adder trees and the accumulate in one cycle. We split it into stages with registers between them.", "16 multipliers, ~7 cycles, short path"],
  ["4a · Trees", "XMAX and XSUM compared or added 16 values one after another. In pairs it's 5 levels instead of 16, like carry look-ahead vs ripple carry.", "depth O(log n) instead of O(n)"],
  ["4b · Fanout buffers", "What we found: one instruction bit drove ~1,500 multiplexer inputs. That wire alone took ~26 ns. The kit's synthesis never buffers flip-flop outputs, so one gate lets it build a buffer tree.", "the biggest single fix"],
];
fx3.forEach(([t, d, f], i) => {
  const x = M + i * 3.0;
  box(s, x, 1.35, 2.8, 2.3, C.background2);
  pad(s, x + 0.2, 1.55, 0.16);
  txt(s, t, x + 0.45, 1.46, 2.25, 0.35, { fontSize: 14, bold: true, color: C.text1 });
  txt(s, d, x + 0.2, 1.88, 2.45, 1.7, { fontSize: 11, color: C.text2 });
  txt(s, f, x + 0.2, 3.2, 2.45, 0.35, { fontSize: 11, bold: true, color: C.accent2 });
});
txt(s, [T("49.6 ns  →  17.2 ns", { bold: true, color: C.accent1 }), T("   clock period, measured with make synth; now the CPU's own speed sets it", { color: C.text2, fontSize: 13 })],
  M, 3.95, 8.9, 0.5, { fontSize: 20 });
s.addNotes("Each fix has a switch: XTC_NO_OPT1 and XTC_NO_OPT4. Turning off optimization 4 puts the clock back above 50 ns, which is how we proved where the time went.");

// ============================================================ 11 custom instructions
s = pres.addSlide({ masterName: "Content", sectionTitle: "Speed" });
s.addText("Custom instructions: let the hardware run the loop", { placeholder: "title" });
sub(s, "The CPU (~6 cycles per instruction) was too slow to feed our multipliers, so we added our own instructions.");
txt(s, [T("2 · Matrix-vector instructions  ", { bold: true, fontSize: 14, color: C.text1 }), T("XE.CFG · XE.Q · XE.GO", { bold: true, fontSize: 11, color: C.accent2 })], M, 1.38, 6, 0.32);
const pipe = ["address counter", "read 16 bytes", "16 multiply", "adder tree", "accumulate", "requantize", "write int8"];
pipe.forEach((p, i) => {
  const x = M + i * 1.29;
  box(s, x, 1.8, 1.17, 0.55, i === 0 ? C.accent1 : C.background2);
  txt(s, p, x, 1.8, 1.17, 0.55, { fontSize: 10, bold: true, color: i === 0 ? C.background1 : C.text1, align: "center", valign: "middle" });
  if (i < pipe.length - 1) arrow(s, x + 1.17, 2.075, 0.12, 0, HEX.accent3);
});
txt(s, "One XE.GO computes a whole matrix × vector. Every clock, the hardware reads the next weight row from DTCM and pushes it down this pipeline. The CPU just waits on pcpi_wait.",
  M, 2.45, 8.9, 0.5, { fontSize: 11.5, color: C.text2 });
box(s, M, 3.1, 4.35, 1.55, C.background2);
txt(s, [T("3 · Softmax instructions  ", { bold: true, fontSize: 14, color: C.text1 }), T("XEXPM · XPROB", { bold: true, fontSize: 11, color: C.accent2, breakLine: true }),
  T("Exp lookup and the probability formula on 16 lanes at once, replacing a scalar C loop over 64 positions.", { fontSize: 11, color: C.text2, breakLine: true }),
  T("softmax: 2.8 M → 0.1 M cycles", { fontSize: 12, bold: true, color: C.accent1 })], M + 0.2, 3.2, 3.95, 1.8, { paraSpaceAfter: 6 });
box(s, 5.1, 3.1, 4.35, 1.55, C.text1);
txt(s, [T("Firmware changed too", { bold: true, fontSize: 14, color: C.accent1, breakLine: true }),
  T("xe.h emits the new instructions from C (.insn)", { bullet: true, breakLine: true }),
  T("matvec, attention and argmax: one instruction each", { bullet: true, breakLine: true }),
  T("V written straight into the transposed cache", { bullet: true, breakLine: true }),
  T("64×64 layer: ~4,000 → ~260 cycles", { bold: true, color: C.accent1 })],
  5.3, 3.2, 3.95, 1.8, { fontSize: 11, color: C.background1, paraSpaceAfter: 3 });
s.addNotes("Hardware and firmware were designed together. It is limited by the memory port: 16 bytes, so 16 multiply-accumulates, per cycle. Total: 15.9 million to 1.35 million cycles.");

// ============================================================ 12 result
s = pres.addSlide({ masterName: "Content", sectionTitle: "Speed" });
s.addText("Result", { placeholder: "title" });
s.addChart(pres.charts.BAR, [{ name: "T (ms)", labels: ["Phase 1", "Kit baseline (T0)", "+ optimizations 2, 3", "+ optimizations 1, 4"], values: [790, 443, 73, 23] }], {
  x: M, y: 1.0, w: 5.6, h: 4.05, barDir: "col",
  chartColors: [HEX.accent3, HEX.dk2, HEX.accent2, HEX.accent1], invertedColors: [HEX.accent3, HEX.dk2, HEX.accent2, HEX.accent1],
  showValue: true, dataLabelPosition: "outEnd", dataLabelFormatCode: "0\" ms\"",
  dataLabelColor: HEX.dk2, dataLabelFontSize: 11, dataLabelFontFace: "+mn-lt",
  catAxisLabelColor: HEX.dk2, catAxisLabelFontSize: 11, catAxisLabelFontFace: "+mn-lt",
  valAxisHidden: true, valGridLine: { style: "none" }, catGridLine: { style: "none" },
  showLegend: false, showTitle: true, title: "Time for the public run, T = cycles × clock period (lower is better)",
  titleFontSize: 12, titleColor: HEX.dk2, titleFontFace: "+mn-lt", barGapWidthPct: 55 });
box(s, 6.45, 1.1, 3.0, 3.95, C.text1);
txt(s, [T("~34×", { fontSize: 44, bold: true, color: C.accent1, breakLine: true }),
  T("faster than our Phase 1 design", { fontSize: 12, color: C.accent3, breakLine: true }),
  T(" ", { fontSize: 8, breakLine: true }),
  T("1.35 M cycles × 17.2 ns", { fontSize: 14, bold: true, color: C.background1, breakLine: true }),
  T("≈ 23 ms  ·  ≈ 39.4 / 40 points", { fontSize: 14, color: C.background1, breakLine: true }),
  T(" ", { fontSize: 8, breakLine: true }),
  T("Cycles: 15.9 M → 1.35 M", { fontSize: 12, color: C.background1, breakLine: true }),
  T("Clock: 49.6 → 17.2 ns", { fontSize: 12, color: C.background1, breakLine: true }),
  T("Area: 0.65 mm² (cap 1.06)", { fontSize: 12, color: C.background1, breakLine: true }),
  T(" ", { fontSize: 8, breakLine: true }),
  T("Same output on every prompt we tried", { fontSize: 11, color: C.accent3 })],
  6.7, 1.25, 2.6, 3.7);
s.addNotes("Cycles and clock multiply: custom instructions cut cycles 12x, the clock fixes cut the period 3x. Every feature can be switched off and the design still passes all tests.");

// ============================================================ 13 end
pres.addSection({ title: "End" });
s = pres.addSlide({ masterName: "Dark", sectionTitle: "End" });
txt(s, "What we learned", M, 0.55, 4.3, 0.6, { fontSize: 26, bold: true, color: C.background1 });
txt(s, [T("Measure first: the profile and the timing report pointed somewhere we didn't expect.", { bullet: true, breakLine: true }),
  T("Fewest cycles isn't fastest: T = cycles × clock period.", { bullet: true, breakLine: true }),
  T("Hardware and software are one design: our instructions only help because the firmware uses them.", { bullet: true, breakLine: true }),
  T("Check every step against the golden model, not just the public prompt.", { bullet: true })],
  M, 1.3, 4.2, 3.0, { fontSize: 13, color: C.accent3, paraSpaceAfter: 8 });
txt(s, "Next", 5.3, 0.55, 4, 0.6, { fontSize: 26, bold: true, color: C.background1 });
txt(s, [T("Same buffer fix inside the CPU's register file: 17.2 → ~10 ns", { bullet: true, breakLine: true }),
  T("Skip zeroing 24 KB of buffers at start-up: −120 k cycles", { bullet: true, breakLine: true }),
  T("Fuse a whole token step into fewer instructions: about half the cycles", { bullet: true })],
  5.3, 1.3, 4.15, 3.0, { fontSize: 13, color: C.accent3, paraSpaceAfter: 8 });
txt(s, "Thank you. Questions?", M, 4.55, 6, 0.5, { fontSize: 18, bold: true, color: C.accent1 });
s.addNotes("Live demo: a judge can type any prompt; we run it on our design and compare with ref/model_int.py.");

(async () => {
  const out = process.env.OUT || "deck.pptx";
  await pres.writeFile({ fileName: out });
  await applyTheme(out, THEME);
  console.log("wrote", out);
})();
