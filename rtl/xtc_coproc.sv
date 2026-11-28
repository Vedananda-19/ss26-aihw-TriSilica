// Xtc coprocessor for PicoRV32 (PCPI). Team TENSOR-CORE.
// Written in plain Verilog-2001 style (wire / reg / always). The file keeps the .sv name
// the template requires; Verilog is legal inside a SystemVerilog file.
//
// Structure (datapath + controller, see the team notes):
//   1. DECODER   : slices pcpi_insn into fields (wires only) and decides which Xtc
//                  instruction it is and whether the encoding is legal (rules R1-R28).
//   2. CONTROL   : Moore FSM. IDLE -> (MEM) -> RESP -> IDLE. PCPI outputs come from flip-flops.
//   3. DATAPATH  : 16 x 128-bit vector register file (flip-flops), the maths units, the
//                  DTCM port-B interface.
//
// Implemented so far:
//   Step 1: XBC.W, XMV.X
//   Step 2: XLD, XST                       (memory, DTCM port B)
//   Step 3: XADD.B, XMAX, XSUM, XEXP       (single-cycle maths units)
// Every other encoding is not answered, so PicoRV32 times out after 16 cycles and raises
// the illegal-instruction trap.
//
// ---------------------------------------------------------------------------
// PCPI handshake (summary of the template header)
// ---------------------------------------------------------------------------
//   * pcpi_valid is also raised for RV32M (MUL/DIV): ignore anything that isn't ours.
//   * Finish with pcpi_ready for exactly one cycle, with pcpi_wr/pcpi_rd in that cycle.
//   * No ready and no wait within 16 cycles -> illegal-instruction trap.
//   * Longer instructions raise pcpi_wait and hold it until the ready cycle.
// DTCM port B: req in cycle N, read data in cycle N+1 (bits [17:4] of the address used).
// Trace: trace_vd_valid with pcpi_ready for every vector-register write (sim only).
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
  // 1a. Field slices: pure wiring, no gates.
  //     | funct7 | rs2 | rs1 | funct3 | rd | opcode |
  wire [6:0] opcode = pcpi_insn[6:0];
  wire [4:0] rd     = pcpi_insn[11:7];   // scalar destination number (custom-1)
  wire [3:0] vd     = pcpi_insn[10:7];   // vector destination number (custom-0) = rd[3:0]
  wire [2:0] funct3 = pcpi_insn[14:12];  // picks the instruction inside an opcode family
  wire [4:0] rs1_f  = pcpi_insn[19:15];  // the NUMBER in the rs1 slot (pcpi_rs1 = VALUE of x[rs1])
  wire [4:0] rs2_f  = pcpi_insn[24:20];  // the NUMBER in the rs2 slot
  wire [6:0] funct7 = pcpi_insn[31:25];
  wire [3:0] vs     = funct7[3:0];       // source vector: XRQ, XEXP, XST, XMV.X, XMAX, XSUM
  wire [1:0] k      = funct7[5:4];       // word lane 0..3: XMV.X, XRQ

  // 1b. Opcode family: two 7-bit equality comparators.
  wire is_c0 = (opcode == 7'h0B);        // CUSTOM-0: writes a vector register
  wire is_c1 = (opcode == 7'h2B);        // CUSTOM-1: writes a scalar rd (or XST)

  // 1c. One signal per instruction = family AND funct3 AND "fields that must be zero are
  //     zero". Folding the reserved rules (ISA_SPEC section 5) in here means is_x* = 1
  //     only for a LEGAL encoding of that instruction. Synthesis turns the funct3
  //     compares into a 3-to-8 decoder.
  wire vd_ok = ~rd[4];                   // R2: vd must be 0..15, i.e. rd[4] = 0

  // CUSTOM-0                                                                      rules
  wire is_xld    = is_c0 && funct3 == 3'd0 && vd_ok && funct7 == 7'd0;                 // R3
  wire is_xbc    = is_c0 && funct3 == 3'd1 && vd_ok && funct7 == 7'd0 && rs2_f == 5'd0; // R4 R5
  wire is_xmac4  = is_c0 && funct3 == 3'd2 && vd_ok && funct7 == 7'd0                  // R6
                   && !rs1_f[4] && !rs2_f[4] && rs2_f[1:0] == 2'b00;                   // R7 R8 R9
  wire is_xadd   = is_c0 && funct3 == 3'd3 && vd_ok && funct7 == 7'd0                  // R10
                   && !rs1_f[4] && !rs2_f[4];                                          // R11 R12
  wire is_xrq    = is_c0 && funct3 == 3'd4 && vd_ok;                                   // (R2 only)
  wire is_xexp   = is_c0 && funct3 == 3'd5 && vd_ok && funct7[6:4] == 3'd0
                   && rs2_f == 5'd0;                                                   // R13 R14
  // CUSTOM-1 (funct3 110/111 match nothing: R1, R15)
  wire is_xst    = is_c1 && funct3 == 3'd0 && funct7[6:4] == 3'd0 && rd == 5'd0;       // R16 R17
  wire is_xmv    = is_c1 && funct3 == 3'd1 && !funct7[6]
                   && rs1_f == 5'd0 && rs2_f == 5'd0;                                  // R18-R20
  wire is_xmax   = is_c1 && funct3 == 3'd2 && funct7[6:4] == 3'd0 && rs2_f == 5'd0;    // R21 R22
  wire is_xsum   = is_c1 && funct3 == 3'd3 && funct7[6:4] == 3'd0 && rs2_f == 5'd0;    // R23 R24
  wire is_xrcp   = is_c1 && funct3 == 3'd4 && funct7 == 7'd0 && rs2_f == 5'd0;         // R25 R26
  wire is_xisqrt = is_c1 && funct3 == 3'd5 && funct7 == 7'd0 && rs2_f == 5'd0;         // R27 R28

  // 1d. legal = "one of OUR 12 instructions, correctly encoded". A MUL/DIV and a reserved
  //     Xtc encoding both give legal = 0 and are treated the same: never answered.
  //     impl = the subset built so far. Once all 12 exist, impl == legal.
  wire legal = is_xld | is_xbc | is_xmac4 | is_xadd | is_xrq | is_xexp
             | is_xst | is_xmv | is_xmax | is_xsum | is_xrcp | is_xisqrt;
  wire impl  = is_xbc | is_xmv                                    // Step 1
             | is_xld | is_xst                                    // Step 2
             | is_xadd | is_xmax | is_xsum | is_xexp;             // Step 3

  // 1e. Groups used by the control and the datapath.
  wire wr_vec1 = is_xbc | is_xadd | is_xexp;   // write vd in the accept cycle
  wire wr_vec  = wr_vec1 | is_xld;             // all vector writers (trace)
  wire wr_sc   = is_xmv | is_xmax | is_xsum;   // scalar result (pcpi_wr)

  // =========================================================================
  // 2. CONTROL FSM (Moore: outputs depend on the state only)
  // =========================================================================
  //   IDLE : waiting. On accept the datapath result is captured at the clock edge.
  //   MEM  : XLD only. The DTCM read data arrives in this cycle; write it to vd.
  //   RESP : the answer cycle. ready = 1 for exactly this one cycle. pcpi_valid is still
  //          high here; RESP ignores it, so the same instruction is never started twice.
  localparam [1:0] IDLE = 2'd0,
                   MEM  = 2'd1,
                   RESP = 2'd3;

  reg  [1:0] state, state_next;

  wire accept = pcpi_valid && impl && (state == IDLE);

  always @(*) begin
    state_next = state;
    case (state)
      IDLE:    if (accept) state_next = is_xld ? MEM : RESP;
      MEM:     state_next = RESP;            // read data is in this cycle
      RESP:    state_next = IDLE;            // always: valid drops at this edge
      default: state_next = IDLE;
    endcase
  end

  // Control flip-flops need a reset (otherwise the FSM could wake up in RESP).
  always @(posedge clk) begin
    if (!rst_n) state <= IDLE;
    else        state <= state_next;
  end

  // =========================================================================
  // 3. DATAPATH
  // =========================================================================
  // 3a. Vector register file: 16 x 128-bit flip-flops, NO reset (data flops; software
  //     always writes a register before reading it, ISA_SPEC section 1). Saves area.
  reg [127:0] vreg [0:15];

  // Read ports (each is a 16:1 MUX of 128-bit words).
  wire [127:0] rd_a    = vreg[rs1_f[3:0]];        // vs1 (XADD.B)
  wire [127:0] rd_b    = vreg[rs2_f[3:0]];        // vs2 (XADD.B)
  wire [127:0] vs_data = vreg[vs];                // vs  (XST, XMV.X, XMAX, XSUM, XEXP)

  // 3b. Maths units (combinational, see their files).
  wire [127:0] add_out, exp_out;
  wire [31:0]  max_out, sum_out;
  xadd_b u_xadd (.a(rd_a), .b(rd_b), .out(add_out));
  xexp   u_xexp (.v(vs_data), .m(pcpi_rs1), .out(exp_out));
  xmax   u_xmax (.v(vs_data), .s(pcpi_rs1), .out(max_out));
  xsum   u_xsum (.v(vs_data), .s(pcpi_rs1), .out(sum_out));

  wire [127:0] xbc_data = {4{pcpi_rs1}};          // XBC.W: fan-out of x[rs1] to all 4 words
  wire [31:0]  xmv_word = vs_data[32*k +: 32];    // XMV.X: word k of v[vs] (4:1 MUX)

  // 3c. Result MUXes. The is_x* selects are one-hot (only one is 1), so each result is
  //     ANDed with its select and all are ORed: same as a MUX, no encoder needed.
  wire [127:0] vec_res = ({128{is_xbc }} & xbc_data)
                       | ({128{is_xadd}} & add_out)
                       | ({128{is_xexp}} & exp_out);
  wire [31:0]  sc_res  = ({32{is_xmv }} & xmv_word)
                       | ({32{is_xmax}} & max_out)
                       | ({32{is_xsum}} & sum_out);

  // 3d. Write port: one register gets the load enable (4-to-16 decoder on vd).
  //     accept cycle : single-cycle vector results
  //     MEM state    : XLD data from the DTCM (pcpi_insn is still held, so vd is valid)
  wire         vreg_we    = (accept && wr_vec1) || (state == MEM);
  wire [127:0] vreg_wdata = (state == MEM) ? dtcm_b_rdata : vec_res;

  always @(posedge clk) begin
    if (vreg_we) vreg[vd] <= vreg_wdata;
  end

  // 3e. Result flip-flops: captured on accept, shown to the CPU in RESP.
  reg [31:0] rd_q;      // scalar result           -> pcpi_rd
  reg        wr_q;      // has a scalar result     -> pcpi_wr
  reg        tr_q;      // wrote a vector register -> trace_vd_valid
  reg [3:0]  tr_idx_q;  // which one               -> trace_vd_idx

  always @(posedge clk) begin
    if (accept) begin
      rd_q     <= sc_res;
      wr_q     <= wr_sc;
      tr_q     <= wr_vec;
      tr_idx_q <= vd;
    end
  end

  // 3f. DTCM port B. The request is driven in the accept cycle itself (saves a cycle);
  //     the RAM samples it at the end of that cycle.
  //     XLD: read, data in the next cycle (MEM).
  //     XST: write, done at that same edge, i.e. BEFORE ready, so a following LW sees the
  //          new data (load/store ordering test).
  assign dtcm_b_req   = accept && (is_xld || is_xst);
  assign dtcm_b_we    = accept && is_xst;
  assign dtcm_b_addr  = (pcpi_rs1 + pcpi_rs2) & 32'hFFFF_FFF0;   // row aligned
  assign dtcm_b_wdata = vs_data;                                 // XST's vs
  assign dtcm_b_wmask = 16'hFFFF;                                // all 16 bytes

  // =========================================================================
  // 4. OUTPUTS
  // =========================================================================
  assign pcpi_ready = (state == RESP);
  assign pcpi_wr    = pcpi_ready && wr_q;
  assign pcpi_rd    = rd_q;
  assign pcpi_wait  = 1'b0;                       // Step 6: XRCP / XISQRT

  // Trace: the register was written at an earlier edge, so in RESP vreg already holds
  // the new (architectural) value. This extra read port exists in simulation only.
  assign trace_vd_valid = pcpi_ready && tr_q;
  assign trace_vd_idx   = tr_idx_q;
  assign trace_vd_data  = vreg[tr_idx_q];

  // Decode signals not used yet (later steps).
  /* verilator lint_off UNUSEDSIGNAL */
  wire unused = &{1'b0, legal, is_xmac4, is_xrq, is_xrcp, is_xisqrt};
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
