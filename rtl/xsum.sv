// XSUM: out = s + sum of u8(v.b[i]), mod 2^32
module xsum (
  input  wire [127:0] v,
  input  wire [31:0]  s,
  output reg  [31:0]  out
);
  integer i;
  reg [11:0] acc;
  always @(*) begin
    acc = 12'd0;
    for (i = 0; i < 16; i = i + 1)
      acc = acc + {4'd0, v[8*i +: 8]};
    out = s + {20'd0, acc};
  end
endmodule
