// XADD.B: out.b[i] = sat8(a.b[i] + b.b[i]), 16 lanes
module xadd_b (
  input  wire [127:0] a,
  input  wire [127:0] b,
  output reg  [127:0] out
);
  integer i;
  reg signed [8:0] s;
  always @(*) begin
    for (i = 0; i < 16; i = i + 1) begin
      s = {a[8*i+7], a[8*i +: 8]} + {b[8*i+7], b[8*i +: 8]};
      if      (s >  9'sd127)  out[8*i +: 8] = 8'h7F;
      else if (s < -9'sd128)  out[8*i +: 8] = 8'h80;
      else                    out[8*i +: 8] = s[7:0];
    end
  end
endmodule
