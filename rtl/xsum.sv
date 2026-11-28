// XSUM: scalar + sum of 16 UNSIGNED bytes, wraps mod 2^32.  (combinational)
//   out = (s + sum u8(v.b[i])) mod 2^32
//
// The bytes are XEXP outputs (0..255), so they are zero-extended, not sign-extended.
// The 16-byte sum fits in 12 bits (max 16*255 = 4080); the final add wraps at 32 bits.
// Hardware: an adder tree (16 inputs) + one 32-bit adder.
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
      acc = acc + {4'd0, v[8*i +: 8]};     // zero-extend: bytes are unsigned
    out = s + {20'd0, acc};
  end
endmodule
