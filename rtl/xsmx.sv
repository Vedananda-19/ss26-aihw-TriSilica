/* verilator lint_off DECLFILENAME */
// Softmax probability instruction (optimization 3, CUSTOM-3 0x7B)
//   XPROB vd, vs, rs1      : vd.b[i] = min(127, (u8(vs.b[i]) * rs1 + 2^23) >> 24)
// xprob4 = 4 lanes; the shell runs it 4 times.
module xprob4 (
  input  wire [31:0] e,
  input  wire [31:0] r,
  output reg  [31:0] p
);
  integer i;
  reg [39:0] t;

  always @(*) begin
    for (i = 0; i < 4; i = i + 1) begin
      // 8-bit unsigned lane * 32-bit unsigned reciprocal -> up to 40 bits
      t = {32'd0, e[8*i +: 8]} * {8'd0, r};
      // Round-to-nearest-half-up (+2^23) before shifting right by 24
      t = t + 40'h00_0080_0000;
      t = t >> 24;
      // Clamp to signed 8-bit positive max (127)
      p[8*i +: 8] = (t > 40'd127) ? 8'd127 : t[7:0];
    end
  end
endmodule

