// XADD.B: saturating int8 add, 16 lanes in parallel.  (combinational)
//   out.b[i] = sat8(a.b[i] + b.b[i])          127 + 1 = 127, -128 + -1 = -128
//
// Hardware: 16 independent 8-bit adders, each with a 9th bit to see overflow, then a
// 3-way MUX (sum / +127 / -128). No clock.
module xadd_b (
  input  wire [127:0] a,
  input  wire [127:0] b,
  output reg  [127:0] out
);
  integer i;
  reg signed [8:0] s;     // 9 bits: range of int8 + int8 is -256..254

  always @(*) begin
    for (i = 0; i < 16; i = i + 1) begin
      // sign-extend each byte to 9 bits, then add
      s = {a[8*i+7], a[8*i +: 8]} + {b[8*i+7], b[8*i +: 8]};
      if      (s >  9'sd127)  out[8*i +: 8] = 8'h7F;   // +127
      else if (s < -9'sd128)  out[8*i +: 8] = 8'h80;   // -128
      else                    out[8*i +: 8] = s[7:0];
    end
  end
endmodule
