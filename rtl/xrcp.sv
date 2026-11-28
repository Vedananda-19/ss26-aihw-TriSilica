// XRCP: unsigned reciprocal, floor(2^31 / x); x = 0 gives 0xFFFFFFFF.  (sequential)
//
// Algorithm: restoring long division, ONE quotient bit per cycle (like pencil-and-paper
// binary division). Dividend N = 2^31 (a 32-bit number 0x8000_0000), divisor D = x.
//   each cycle: R = (R << 1) | next bit of N;  if R >= D { R = R - D; q bit = 1 }
// 32 cycles for 32 quotient bits. That is more than PicoRV32's 16-cycle timeout, so the
// shell holds pcpi_wait while busy.
//
// Interface (start/done handshake):
//   start : 1-cycle pulse with x valid -> unit latches x and begins
//   done  : 1-cycle pulse when y is valid (y stays valid until the next start)
// Hardware: 33-bit subtractor + comparator, three registers (R, Q, N), a 6-bit counter.
module xrcp (
  input  wire        clk,
  input  wire        rst_n,
  input  wire        start,
  input  wire [31:0] x,
  output reg         done,
  output reg  [31:0] y
);
  reg        busy;
  reg [5:0]  cnt;     // cycles left
  reg [32:0] r;       // partial remainder (33 bits: (R << 1) can exceed 32 bits)
  reg [31:0] n;       // dividend bits still to bring down (shifted out at the top)
  reg [31:0] d;       // divisor
  reg [31:0] q;       // quotient being built

  wire [32:0] r_sh  = {r[31:0], n[31]};          // bring down the next dividend bit
  wire        ge    = (r_sh >= {1'b0, d});       // does the divisor fit?
  wire [32:0] r_nxt = ge ? (r_sh - {1'b0, d}) : r_sh;

  always @(posedge clk) begin
    if (!rst_n) begin
      busy <= 1'b0;
      done <= 1'b0;
    end else begin
      done <= 1'b0;
      if (start) begin
        if (x == 32'd0) begin                    // special case: no division needed
          y    <= 32'hFFFF_FFFF;
          done <= 1'b1;
        end else begin
          busy <= 1'b1;
          cnt  <= 6'd32;
          r    <= 33'd0;
          n    <= 32'h8000_0000;                 // 2^31
          d    <= x;
          q    <= 32'd0;
        end
      end else if (busy) begin
        r   <= r_nxt;
        n   <= {n[30:0], 1'b0};
        q   <= {q[30:0], ge};
        cnt <= cnt - 6'd1;
        if (cnt == 6'd1) begin                   // last bit this cycle
          busy <= 1'b0;
          done <= 1'b1;
          y    <= {q[30:0], ge};
        end
      end
    end
  end
endmodule
