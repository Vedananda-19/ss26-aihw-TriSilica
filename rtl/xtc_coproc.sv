// Xtc coprocessor (PCPI). Phase 2 optimizations 1-4: see FEATURES.md.
//
// ---------------------------------------------------------------------------
// PCPI handshake (PicoRV32 "Pico Co-Processor Interface")
// ---------------------------------------------------------------------------
// When the core decodes an instruction it does not implement itself, it raises
// pcpi_valid and holds pcpi_insn, pcpi_rs1, pcpi_rs2 (the values of x[rs1], x[rs2])
// stable until the instruction is finished. The core waits; nothing else retires.
//
//   * pcpi_valid is also raised for RV32M instructions, which PicoRV32 handles with
//     its own internal units. Decode the opcode and ignore anything that is not yours.
//   * To finish, raise pcpi_ready for exactly one cycle. In that same cycle set
//     pcpi_wr = 1 and pcpi_rd = result if the instruction writes rd, else pcpi_wr = 0.
//     pcpi_valid drops at the next clock edge.
//   * TIMEOUT: if neither pcpi_wait nor pcpi_ready is high within 16 cycles of
//     pcpi_valid rising, the core declares the instruction illegal and traps. An
//     instruction that takes longer than that must raise pcpi_wait (it may do so in
//     the first cycle) and keep it high until the cycle of pcpi_ready.
//   * Reserved encodings: simply never answer them; the timeout turns them into the
//     required illegal-instruction trap.
//
// ---------------------------------------------------------------------------
// DTCM port B (128-bit, 1-cycle read latency)
// ---------------------------------------------------------------------------
// Drive dtcm_b_req in cycle N with dtcm_b_addr (byte address; only bits [17:4] are used,
// so the access is always to the 16-byte row containing it). For a write also drive
// dtcm_b_we = 1, dtcm_b_wdata and dtcm_b_wmask (bit i enables byte i). For a read,
// dtcm_b_rdata holds the row in cycle N+1. The core uses port A at the same time; the
// two ports never stall each other.
//
// ---------------------------------------------------------------------------
// Trace interface (simulation only, removed by synthesis because nothing uses it)
// ---------------------------------------------------------------------------
// The harness prints one commit-trace line per retired instruction and compares it
// with the ISS. For an instruction that writes a vector register, raise
// trace_vd_valid for one cycle, together with pcpi_ready of that instruction, with
// trace_vd_idx = the register number and trace_vd_data = its new 128-bit value
// (byte 0 in bits [7:0]). Report the architectural value even if your design writes
// the register file later. Keep trace_vd_valid low at all other times.
module xtc_coproc (
  input  wire          clk,
  input  wire          rst_n,

  input  wire          pcpi_valid,
  input  wire [31:0]   pcpi_insn,
  input  wire [31:0]   pcpi_rs1,
  input  wire [31:0]   pcpi_rs2,
  output wire          pcpi_wr,
  output wire [31:0]   pcpi_rd,
  output wire          pcpi_wait,
  output wire          pcpi_ready,

  output wire          dtcm_b_req,
  output wire          dtcm_b_we,
  output wire [31:0]   dtcm_b_addr,
  output wire [127:0]  dtcm_b_wdata,
  output wire [15:0]   dtcm_b_wmask,
  input  wire [127:0]  dtcm_b_rdata,

  output wire          trace_vd_valid,
  output wire [3:0]    trace_vd_idx,
  output wire [127:0]  trace_vd_data
);

  // buffer points (optimization 4): a gate after high-fanout flops so synthesis can buffer them
`ifndef XTC_NO_OPT4
  wire        bufen = rst_n;
`else
  wire        bufen = 1'b1;
`endif
  wire [31:0] insn  = pcpi_insn & {32{bufen}};
  wire [31:0] rs1v  = pcpi_rs1  & {32{bufen}};
  wire [31:0] rs2v  = pcpi_rs2  & {32{bufen}};
  wire        valid = pcpi_valid & bufen;

  // fields
  wire [6:0] opcode = insn[6:0];
  wire [4:0] rd     = insn[11:7];
  wire [3:0] vd     = insn[10:7];
  wire [2:0] funct3 = insn[14:12];
  wire [4:0] rs1_f  = insn[19:15];
  wire [4:0] rs2_f  = insn[24:20];
  wire [6:0] funct7 = insn[31:25];
  wire [3:0] vs     = funct7[3:0];
  wire [1:0] k      = funct7[5:4];
  wire       r_flag = funct7[6];

  wire is_c0 = (opcode == 7'h0B);
  wire is_c1 = (opcode == 7'h2B);
  wire is_c2 = (opcode == 7'h5B);
  wire is_c3 = (opcode == 7'h7B);
  wire vd_ok = ~rd[4];

  // decode, reserved rules R1-R28 folded in
  wire is_xld    = is_c0 && funct3 == 3'd0 && vd_ok && funct7 == 7'd0;
  wire is_xbc    = is_c0 && funct3 == 3'd1 && vd_ok && funct7 == 7'd0 && rs2_f == 5'd0;
  wire is_xmac4  = is_c0 && funct3 == 3'd2 && vd_ok && funct7 == 7'd0
                   && !rs1_f[4] && !rs2_f[4] && rs2_f[1:0] == 2'b00;
  wire is_xadd   = is_c0 && funct3 == 3'd3 && vd_ok && funct7 == 7'd0
                   && !rs1_f[4] && !rs2_f[4];
  wire is_xrq    = is_c0 && funct3 == 3'd4 && vd_ok;
  wire is_xexp   = is_c0 && funct3 == 3'd5 && vd_ok && funct7[6:4] == 3'd0 && rs2_f == 5'd0;
  wire is_xst    = is_c1 && funct3 == 3'd0 && funct7[6:4] == 3'd0 && rd == 5'd0;
  wire is_xmv    = is_c1 && funct3 == 3'd1 && !funct7[6] && rs1_f == 5'd0 && rs2_f == 5'd0;
  wire is_xmax   = is_c1 && funct3 == 3'd2 && funct7[6:4] == 3'd0 && rs2_f == 5'd0;
  wire is_xsum   = is_c1 && funct3 == 3'd3 && funct7[6:4] == 3'd0 && rs2_f == 5'd0;
  wire is_xrcp   = is_c1 && funct3 == 3'd4 && funct7 == 7'd0 && rs2_f == 5'd0;
  wire is_xisqrt = is_c1 && funct3 == 3'd5 && funct7 == 7'd0 && rs2_f == 5'd0;

`ifndef XTC_NO_OPT2
  wire is_xecfg  = is_c2 && funct3 == 3'd0 && funct7 == 7'd0 && rd == 5'd0;
  wire is_xeq    = is_c2 && funct3 == 3'd1 && funct7 == 7'd0 && rd == 5'd0;
  wire is_xego   = is_c2 && funct3 == 3'd2 && funct7 == 7'd0;
`else
  wire is_xecfg  = 1'b0, is_xeq = 1'b0, is_xego = 1'b0;
  wire unused_c2 = is_c2;
`endif
`ifndef XTC_NO_OPT3
  wire is_xexpm  = is_c3 && funct3 == 3'd0 && vd_ok && funct7[6:4] == 3'd0;
  wire is_xprob  = is_c3 && funct3 == 3'd1 && vd_ok && funct7[6:4] == 3'd0 && rs2_f == 5'd0;
`else
  wire is_xexpm  = 1'b0, is_xprob = 1'b0;
  wire unused_c3 = is_c3;
`endif
`ifndef XTC_NO_OPT1
  wire pipe_on = 1'b1;
`else
  wire pipe_on = 1'b0;
`endif

  wire legal   = is_xld | is_xbc | is_xmac4 | is_xadd | is_xrq | is_xexp
               | is_xst | is_xmv | is_xmax | is_xsum | is_xrcp | is_xisqrt
               | is_xecfg | is_xeq | is_xego | is_xexpm | is_xprob;
  wire is_exec = (pipe_on && (is_xmac4 | is_xrq)) | is_xprob;      // multi-cycle vector ops
  wire wr_vec1 = is_xbc | is_xadd | is_xexp | is_xexpm
               | (!pipe_on && (is_xmac4 | is_xrq));                // vd written on accept
  wire wr_vec  = wr_vec1 | is_exec | is_xld;
  wire wr_sc   = is_xmv | is_xmax | is_xsum | is_xrcp | is_xisqrt | is_xego;
  wire is_iter = is_xrcp | is_xisqrt;

  // FSM
  localparam [2:0] IDLE = 3'd0, MEM = 3'd1, ITER = 3'd2, RESP = 3'd3,
                   EXEC = 3'd4, ENG = 3'd5;
  reg  [2:0] state, state_next;
  wire       accept = valid && legal && (state == IDLE);
  wire       it_done, exec_done, eng_done;

  always @(*) begin
    state_next = state;
    case (state)
      IDLE: if (accept) begin
              if      (is_xld)  state_next = MEM;
              else if (is_iter) state_next = ITER;
              else if (is_exec) state_next = EXEC;
              else if (is_xego) state_next = ENG;
              else              state_next = RESP;
            end
      MEM:  state_next = RESP;
      ITER: if (it_done)   state_next = RESP;
      EXEC: if (exec_done) state_next = RESP;
      ENG:  if (eng_done)  state_next = RESP;
      RESP: state_next = IDLE;
      default: state_next = IDLE;
    endcase
  end
  always @(posedge clk) begin
    if (!rst_n) state <= IDLE;
    else        state <= state_next;
  end
  wire [2:0] st = state & {3{bufen}};

  reg [127:0] vreg [0:15];

  // EXEC step counter (4 steps)
  reg [1:0] xop;                       // 0 XMAC4, 1 XRQ, 2 XPROB
  reg [2:0] cnt;
  always @(posedge clk) begin
    if (accept) begin
      xop <= is_xmac4 ? 2'd0 : is_xrq ? 2'd1 : 2'd2;
      cnt <= 3'd0;
    end else if (st == EXEC && cnt != 3'd4)
      cnt <= cnt + 3'd1;
  end
  wire       feed = (st == EXEC) && (cnt != 3'd4);
  wire [1:0] cn   = cnt[1:0] & {2{bufen}};

  // read ports
  wire         eng_on = (st == ENG);
  wire [3:0]   eng_xidx;
  wire [3:0]   a_idx  = eng_on ? eng_xidx : rs1_f[3:0];
  wire [3:0]   b_idx  = (st == EXEC) ? {rs2_f[3:2], cn} : rs2_f[3:0];
  wire [127:0] rd_vd   = vreg[vd];
  wire [127:0] rd_a    = vreg[a_idx];
  wire [127:0] rd_b    = vreg[b_idx];
  wire [127:0] vs_data = vreg[vs];

  // single-cycle units
  wire [127:0] add_out, exp_out;
  wire [31:0]  max_out, sum_out;
  xadd_b u_xadd (.a(rd_a), .b(rd_b), .out(add_out));
  xexp   u_xexp (.v(vs_data), .m(rs1v), .out(exp_out));
  xmax   u_xmax (.v(vs_data), .s(rs1v), .out(max_out));
  xsum   u_xsum (.v(vs_data), .s(rs1v), .out(sum_out));

  // XEXPM: lanes >= rs2 are 0
  reg [127:0] expm_out;
  integer li;
  always @(*) begin
    for (li = 0; li < 16; li = li + 1)
      expm_out[8*li +: 8] = (rs2v > li) ? exp_out[8*li +: 8] : 8'd0;
  end

  wire [127:0] xbc_data = {4{rs1v}};
  wire [31:0]  xmv_word = vs_data[32*k +: 32];

  // single-cycle XMAC4 / XRQ (optimization 1 off)
  wire [127:0] mac1_out, rq1_out;
`ifdef XTC_NO_OPT1
  wire [127:0] rd_w1 = vreg[{rs2_f[3:2], 2'd1}];
  wire [127:0] rd_w2 = vreg[{rs2_f[3:2], 2'd2}];
  wire [127:0] rd_w3 = vreg[{rs2_f[3:2], 2'd3}];
  xmac4 u_xmac4 (.acc(rd_vd), .a(rd_a), .w0(rd_b), .w1(rd_w1), .w2(rd_w2), .w3(rd_w3),
                 .out(mac1_out));
  xrq   u_xrq1  (.v(vs_data), .old(rd_vd), .m(rs1v), .sh(rs2v[5:0]), .k(k),
                 .relu(r_flag), .out(rq1_out));
`else
  assign mac1_out = 128'd0;
  assign rq1_out  = 128'd0;
`endif

  // pipelined XMAC4 / XRQ (optimization 1)
  wire        dp_v;   wire [19:0] dp_dot;   wire [1:0] dp_j;
  wire        rp_v;   wire [7:0]  rp_y;     wire [1:0] rp_i;
`ifndef XTC_NO_OPT1
  dot16_pipe #(.TAGW(2)) u_mdot (
    .clk(clk), .rst_n(rst_n), .in_v(feed && xop == 2'd0), .a(rd_a), .b(rd_b),
    .tag(cn), .out_v(dp_v), .dot(dp_dot), .out_tag(dp_j));
  rq_pipe #(.TAGW(2)) u_rq (
    .clk(clk), .rst_n(rst_n), .in_v(feed && xop == 2'd1),
    .x(vs_data[32*cn +: 32]), .m(rs1v), .s(rs2v[5:0]), .relu(r_flag),
    .tag(cn), .out_v(rp_v), .y(rp_y), .out_tag(rp_i));
`else
  assign dp_v = 1'b0;  assign dp_dot = 20'd0;  assign dp_j = 2'd0;
  assign rp_v = 1'b0;  assign rp_y   = 8'd0;   assign rp_i = 2'd0;
`endif

  // XPROB, 4 lanes per step
  wire [31:0] prob4;
  xprob4 u_xprob (.e(vs_data[32*cn +: 32]), .r(rs1v), .p(prob4));

  // EXEC result assembly
  reg  [127:0] xres;
  reg  [127:0] exec_wdata;
  reg          exec_wr;
  wire [31:0]  mac_word = rd_vd[32*dp_j +: 32] + {{12{dp_dot[19]}}, dp_dot};
  always @(*) begin
    exec_wr = 1'b0;  exec_wdata = xres;
    case (xop)
      2'd0: if (dp_v) begin
              exec_wdata[32*dp_j +: 32] = mac_word;
              exec_wr = (dp_j == 2'd3);
            end
      2'd1: if (rp_v) begin
              exec_wdata = rd_vd;                       // keep bytes outside 4k..4k+3
              exec_wdata[32*k +: 32] = xres[32*k +: 32];
              exec_wdata[32*k + 8*rp_i +: 8] = rp_y;
              exec_wr = (rp_i == 2'd3);
            end
      default: if (feed) begin
              exec_wdata[32*cn +: 32] = prob4;
              exec_wr = (cnt == 3'd3);
            end
    endcase
  end
  always @(posedge clk) begin
    if (st == EXEC) begin
      if (xop == 2'd1) begin
        if (rp_v) xres[32*k + 8*rp_i +: 8] <= rp_y;
      end else
        xres <= exec_wdata;
    end
  end
  assign exec_done = (st == EXEC) && exec_wr;

  // result MUX (one-hot selects)
  wire [127:0] vec_res = ({128{is_xbc  }} & xbc_data)
                       | ({128{is_xadd }} & add_out)
                       | ({128{is_xexp }} & exp_out)
                       | ({128{is_xexpm}} & expm_out)
                       | ({128{is_xmac4}} & mac1_out)
                       | ({128{is_xrq  }} & rq1_out);
  wire [31:0]  sc_res  = ({32{is_xmv }} & xmv_word)
                       | ({32{is_xmax}} & max_out)
                       | ({32{is_xsum}} & sum_out);

  // register write
  reg          vreg_we;
  reg  [127:0] vreg_wdata;
  always @(*) begin
    vreg_we = 1'b0;  vreg_wdata = vec_res;
    if (st == MEM)            begin vreg_we = 1'b1; vreg_wdata = dtcm_b_rdata; end
    else if (exec_done)          begin vreg_we = 1'b1; vreg_wdata = exec_wdata;   end
    else if (accept && wr_vec1)  vreg_we = 1'b1;
  end
  always @(posedge clk) begin
    if (vreg_we) vreg[vd] <= vreg_wdata;
  end

  // iterative units
  wire        rcp_done, sqrt_done;
  wire [31:0] rcp_y, sqrt_y;
  xrcp   u_xrcp  (.clk(clk), .rst_n(rst_n), .start(accept && is_xrcp),
                  .x(rs1v), .done(rcp_done), .y(rcp_y));
  xisqrt u_xisqrt(.clk(clk), .rst_n(rst_n), .start(accept && is_xisqrt),
                  .x(rs1v), .done(sqrt_done), .y(sqrt_y));
  assign it_done = (st == ITER) && (rcp_done || sqrt_done);

  // engine
  wire         e_req, e_we, e_done, e_busy;
  wire [31:0]  e_addr, e_result;
  wire [127:0] e_wdata;
  wire [15:0]  e_wmask;
`ifndef XTC_NO_OPT2
  xe_engine u_eng (
    .clk(clk), .rst_n(rst_n),
    .cfg_w(accept && is_xecfg), .cfg_q(accept && is_xeq), .go(accept && is_xego),
    .a(rs1v), .b(rs2v), .busy(e_busy), .done(e_done), .result(e_result),
    .x_idx(eng_xidx), .x_data(rd_a),
    .m_req(e_req), .m_we(e_we), .m_addr(e_addr), .m_wdata(e_wdata), .m_wmask(e_wmask),
    .m_rdata(dtcm_b_rdata));
`else
  assign e_req = 1'b0;  assign e_we = 1'b0;  assign e_addr = 32'd0;  assign e_result = 32'd0;
  assign e_wdata = 128'd0;  assign e_wmask = 16'd0;  assign e_done = 1'b0;  assign e_busy = 1'b0;
  assign eng_xidx = 4'd0;
`endif
  assign eng_done = eng_on && e_done;

  // RESP registers
  reg [31:0] rd_q;
  reg        wr_q, tr_q;
  reg [3:0]  tr_idx_q;
  reg [127:0] tr_data_q;
  always @(posedge clk) begin
    if (accept) begin
      rd_q <= sc_res;  wr_q <= wr_sc;  tr_q <= wr_vec;  tr_idx_q <= vd;
    end else if (it_done)
      rd_q <= rcp_done ? rcp_y : sqrt_y;
    else if (eng_done)
      rd_q <= e_result;
    if (vreg_we) tr_data_q <= vreg_wdata;
  end

  // DTCM port B: XLD/XST on accept, else engine
  wire s_req = accept && (is_xld || is_xst);
  assign dtcm_b_req   = eng_on ? e_req   : s_req;
  assign dtcm_b_we    = eng_on ? e_we    : (accept && is_xst);
  assign dtcm_b_addr  = eng_on ? e_addr  : ((rs1v + rs2v) & 32'hFFFF_FFF0);
  assign dtcm_b_wdata = eng_on ? e_wdata : vs_data;
  assign dtcm_b_wmask = eng_on ? e_wmask : 16'hFFFF;

  assign pcpi_ready = (st == RESP);
  assign pcpi_wr    = pcpi_ready && wr_q;
  assign pcpi_rd    = rd_q;
  assign pcpi_wait  = (st == ITER) || (st == EXEC) || (st == ENG);

  assign trace_vd_valid = pcpi_ready && tr_q;
  assign trace_vd_idx   = tr_idx_q;
`ifndef XTC_NO_OPT4
  assign trace_vd_data  = tr_data_q;           // register, no 16:1 mux on the output
`else
  assign trace_vd_data  = vreg[tr_idx_q];
`endif

  /* verilator lint_off UNUSEDSIGNAL */
  wire unused = &{1'b0, rs2v[31:6], e_busy, rs1_f[4], dp_j, rp_i};
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
