// XE: streaming matrix-vector engine (optimization 2, CUSTOM-2 0x5B)
//   y[o] = requant( sum_k dot16(v[xb+k], DTCM16[w + o*row_stride + 16k]) ),  o < n_out
// One 16-byte weight row per cycle from DTCM port B; the CPU waits (pcpi_wait).
//   table mode (RQC=0): M, S from rq_t {m, s} per 4 outputs at q; r != 0 -> M = (m*r) >> 31
//   const mode (RQC=1): M = q, S = r & 63
//   TSTORE: output o -> one byte at y + 64*o;  PAD: partial last row filled with -128
//   ARGMAX: no output, result = index of the largest acc (lowest on a tie)
// Shape word (XE.GO rs2): [8:0] n_out  [12:9] n_chunk-1  [16:13] xb  [17] relu
//                         [18] tstore  [19] rqc  [20] pad  [21] argmax
// Pipeline: issue -> data -> products -> dot -> acc -> requant (3) -> row buffer -> write
module xe_engine (
  input  wire         clk,
  input  wire         rst_n,
  input  wire         cfg_w,          // w_base = a, row_stride = b
  input  wire         cfg_q,          // q = a, r = b
  input  wire         go,             // y = a, shape = b
  input  wire [31:0]  a,
  input  wire [31:0]  b,
  output wire         busy,
  output reg          done,
  output reg  [31:0]  result,
  output wire [3:0]   x_idx,
  input  wire [127:0] x_data,
  output reg          m_req,
  output reg          m_we,
  output reg  [31:0]  m_addr,
  output reg  [127:0] m_wdata,
  output reg  [15:0]  m_wmask,
  input  wire [127:0] m_rdata
);
  // config
  reg [31:0] w_base, row_stride, q, r;
  reg [31:0] y_base;
  reg [8:0]  n_out;
  reg [3:0]  last_k;
  reg [3:0]  xb;
  reg        relu, tstore, rqc, pad, amax;

  always @(posedge clk) begin
    if (cfg_w) begin w_base <= a; row_stride <= b; end
    if (cfg_q) begin q <= a; r <= b; end
    if (go) begin
      y_base <= a;
      n_out  <= b[8:0];   last_k <= b[12:9];  xb <= b[16:13];
      relu   <= b[17];    tstore <= b[18];    rqc <= b[19];
      pad    <= b[20];    amax   <= b[21];
    end
  end

  // issue
  reg        run;
  reg [8:0]  iss_o;
  reg [3:0]  iss_k;
  reg [31:0] row_ptr;
  reg        rq_have;
  reg [8:0]  fin;
  assign busy = run;

  // write queue (1 entry, priority on the port)
  reg         wq_v;
  reg [31:0]  wq_addr;
  reg [127:0] wq_data;
  reg [15:0]  wq_mask;

  wire issuing  = run && (iss_o != n_out);
  wire need_rq  = !rqc && !amax && (iss_k == 4'd0) && (iss_o[2:0] == 3'd0) && !rq_have;
  wire do_write = run && wq_v;
  wire do_rq    = issuing && !do_write && need_rq;
  wire do_w     = issuing && !do_write && !need_rq;
  wire last_chk = (iss_k == last_k);

  always @(*) begin
    m_req = do_write | do_rq | do_w;
    m_we  = do_write;
    m_wmask = wq_mask;
    m_wdata = wq_data;
    if (do_write)   m_addr = wq_addr;
    else if (do_rq) m_addr = q + {22'd0, iss_o, 1'b0};            // rq_t row: q + 2*o
    else            m_addr = row_ptr + {24'd0, iss_k, 4'd0};
  end

  // data stage
  reg       d_w, d_rq, d_first, d_last;
  reg [3:0] d_k;
  reg [8:0] d_o;
  always @(posedge clk) begin
    if (!rst_n) begin d_w <= 1'b0; d_rq <= 1'b0; end
    else begin d_w <= do_w; d_rq <= do_rq; end
    d_k <= iss_k;  d_o <= iss_o;  d_first <= (iss_k == 4'd0);  d_last <= last_chk;
  end
  assign x_idx = xb + d_k;

  // dot
  wire        b_v;
  wire [19:0] b_dot;
  wire [10:0] b_tag;              // {first, last, o}
  dot16_pipe #(.TAGW(11)) u_dot (
    .clk(clk), .rst_n(rst_n), .in_v(d_w), .a(x_data), .b(m_rdata),
    .tag({d_first, d_last, d_o}), .out_v(b_v), .dot(b_dot), .out_tag(b_tag));

  // requant params: an rq_t row = {m(g), s(g), m(g+1), s(g+1)}; folds go into a
  // 4-entry table by group, so a slot is reused only 4 groups later
  reg [31:0] meff [0:3];
  reg [5:0]  seff [0:3];
  reg        f_second;
  reg [31:0] f2_m;  reg [5:0] f2_s;  reg [1:0] f2_g;
  wire        fq_in_v = d_rq | f_second;
  wire [31:0] fq_in_m = d_rq ? m_rdata[31:0]  : f2_m;
  wire [5:0]  fq_in_s = d_rq ? m_rdata[37:32] : f2_s;
  wire [1:0]  fq_in_g = d_rq ? d_o[3:2]       : f2_g;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [63:0] f_p;
  /* verilator lint_on UNUSEDSIGNAL */
  mul32_pipe #(.SIGNED(0)) u_fold (.clk(clk), .a(fq_in_m), .b(r), .p(f_p));

  reg [31:0] fq_raw1, fq_raw2;
  reg [5:0]  fq_s1, fq_s2;
  reg [1:0]  fq_g1, fq_g2;
  reg        fq_vv1, fq_vv2;
  always @(posedge clk) begin
    if (!rst_n) begin f_second <= 1'b0; fq_vv1 <= 1'b0; fq_vv2 <= 1'b0; end
    else begin
      f_second <= d_rq;
      fq_vv1   <= fq_in_v;
      fq_vv2   <= fq_vv1;
    end
    if (d_rq) begin f2_m <= m_rdata[95:64]; f2_s <= m_rdata[101:96]; f2_g <= d_o[3:2] + 2'd1; end
    fq_raw1 <= fq_in_m;  fq_s1 <= fq_in_s;  fq_g1 <= fq_in_g;
    fq_raw2 <= fq_raw1;  fq_s2 <= fq_s1;    fq_g2 <= fq_g1;
    if (fq_vv2) begin
      meff[fq_g2] <= (r == 32'd0) ? fq_raw2 : f_p[62:31];
      seff[fq_g2] <= fq_s2;
    end
  end

  // accumulate
  reg [31:0] acc;
  reg        c_v;
  reg [31:0] c_x;
  reg [8:0]  c_o;
  wire [31:0] sum = (b_tag[10] ? 32'd0 : acc) + {{12{b_dot[19]}}, b_dot};
  always @(posedge clk) begin
    if (b_v) acc <= sum;
    c_x <= sum;  c_o <= b_tag[8:0];
    if (!rst_n) c_v <= 1'b0; else c_v <= b_v && b_tag[9];
  end

  // requant
  wire [1:0]  c_g   = c_o[3:2];
  wire [31:0] rq_m  = rqc ? q      : meff[c_g];
  wire [5:0]  rq_s  = rqc ? r[5:0] : seff[c_g];
  wire        r_v;
  wire [7:0]  r_y;
  wire [8:0]  r_o;
  rq_pipe #(.TAGW(9)) u_rq (
    .clk(clk), .rst_n(rst_n), .in_v(c_v && !amax), .x(c_x), .m(rq_m), .s(rq_s),
    .relu(relu), .tag(c_o), .out_v(r_v), .y(r_y), .out_tag(r_o));

  // argmax
  reg [31:0] best;
  reg [8:0]  best_o;
  always @(posedge clk) begin
    if (c_v && amax && (c_o == 9'd0 || $signed(c_x) > $signed(best))) begin
      best <= c_x;  best_o <= c_o;
    end
  end

  // output row buffer
  reg  [127:0] obuf;
  wire [7:0]   padb = pad ? 8'h80 : 8'h00;
  reg  [127:0] obuf_n;
  integer i;
  always @(*) begin
    obuf_n = obuf;
    for (i = 0; i < 16; i = i + 1)
      if (r_o[3:0] == i[3:0]) obuf_n[8*i +: 8] = r_y;
  end
  wire        r_rowend = (r_o[3:0] == 4'hF) || (r_o == n_out - 9'd1);
  wire [31:0] t_addr   = y_base + {17'd0, r_o, 6'd0};               // y + 64*o

  // control
  always @(posedge clk) begin
    if (!rst_n) begin
      run <= 1'b0;  done <= 1'b0;  wq_v <= 1'b0;
    end else begin
      done <= 1'b0;
      if (go) begin
        run <= 1'b1;  iss_o <= 9'd0;  iss_k <= 4'd0;  row_ptr <= w_base;
        rq_have <= 1'b0;  fin <= 9'd0;  wq_v <= 1'b0;
        obuf <= {16{b[20] ? 8'h80 : 8'h00}};
      end else if (run) begin
        if (do_rq) rq_have <= 1'b1;
        if (do_w) begin
          if (last_chk) begin
            iss_k   <= 4'd0;
            iss_o   <= iss_o + 9'd1;
            row_ptr <= row_ptr + row_stride;
            if (iss_o[2:0] == 3'd7) rq_have <= 1'b0;
          end else
            iss_k <= iss_k + 4'd1;
        end
        if (do_write) wq_v <= 1'b0;
        if (r_v) begin
          if (tstore) begin
            wq_v <= 1'b1;  wq_addr <= t_addr;  wq_data <= {16{r_y}};
            wq_mask <= 16'd1 << t_addr[3:0];
          end else if (r_rowend) begin
            wq_v <= 1'b1;  wq_addr <= y_base + {23'd0, r_o[8:4], 4'd0};
            wq_data <= obuf_n;  wq_mask <= 16'hFFFF;
            obuf <= {16{padb}};
          end else
            obuf <= obuf_n;
        end
        if ((amax ? c_v : r_v)) fin <= fin + 9'd1;
        if (fin == n_out && !wq_v && !do_write) begin
          run <= 1'b0;  done <= 1'b1;  result <= {23'd0, best_o};
        end
      end
    end
  end
endmodule
