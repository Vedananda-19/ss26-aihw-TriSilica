// Xtc coprocessor for PicoRV32 (PCPI). Team TENSOR-CORE. Phase 1: all 12 instructions.
// Written in plain Verilog-2001 style (wire / reg / always). The file keeps the .sv name
// the template requires; Verilog is legal inside a SystemVerilog file.
//
// Structure (datapath + controller):
//   1. DECODER   : slices pcpi_insn into fields (wires only), decides which Xtc instruction
//                  it is and whether the encoding is legal (rules R1-R28).
//   2. CONTROL   : Moore FSM.  IDLE -> (MEM | ITER) -> RESP -> IDLE.
//   3. DATAPATH  : 16 x 128-bit vector register file (flip-flops), the maths units
//                  (xmac4, xadd_b, xmax, xsum, xexp, xrq), the iterative units (xrcp,
//                  xisqrt), the DTCM port-B interface.
//   4. OUTPUTS   : PCPI answer, trace.
//
// Built in steps:
//   Step 1: decoder, FSM, register file, XBC.W, XMV.X
//   Step 2: XLD, XST (MEM state, DTCM port B)
//   Step 3: XADD.B, XMAX, XSUM, XEXP
//   Step 4: XMAC4      Step 5: XRQ      Step 6: XRCP, XISQRT (ITER state, pcpi_wait)
//
// Timing (cycles from accept to the ready cycle):
//   single-cycle class  XBC.W XMV.X XMAC4 XADD.B XRQ XEXP XMAX XSUM XST : IDLE, RESP      = 2
//   memory read         XLD                                             : IDLE, MEM, RESP = 3
//   iterative           XRCP (32 steps), XISQRT (16 steps), pcpi_wait=1 : IDLE, ITER.., RESP
module xtc_coproc (
  input  wire          clk,
  input  wire          rst_n,

  // PCPI
  input  wire          pcpi_valid,
  input  wire [31:0]   pcpi_insn,
  input  wire [31:0]   pcpi_rs1,
  input  wire [31:0]   pcpi_rs2,
  output wire          pcpi_wr,
  output wire [31:0]   pcpi_rd,
  output wire          pcpi_wait,
  output wire          pcpi_ready,

  // DTCM port B
  output wire          dtcm_b_req,
  output wire          dtcm_b_we,
  output wire [31:0]   dtcm_b_addr,
  output wire [127:0]  dtcm_b_wdata,
  output wire [15:0]   dtcm_b_wmask,
  input  wire [127:0]  dtcm_b_rdata,

  // trace (simulation only)
  output wire          trace_vd_valid,
  output wire [3:0]    trace_vd_idx,
  output wire [127:0]  trace_vd_data
);

  // =========================================================================
  // 1. DECODER
  // =========================================================================
  // 1a. Field slices: pure wiring.   | funct7 | rs2 | rs1 | funct3 | rd | opcode |
  wire [6:0] opcode = pcpi_insn[6:0];
  wire [4:0] rd     = pcpi_insn[11:7];   // scalar destination number (custom-1)
  wire [3:0] vd     = pcpi_insn[10:7];   // vector destination number (custom-0)
  wire [2:0] funct3 = pcpi_insn[14:12];
  wire [4:0] rs1_f  = pcpi_insn[19:15];  // NUMBER in the rs1 slot (pcpi_rs1 = VALUE of x[rs1])
  wire [4:0] rs2_f  = pcpi_insn[24:20];  // NUMBER in the rs2 slot
  wire [6:0] funct7 = pcpi_insn[31:25];
  wire [3:0] vs     = funct7[3:0];       // source vector: XRQ, XEXP, XST, XMV.X, XMAX, XSUM
  wire [1:0] k      = funct7[5:4];       // word lane: XMV.X, XRQ
  wire       r_flag = funct7[6];         // XRQ.R (ReLU)

  // 1b. Opcode family: two equality comparators.
  wire is_c0 = (opcode == 7'h0B);
  wire is_c1 = (opcode == 7'h2B);

  // 1c. One signal per instruction, legal encodings only (reserved rules folded in).
  wire vd_ok = ~rd[4];                                                                  // R2

  wire is_xld    = is_c0 && funct3 == 3'd0 && vd_ok && funct7 == 7'd0;                  // R3
  wire is_xbc    = is_c0 && funct3 == 3'd1 && vd_ok && funct7 == 7'd0 && rs2_f == 5'd0; // R4 R5
  wire is_xmac4  = is_c0 && funct3 == 3'd2 && vd_ok && funct7 == 7'd0                   // R6
                   && !rs1_f[4] && !rs2_f[4] && rs2_f[1:0] == 2'b00;                    // R7 R8 R9
  wire is_xadd   = is_c0 && funct3 == 3'd3 && vd_ok && funct7 == 7'd0                   // R10
                   && !rs1_f[4] && !rs2_f[4];                                           // R11 R12
  wire is_xrq    = is_c0 && funct3 == 3'd4 && vd_ok;                                    // (R2 only)
  wire is_xexp   = is_c0 && funct3 == 3'd5 && vd_ok && funct7[6:4] == 3'd0
                   && rs2_f == 5'd0;                                                    // R13 R14
  wire is_xst    = is_c1 && funct3 == 3'd0 && funct7[6:4] == 3'd0 && rd == 5'd0;        // R16 R17
  wire is_xmv    = is_c1 && funct3 == 3'd1 && !funct7[6]
                   && rs1_f == 5'd0 && rs2_f == 5'd0;                                   // R18-R20
  wire is_xmax   = is_c1 && funct3 == 3'd2 && funct7[6:4] == 3'd0 && rs2_f == 5'd0;     // R21 R22
  wire is_xsum   = is_c1 && funct3 == 3'd3 && funct7[6:4] == 3'd0 && rs2_f == 5'd0;     // R23 R24
  wire is_xrcp   = is_c1 && funct3 == 3'd4 && funct7 == 7'd0 && rs2_f == 5'd0;          // R25 R26
  wire is_xisqrt = is_c1 && funct3 == 3'd5 && funct7 == 7'd0 && rs2_f == 5'd0;          // R27 R28
  // funct3 = 110 / 111 match nothing above (R1, R15).

  // 1d. Groups used by the control and the datapath.
  wire legal    = is_xld | is_xbc | is_xmac4 | is_xadd | is_xrq | is_xexp
                | is_xst | is_xmv | is_xmax | is_xsum | is_xrcp | is_xisqrt;
  wire wr_vec1  = is_xbc | is_xmac4 | is_xadd | is_xrq | is_xexp;  // write vd in the accept cycle
  wire wr_vec   = wr_vec1 | is_xld;                                // all vector writers (trace)
  wire wr_sc1   = is_xmv | is_xmax | is_xsum;                      // scalar result in accept cycle
  wire wr_sc    = wr_sc1 | is_xrcp | is_xisqrt;                    // all scalar writers (pcpi_wr)
  wire is_iter  = is_xrcp | is_xisqrt;

  // =========================================================================
  // 2. CONTROL FSM (Moore)
  // =========================================================================
  //   IDLE : waiting. accept = start this instruction; single-cycle results are captured
  //          at the end of this cycle.
  //   MEM  : XLD only. The DTCM read data arrives in this cycle; write it to vd.
  //   ITER : XRCP / XISQRT only. pcpi_wait = 1 until the unit's done pulse.
  //   RESP : ready = 1 for exactly one cycle; the still-high pcpi_valid is ignored.
  localparam [1:0] IDLE = 2'd0,
                   MEM  = 2'd1,
                   ITER = 2'd2,
                   RESP = 2'd3;

  reg  [1:0] state, state_next;
  wire       accept   = pcpi_valid && legal && (state == IDLE);
  wire       it_done;                    // from the iterative units (section 3e)

  always @(*) begin
    state_next = state;
    case (state)
      IDLE: if (accept) begin
              if      (is_xld)  state_next = MEM;
              else if (is_iter) state_next = ITER;
              else              state_next = RESP;
            end
      MEM:  state_next = RESP;
      ITER: if (it_done) state_next = RESP;
      RESP: state_next = IDLE;
      default: state_next = IDLE;
    endcase
  end

  always @(posedge clk) begin
    if (!rst_n) state <= IDLE;
    else        state <= state_next;
  end

  // =========================================================================
  // 3. DATAPATH
  // =========================================================================
  // 3a. Vector register file: 16 x 128-bit flip-flops, no reset (data only).
  reg [127:0] vreg [0:15];

  // Read ports (each is a 16:1 MUX of 128-bit words). XMAC4 needs 6 at once.
  wire [1:0]   wb      = rs2_f[3:2];               // XMAC4 weight base: vs2 = 4*wb (R9)
  wire [127:0] rd_vd   = vreg[vd];                 // accumulator (XMAC4), old value (XRQ)
  wire [127:0] rd_a    = vreg[rs1_f[3:0]];         // vs1 (XMAC4, XADD.B)
  wire [127:0] rd_b    = vreg[rs2_f[3:0]];         // vs2 (XADD.B), = w0 for XMAC4
  wire [127:0] rd_w1   = vreg[{wb, 2'd1}];
  wire [127:0] rd_w2   = vreg[{wb, 2'd2}];
  wire [127:0] rd_w3   = vreg[{wb, 2'd3}];
  wire [127:0] vs_data = vreg[vs];                 // vs (XRQ, XEXP, XST, XMV.X, XMAX, XSUM)

  // 3b. Maths units (combinational).
  wire [127:0] mac_out, add_out, rq_out, exp_out;
  wire [31:0]  max_out, sum_out;

  xmac4  u_xmac4 (.acc(rd_vd), .a(rd_a), .w0(rd_b), .w1(rd_w1), .w2(rd_w2), .w3(rd_w3),
                  .out(mac_out));
  xadd_b u_xadd  (.a(rd_a), .b(rd_b), .out(add_out));
  xrq    u_xrq   (.v(vs_data), .old(rd_vd), .m(pcpi_rs1), .sh(pcpi_rs2[5:0]), .k(k),
                  .relu(r_flag), .out(rq_out));
  xexp   u_xexp  (.v(vs_data), .m(pcpi_rs1), .out(exp_out));
  xmax   u_xmax  (.v(vs_data), .s(pcpi_rs1), .out(max_out));
  xsum   u_xsum  (.v(vs_data), .s(pcpi_rs1), .out(sum_out));

  wire [127:0] xbc_data = {4{pcpi_rs1}};           // XBC.W: broadcast
  wire [31:0]  xmv_word = vs_data[32*k +: 32];     // XMV.X: word k

  // 3c. Result MUXes (select = the decoded instruction; one-hot, so AND-OR form).
  wire [127:0] vec_res = ({128{is_xbc  }} & xbc_data)
                       | ({128{is_xmac4}} & mac_out)
                       | ({128{is_xadd }} & add_out)
                       | ({128{is_xrq  }} & rq_out)
                       | ({128{is_xexp }} & exp_out);
  wire [31:0]  sc_res  = ({32{is_xmv }} & xmv_word)
                       | ({32{is_xmax}} & max_out)
                       | ({32{is_xsum}} & sum_out);

  // 3d. Vector register write port.
  //     accept cycle : single-cycle vector results
  //     MEM state    : XLD data from the DTCM (pcpi_insn is still held, so vd is valid)
  wire         vreg_we    = (accept && wr_vec1) || (state == MEM);
  wire [127:0] vreg_wdata = (state == MEM) ? dtcm_b_rdata : vec_res;

  always @(posedge clk) begin
    if (vreg_we) vreg[vd] <= vreg_wdata;
  end

  // 3e. Iterative units: start in the accept cycle, done pulse later.
  wire        rcp_done, sqrt_done;
  wire [31:0] rcp_y,   sqrt_y;

  xrcp   u_xrcp  (.clk(clk), .rst_n(rst_n), .start(accept && is_xrcp),
                  .x(pcpi_rs1), .done(rcp_done), .y(rcp_y));
  xisqrt u_xisqrt(.clk(clk), .rst_n(rst_n), .start(accept && is_xisqrt),
                  .x(pcpi_rs1), .done(sqrt_done), .y(sqrt_y));

  assign it_done = (state == ITER) && (rcp_done || sqrt_done);

  // 3f. Result flip-flops for the RESP cycle.
  reg [31:0] rd_q;      // scalar result           -> pcpi_rd
  reg        wr_q;      // has a scalar result     -> pcpi_wr
  reg        tr_q;      // writes a vector register -> trace_vd_valid
  reg [3:0]  tr_idx_q;  // which one               -> trace_vd_idx

  always @(posedge clk) begin
    if (accept) begin
      rd_q     <= sc_res;
      wr_q     <= wr_sc;
      tr_q     <= wr_vec;
      tr_idx_q <= vd;
    end else if (it_done) begin
      rd_q     <= rcp_done ? rcp_y : sqrt_y;
    end
  end

  // 3g. DTCM port B. The request is driven in the accept cycle itself (saves a cycle);
  //     the RAM samples it at the end of that cycle.
  //     XLD: read, data in the next cycle (MEM).   XST: write, done at that same edge,
  //     i.e. BEFORE ready, so a following LW sees the new data (ordering test).
  assign dtcm_b_req   = accept && (is_xld || is_xst);
  assign dtcm_b_we    = accept && is_xst;
  assign dtcm_b_addr  = (pcpi_rs1 + pcpi_rs2) & 32'hFFFF_FFF0;   // row aligned
  assign dtcm_b_wdata = vs_data;
  assign dtcm_b_wmask = 16'hFFFF;                                // all 16 bytes

  // =========================================================================
  // 4. OUTPUTS
  // =========================================================================
  assign pcpi_ready = (state == RESP);
  assign pcpi_wr    = pcpi_ready && wr_q;
  assign pcpi_rd    = rd_q;
  assign pcpi_wait  = (state == ITER);        // only ever for a LEGAL instruction

  // Trace: vd was written at an earlier edge, so vreg already holds the new value.
  assign trace_vd_valid = pcpi_ready && tr_q;
  assign trace_vd_idx   = tr_idx_q;
  assign trace_vd_data  = vreg[tr_idx_q];

  /* verilator lint_off UNUSEDSIGNAL */
  wire unused = &{1'b0, pcpi_rs2[31:6]};
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
