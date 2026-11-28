// XMAX: out = max(s32(s), v.b[0..15]), signed
module xmax (
  input  wire [127:0] v,
  input  wire [31:0]  s,
  output wire [31:0]  out
);
`ifndef XTC_NO_OPT4
  // tree: 16 -> 8 -> 4 -> 2 -> 1, then vs s
  function [7:0] smax8;
    input [7:0] x, y;
    smax8 = ($signed(x) > $signed(y)) ? x : y;
  endfunction
  wire [7:0] l1 [0:7];
  wire [7:0] l2 [0:3];
  wire [7:0] l3 [0:1];
  genvar g;
  generate
    for (g = 0; g < 8; g = g + 1) begin : t1
      assign l1[g] = smax8(v[16*g +: 8], v[16*g+8 +: 8]);
    end
    for (g = 0; g < 4; g = g + 1) begin : t2
      assign l2[g] = smax8(l1[2*g], l1[2*g+1]);
    end
    for (g = 0; g < 2; g = g + 1) begin : t3
      assign l3[g] = smax8(l2[2*g], l2[2*g+1]);
    end
  endgenerate
  wire [7:0]  bmax = smax8(l3[0], l3[1]);
  wire [31:0] bext = {{24{bmax[7]}}, bmax};
  assign out = ($signed(bext) > $signed(s)) ? bext : s;
`else
  // chain of 16 compares
  integer i;
  reg signed [31:0] m, e;
  always @(*) begin
    m = s;
    for (i = 0; i < 16; i = i + 1) begin
      e = {{24{v[8*i+7]}}, v[8*i +: 8]};
      if (e > m) m = e;
    end
  end
  assign out = m;
`endif
endmodule
