// XISQRT: unsigned integer square root, floor(sqrt(x)).  (sequential)
//
// Algorithm: digit-by-digit ("pencil-and-paper") square root, ONE result bit per cycle.
// It looks at the input two bits at a time, so 32 input bits -> 16 result bits -> 16 cycles.
//   bit = 2^30
//   repeat 16 times:
//     if op >= res + bit { op -= res + bit; res = (res >> 1) + bit } else { res >>= 1 }
//     bit >>= 2
//   result = res
// 16 cycles + the shell's accept and response cycles is more than the 16-cycle timeout,
// so the shell holds pcpi_wait while busy.
//
// Interface: same start/done handshake as xrcp.
// Hardware: 33-bit adder + comparator + subtractor, three registers, a 5-bit counter.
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
  reg [32:0] op;      // remaining value
  reg [32:0] res;     // result being built (scaled)
  reg [32:0] bitv;    // current power of four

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
        bitv <= 33'h0_4000_0000;                  // 2^30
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
