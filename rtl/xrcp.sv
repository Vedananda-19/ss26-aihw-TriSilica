// XRCP: y = floor(2^31 / x), x = 0 -> 0xFFFFFFFF. Restoring division, 1 bit/cycle, 32 cycles.
module xrcp (
  input  wire        clk,
  input  wire        rst_n,
  input  wire        start,
  input  wire [31:0] x,
  output reg         done,
  output reg  [31:0] y
);
  reg        busy;
  reg [5:0]  cnt;
  /* verilator lint_off UNUSEDSIGNAL */
  reg [32:0] r;       // remainder
  reg [31:0] q;       // quotient
  /* verilator lint_on UNUSEDSIGNAL */
  reg [31:0] n;       // dividend bits
  reg [31:0] d;       // divisor

  wire [32:0] r_sh  = {r[31:0], n[31]};
  wire        ge    = (r_sh >= {1'b0, d});
  wire [32:0] r_nxt = ge ? (r_sh - {1'b0, d}) : r_sh;

  always @(posedge clk) begin
    if (!rst_n) begin
      busy <= 1'b0;
      done <= 1'b0;
    end else begin
      done <= 1'b0;
      if (start) begin
        if (x == 32'd0) begin
          y    <= 32'hFFFF_FFFF;
          done <= 1'b1;
        end else begin
          busy <= 1'b1;
          cnt  <= 6'd32;
          r    <= 33'd0;
          n    <= 32'h8000_0000;
          d    <= x;
          q    <= 32'd0;
        end
      end else if (busy) begin
        r   <= r_nxt;
        n   <= {n[30:0], 1'b0};
        q   <= {q[30:0], ge};
        cnt <= cnt - 6'd1;
        if (cnt == 6'd1) begin
          busy <= 1'b0;
          done <= 1'b1;
          y    <= {q[30:0], ge};
        end
      end
    end
  end
endmodule
