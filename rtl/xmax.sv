// XMAX: signed maximum of a 32-bit scalar and 16 signed bytes.  (combinational)
//   out = max(s32(s), v.b[0], ..., v.b[15])
//
// rs1 is compared as a FULL signed 32-bit value, so the result can be outside int8
// (s = 1000 gives 1000). Each byte is sign-extended to 32 bits before comparing.
// Hardware: a chain of 16 signed comparators + MUXes (a tree would be shorter; Phase 2).
module xmax (
  input  wire [127:0] v,
  input  wire [31:0]  s,
  output reg  [31:0]  out
);
  integer i;
  reg signed [31:0] m, e;

  always @(*) begin
    m = s;
    for (i = 0; i < 16; i = i + 1) begin
      e = {{24{v[8*i+7]}}, v[8*i +: 8]};   // sign-extend byte i
      if (e > m) m = e;
    end
    out = m;
  end
endmodule
