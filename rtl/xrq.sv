// XRQ / XRQ.R: requantize 4 int32 lanes to int8.  (combinational)
//   M = s32(m), S = sh (0..63), rnd = (S > 0) ? 2^(S-1) : 0
//   for i = 0..3:
//     y = (v.w[i] * M + rnd) >>> S          arithmetic shift = floor division by 2^S
//     y = sat8(y);  if relu: y = max(y, 0)
//     out.b[4k + i] = y
//   every other byte of out = old (the previous value of vd)
//
// Why 65 bits: x * M is at most 2^62 (x = M = -2^31), and adding rnd = 2^62 (S = 63) gives
// 2^63, which overflows a signed 64-bit number. A 65-bit signed intermediate is exact.
// Hardware: 4 x (32x32 signed multiplier + 65-bit adder + barrel shifter + saturate).
module xrq (
  input  wire [127:0] v,       // v[vs]: four int32 lanes
  input  wire [127:0] old,     // v[vd]: bytes outside 4k..4k+3 are kept
  input  wire [31:0]  m,       // x[rs1]: multiplier, signed
  input  wire [5:0]   sh,      // x[rs2] & 63: shift
  input  wire [1:0]   k,       // which 4-byte group of vd to write
  input  wire         relu,    // .R flag
  output reg  [127:0] out
);
  integer i;
  reg signed [64:0] p, rnd, y;
  reg        [7:0]  b;
  reg        [31:0] four;      // the 4 result bytes

  always @(*) begin
    rnd = (sh == 6'd0) ? 65'sd0 : (65'sd1 <<< (sh - 6'd1));
    for (i = 0; i < 4; i = i + 1) begin
      p = $signed(v[32*i +: 32]) * $signed(m);     // 32x32 signed, extended to 65 bits
      y = (p + rnd) >>> sh;                        // round half up, then floor-shift
      if      (y >  65'sd127) b = 8'h7F;           // sat8
      else if (y < -65'sd128) b = 8'h80;
      else                    b = y[7:0];
      if (relu && b[7]) b = 8'h00;                 // ReLU after saturation
      four[8*i +: 8] = b;
    end
    out = old;
    out[32*k +: 32] = four;                        // only bytes 4k..4k+3 change
  end
endmodule
