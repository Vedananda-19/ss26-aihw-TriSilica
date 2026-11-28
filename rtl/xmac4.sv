// XMAC4: out.w[j] = acc.w[j] + dot16(a, w_j), j = 0..3 (single cycle, optimization 1 off)
module xmac4 (
  input  wire [127:0] acc,
  input  wire [127:0] a,
  input  wire [127:0] w0,
  input  wire [127:0] w1,
  input  wire [127:0] w2,
  input  wire [127:0] w3,
  output reg  [127:0] out
);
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
        s  = s + xb * yb;
      end
      dot16 = s;
    end
  endfunction
  always @(*) begin
    out[ 31: 0] = acc[ 31: 0] + dot16(a, w0);
    out[ 63:32] = acc[ 63:32] + dot16(a, w1);
    out[ 95:64] = acc[ 95:64] + dot16(a, w2);
    out[127:96] = acc[127:96] + dot16(a, w3);
  end
endmodule
