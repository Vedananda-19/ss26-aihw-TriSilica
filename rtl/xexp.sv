// XEXP: exponential lookup for softmax, 16 lanes.  (combinational)
//   d = s32(m) - v.b[i]                (exact: needs 33 bits)
//   out.b[i] = EXP_LUT[clamp(d, 0, 255)]   (UNSIGNED byte 0..255)
//
// EXP_LUT[d] = round(255 * exp(-d/16)), frozen in ISA_SPEC section 6. Entries 100..255 are 0.
// Hardware: 16 x (33-bit subtractor + clamp + 256-entry ROM). The ROM is only a big
// combinational case statement; synthesis turns it into gates.
module xexp (
  input  wire [127:0] v,
  input  wire [31:0]  m,       // normally the row maximum from XMAX
  output reg  [127:0] out
);
  // ---- the frozen table (ISA_SPEC section 6) ----
  function [7:0] exp_lut;
    input [7:0] d;
    begin
      case (d)
        8'd0:  exp_lut = 8'd255; 8'd1:  exp_lut = 8'd240; 8'd2:  exp_lut = 8'd225; 8'd3:  exp_lut = 8'd211;
        8'd4:  exp_lut = 8'd199; 8'd5:  exp_lut = 8'd187; 8'd6:  exp_lut = 8'd175; 8'd7:  exp_lut = 8'd165;
        8'd8:  exp_lut = 8'd155; 8'd9:  exp_lut = 8'd145; 8'd10: exp_lut = 8'd136; 8'd11: exp_lut = 8'd128;
        8'd12: exp_lut = 8'd120; 8'd13: exp_lut = 8'd113; 8'd14: exp_lut = 8'd106; 8'd15: exp_lut = 8'd100;
        8'd16: exp_lut = 8'd94;  8'd17: exp_lut = 8'd88;  8'd18: exp_lut = 8'd83;  8'd19: exp_lut = 8'd78;
        8'd20: exp_lut = 8'd73;  8'd21: exp_lut = 8'd69;  8'd22: exp_lut = 8'd64;  8'd23: exp_lut = 8'd61;
        8'd24: exp_lut = 8'd57;  8'd25: exp_lut = 8'd53;  8'd26: exp_lut = 8'd50;  8'd27: exp_lut = 8'd47;
        8'd28: exp_lut = 8'd44;  8'd29: exp_lut = 8'd42;  8'd30: exp_lut = 8'd39;  8'd31: exp_lut = 8'd37;
        8'd32: exp_lut = 8'd35;  8'd33: exp_lut = 8'd32;  8'd34: exp_lut = 8'd30;  8'd35: exp_lut = 8'd29;
        8'd36: exp_lut = 8'd27;  8'd37: exp_lut = 8'd25;  8'd38: exp_lut = 8'd24;  8'd39: exp_lut = 8'd22;
        8'd40: exp_lut = 8'd21;  8'd41: exp_lut = 8'd20;  8'd42: exp_lut = 8'd18;  8'd43: exp_lut = 8'd17;
        8'd44: exp_lut = 8'd16;  8'd45: exp_lut = 8'd15;  8'd46: exp_lut = 8'd14;  8'd47: exp_lut = 8'd14;
        8'd48: exp_lut = 8'd13;  8'd49: exp_lut = 8'd12;  8'd50: exp_lut = 8'd11;  8'd51: exp_lut = 8'd11;
        8'd52: exp_lut = 8'd10;  8'd53: exp_lut = 8'd9;   8'd54: exp_lut = 8'd9;   8'd55: exp_lut = 8'd8;
        8'd56: exp_lut = 8'd8;   8'd57: exp_lut = 8'd7;   8'd58: exp_lut = 8'd7;   8'd59: exp_lut = 8'd6;
        8'd60: exp_lut = 8'd6;   8'd61: exp_lut = 8'd6;   8'd62: exp_lut = 8'd5;   8'd63: exp_lut = 8'd5;
        8'd64: exp_lut = 8'd5;   8'd65: exp_lut = 8'd4;   8'd66: exp_lut = 8'd4;   8'd67: exp_lut = 8'd4;
        8'd68: exp_lut = 8'd4;   8'd69: exp_lut = 8'd3;   8'd70: exp_lut = 8'd3;   8'd71: exp_lut = 8'd3;
        8'd72: exp_lut = 8'd3;   8'd73: exp_lut = 8'd3;   8'd74: exp_lut = 8'd2;   8'd75: exp_lut = 8'd2;
        8'd76: exp_lut = 8'd2;   8'd77: exp_lut = 8'd2;   8'd78: exp_lut = 8'd2;   8'd79: exp_lut = 8'd2;
        8'd80: exp_lut = 8'd2;   8'd81: exp_lut = 8'd2;   8'd82: exp_lut = 8'd2;
        8'd83, 8'd84, 8'd85, 8'd86, 8'd87, 8'd88, 8'd89, 8'd90, 8'd91,
        8'd92, 8'd93, 8'd94, 8'd95, 8'd96, 8'd97, 8'd98, 8'd99:   exp_lut = 8'd1;
        default: exp_lut = 8'd0;          // 100..255
      endcase
    end
  endfunction

  integer i;
  reg signed [32:0] d;        // 33 bits: m (-2^31..2^31-1) minus a byte (-128..127)
  reg        [7:0]  idx;

  always @(*) begin
    for (i = 0; i < 16; i = i + 1) begin
      d = {m[31], m} - {{25{v[8*i+7]}}, v[8*i +: 8]};   // both sign-extended to 33 bits
      if      (d < 33'sd0)   idx = 8'd0;                 // clamp low
      else if (d > 33'sd255) idx = 8'd255;               // clamp high
      else                   idx = d[7:0];
      out[8*i +: 8] = exp_lut(idx);
    end
  end
endmodule
