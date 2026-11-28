// XMAX: out = max(s32(s), v.b[0..15]), signed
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
      e = {{24{v[8*i+7]}}, v[8*i +: 8]};
      if (e > m) m = e;
    end
    out = m;
  end
endmodule
