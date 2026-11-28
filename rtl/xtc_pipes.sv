/* verilator lint_off DECLFILENAME */
// Pipelined arithmetic (optimizations 1 and 2): fixed latency, a new input every cycle.

// 32x32 multiply, 2 cycles: four 17x17 partial products, then their sum
module mul32_pipe #(parameter SIGNED = 1) (
  input  wire        clk,
  input  wire [31:0] a,
  input  wire [31:0] b,
  output reg  [63:0] p
);
  wire signed [16:0] aH = SIGNED ? {a[31], a[31:16]} : {1'b0, a[31:16]};
  wire signed [16:0] bH = SIGNED ? {b[31], b[31:16]} : {1'b0, b[31:16]};
  wire signed [16:0] aL = {1'b0, a[15:0]};
  wire signed [16:0] bL = {1'b0, b[15:0]};

  reg signed [33:0] hh, hl, lh, ll;
  always @(posedge clk) begin
    hh <= aH * bH;
    hl <= aH * bL;
    lh <= aL * bH;
    ll <= aL * bL;
  end

  /* verilator lint_off UNUSEDSIGNAL */
  wire signed [65:0] sum = ({{32{hh[33]}}, hh} <<< 32)
                         + ({{32{hl[33]}}, hl} <<< 16)
                         + ({{32{lh[33]}}, lh} <<< 16)
                         +  {{32{ll[33]}}, ll};
  /* verilator lint_on UNUSEDSIGNAL */
  always @(posedge clk) p <= sum[63:0];
endmodule

// one XRQ lane, 3 cycles: sat8((x*M + rnd) >>> S), optional ReLU
// 65-bit intermediate: x*M + rnd can reach 2^63
module rq_pipe #(parameter TAGW = 9) (
  input  wire            clk,
  input  wire            rst_n,
  input  wire            in_v,
  input  wire [31:0]     x,
  input  wire [31:0]     m,
  input  wire [5:0]      s,
  input  wire            relu,
  input  wire [TAGW-1:0] tag,
  output reg             out_v,
  output reg  [7:0]      y,
  output reg  [TAGW-1:0] out_tag
);
  wire [63:0] p;
  mul32_pipe #(.SIGNED(1)) u_mul (.clk(clk), .a(x), .b(m), .p(p));

  // side signals follow the multiply
  reg [5:0] s1, s2;  reg r1, r2;  reg [TAGW-1:0] t1, t2;  reg v1, v2;
  always @(posedge clk) begin
    s1 <= s;  s2 <= s1;  r1 <= relu;  r2 <= r1;  t1 <= tag;  t2 <= t1;
    if (!rst_n) begin v1 <= 1'b0; v2 <= 1'b0; end
    else        begin v1 <= in_v; v2 <= v1;  end
  end

  wire signed [64:0] rnd = (s2 == 6'd0) ? 65'sd0 : (65'sd1 <<< (s2 - 6'd1));
  wire signed [64:0] ys  = ($signed({p[63], p}) + rnd) >>> s2;
  reg  [7:0] b;
  always @(*) begin
    if      (ys >  65'sd127) b = 8'h7F;
    else if (ys < -65'sd128) b = 8'h80;
    else                     b = ys[7:0];
    if (r2 && b[7]) b = 8'h00;
  end
  always @(posedge clk) begin
    y <= b;  out_tag <= t2;
    if (!rst_n) out_v <= 1'b0; else out_v <= v2;
  end
endmodule

// 16-lane int8 dot product, 2 cycles: products, then adder tree
module dot16_pipe #(parameter TAGW = 16) (
  input  wire            clk,
  input  wire            rst_n,
  input  wire            in_v,
  input  wire [127:0]    a,
  input  wire [127:0]    b,
  input  wire [TAGW-1:0] tag,
  output reg             out_v,
  output reg  [19:0]     dot,
  output reg  [TAGW-1:0] out_tag
);
  integer i;
  reg signed [15:0] pr [0:15];
  reg               v1;
  reg [TAGW-1:0]    t1;
  always @(posedge clk) begin
    for (i = 0; i < 16; i = i + 1)
      pr[i] <= $signed(a[8*i +: 8]) * $signed(b[8*i +: 8]);
    t1 <= tag;
    if (!rst_n) v1 <= 1'b0; else v1 <= in_v;
  end

  // tree 16 -> 8 -> 4 -> 2 -> 1
  reg signed [16:0] l1 [0:7];
  reg signed [17:0] l2 [0:3];
  reg signed [18:0] l3 [0:1];
  reg signed [19:0] l4;
  always @(*) begin
    for (i = 0; i < 8; i = i + 1) l1[i] = pr[2*i] + pr[2*i+1];
    for (i = 0; i < 4; i = i + 1) l2[i] = l1[2*i] + l1[2*i+1];
    for (i = 0; i < 2; i = i + 1) l3[i] = l2[2*i] + l2[2*i+1];
    l4 = l3[0] + l3[1];
  end
  always @(posedge clk) begin
    dot <= l4;  out_tag <= t1;
    if (!rst_n) out_v <= 1'b0; else out_v <= v1;
  end
endmodule
