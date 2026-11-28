/* verilator lint_off DECLFILENAME */
// Softmax helpers (feature SOFTMAX, CUSTOM-3 0x7B)
//   XEXPM vd, vs, rs1, rs2 : vd.b[i] = i < rs2 ? EXP_LUT[clamp(rs1 - vs.b[i])] : 0
//   XPROB vd, vs, rs1      : vd.b[i] = min(127, (u8(vs.b[i]) * rs1 + 2^23) >> 24), uint32 wrap
// xprob4 = 4 lanes; the shell runs it 4 times.
module xprob4 (
  input  wire [31:0] e,
  input  wire [31:0] r,
  output reg  [31:0] p
);
  integer i;
  reg [31:0] t;
  always @(*) begin
    for (i = 0; i < 4; i = i + 1) begin
      t = e[8*i +: 8] * r;
      t = t + 32'h0080_0000;
      t = t >> 24;
      p[8*i +: 8] = (t > 32'd127) ? 8'd127 : t[7:0];
    end
  end
endmodule
