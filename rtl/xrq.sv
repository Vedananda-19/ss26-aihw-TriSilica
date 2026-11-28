// XRQ: out.b[4k+i] = sat8((v.w[i]*m + rnd) >>> sh), opt. ReLU; other bytes = old
// (single cycle, optimization 1 off). 65 bits: x*m + rnd can reach 2^63.
module xrq (
  input  wire [127:0] v,
  input  wire [127:0] old,
  input  wire [31:0]  m,
  input  wire [5:0]   sh,
  input  wire [1:0]   k,
  input  wire         relu,
  output reg  [127:0] out
);
  integer i;
  reg signed [64:0] p, rnd, y;
  reg        [7:0]  b;
  reg        [31:0] four;
  always @(*) begin
    rnd = (sh == 6'd0) ? 65'sd0 : (65'sd1 <<< (sh - 6'd1));
    for (i = 0; i < 4; i = i + 1) begin
      p = $signed(v[32*i +: 32]) * $signed(m);
      y = (p + rnd) >>> sh;
      if      (y >  65'sd127) b = 8'h7F;
      else if (y < -65'sd128) b = 8'h80;
      else                    b = y[7:0];
      if (relu && b[7]) b = 8'h00;
      four[8*i +: 8] = b;
    end
    out = old;
    out[32*k +: 32] = four;
  end
endmodule
