// XISQRT: y = floor(sqrt(x)). Digit-by-digit, 1 result bit/cycle, 16 cycles.
module xisqrt (
  input  wire        clk,
  input  wire        rst_n,
  input  wire        start,
  input  wire [31:0] x,
  output reg         done,
  output reg  [31:0] y
);
  reg        busy;
  reg [4:0]  cnt;
  reg [32:0] op;      // remainder
  reg [32:0] res;     // result
  reg [32:0] bitv;    // power of four

  wire [32:0] trial   = res + bitv;
  wire        ge      = (op >= trial);
  wire [32:0] op_nxt  = ge ? (op - trial) : op;
  wire [32:0] res_nxt = ge ? ((res >> 1) + bitv) : (res >> 1);

  always @(posedge clk) begin
    if (!rst_n) begin
      busy <= 1'b0;
      done <= 1'b0;
    end else begin
      done <= 1'b0;
      if (start) begin
        busy <= 1'b1;
        cnt  <= 5'd16;
        op   <= {1'b0, x};
        res  <= 33'd0;
        bitv <= 33'h0_4000_0000;
      end else if (busy) begin
        op   <= op_nxt;
        res  <= res_nxt;
        bitv <= bitv >> 2;
        cnt  <= cnt - 5'd1;
        if (cnt == 5'd1) begin
          busy <= 1'b0;
          done <= 1'b1;
          y    <= res_nxt[31:0];
        end
      end
    end
  end
endmodule
