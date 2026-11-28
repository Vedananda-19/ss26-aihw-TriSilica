// XSUM: out = s + sum of u8(v.b[i]), mod 2^32
module xsum (
  input  wire [127:0] v,
  input  wire [31:0]  s,
  output wire [31:0]  out
);
`ifndef XTC_NO_OPT4
  // tree: 16 -> 8 -> 4 -> 2 -> 1
  wire [8:0]  l1 [0:7];
  wire [9:0]  l2 [0:3];
  wire [10:0] l3 [0:1];
  genvar g;
  generate
    for (g = 0; g < 8; g = g + 1) begin : t1
      assign l1[g] = {1'b0, v[16*g +: 8]} + {1'b0, v[16*g+8 +: 8]};
    end
    for (g = 0; g < 4; g = g + 1) begin : t2
      assign l2[g] = {1'b0, l1[2*g]} + {1'b0, l1[2*g+1]};
    end
    for (g = 0; g < 2; g = g + 1) begin : t3
      assign l3[g] = {1'b0, l2[2*g]} + {1'b0, l2[2*g+1]};
    end
  endgenerate
  wire [11:0] tot = {1'b0, l3[0]} + {1'b0, l3[1]};
  assign out = s + {20'd0, tot};
`else
  // chain of 16 adds
  integer i;
  reg [11:0] acc;
  always @(*) begin
    acc = 12'd0;
    for (i = 0; i < 16; i = i + 1)
      acc = acc + {4'd0, v[8*i +: 8]};
  end
  assign out = s + {20'd0, acc};
`endif
endmodule
