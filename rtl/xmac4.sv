// XMAC4: 4-way int8 dot-product accumulate.  (combinational)
//   for j = 0..3:
//     dot_j    = sum over i = 0..15 of a.b[i] * w_j.b[i]     (signed int8 x int8)
//     out.w[j] = (acc.w[j] + dot_j) mod 2^32                  (int32, wraps)
//
// a = v[vs1] (16 inputs), w_j = v[vs2+j] (16 weights of output channel j), acc = v[vd].
// Hardware: 64 signed 8x8 multipliers, four 16-input adder trees, four 32-bit adders.
// This is the biggest and slowest block (the critical path in Phase 1). Each product
// is in [-16256, 16384] (16 bits signed); each dot fits in 19 bits; only the final
// accumulate wraps at 32 bits.
module xmac4 (
  input  wire [127:0] acc,
  input  wire [127:0] a,
  input  wire [127:0] w0,
  input  wire [127:0] w1,
  input  wire [127:0] w2,
  input  wire [127:0] w3,
  output reg  [127:0] out
);
  // one 16-lane dot product (signed bytes)
  function signed [31:0] dot16;
    input [127:0] x;
    input [127:0] y;
    integer i;
    reg signed [7:0]  xb, yb;
    reg signed [31:0] s;
    begin
      s = 32'sd0;
      for (i = 0; i < 16; i = i + 1) begin
        xb = x[8*i +: 8];
        yb = y[8*i +: 8];
        s  = s + xb * yb;          // both operands signed -> signed multiply
      end
      dot16 = s;
    end
  endfunction

  always @(*) begin
    out[ 31: 0] = acc[ 31: 0] + dot16(a, w0);   // + wraps mod 2^32 naturally
    out[ 63:32] = acc[ 63:32] + dot16(a, w1);
    out[ 95:64] = acc[ 95:64] + dot16(a, w2);
    out[127:96] = acc[127:96] + dot16(a, w3);
  end
endmodule
