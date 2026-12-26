// wb_overlay.v - Wishbone slave for the Papilio overlay (canonical module)
//
// One 256-byte slot. Connect with SLOT_CONNECT and add the video ports:
//
//   `SLOT_CONNECT(3, wb_overlay, slot3_overlay),
//       .pclk(clk_pixel),
//       .in_r(mix_r), .in_g(mix_g), .in_b(mix_b),
//       .in_de(mix_de), .in_hs(mix_hs), .in_vs(mix_vs),
//       .out_r(phy_r), .out_g(phy_g), .out_b(phy_b),
//       .out_de(phy_de), .out_hs(phy_hs), .out_vs(phy_vs),
//       .act(1'b0), .act_wr(1'b0),
//       .led_out(led_activity) );
//
// Register map (byte offsets, 32-bit aligned):
//   0x00 ID          RO  0x4F564C01 ("OVL", version 1)
//   0x04 CTRL        RW  [1:0] status mode (0 Off, 1 On activity, 2 Always)
//                        [4]   debug panel on
//                        [8]   drive led_out from the activity light
//   0x08 STATUS      RW  [0]   activity            [1] write activity
//                        [2]   saved pulse (write 1, reads 0)
//                        [15:8]  progress (0 = no bar)
//                        [23:16] error code (0 = none)
//   0x0C DEBUG_BITS  RW  [15:0] bits shown in the debug panel
//   0x10 FRAME       RO  frame counter
//   0x14 LABEL       WO  {index[19:16], char1[15:8], char0[7:0]} sets one bit label
//   0x18-0x7F        RO  reserved, read 0
//   0x80-0xFF TEXT   WO  text window: 8-bit writes at any byte address, or
//                        32-bit little-endian words (lowest address in [7:0]):
//                        0x80-0x9F status line, 0xA0-0xBF debug line 0,
//                        0xC0-0xDF debug line 1, 0xE0-0xFF debug line 2
//
// Hardware activity (act, act_wr) is ORed with the STATUS bits, so a design
// can feed its own activity signals and still use the register.
//
// SPDX-License-Identifier: MIT

module wb_overlay #(
    parameter SCALE_SHIFT   = 1,
    parameter HOLD_FRAMES   = 120,
    parameter LED_HOLD_CLKS = 1350000,
    parameter FONT_FILE     = "overlay_font.hex"
) (
    input  wire        clk,
    input  wire        rst,

    input  wire [15:0] wb_adr_i,
    input  wire [31:0] wb_dat_i,
    output reg  [31:0] wb_dat_o,
    input  wire [3:0]  wb_sel_i,
    input  wire        wb_we_i,
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    output reg         wb_ack_o,

    input  wire        act,
    input  wire        act_wr,
    output wire        led_out,

    input  wire        pclk,
    input  wire [7:0]  in_r,
    input  wire [7:0]  in_g,
    input  wire [7:0]  in_b,
    input  wire        in_de,
    input  wire        in_hs,
    input  wire        in_vs,
    output wire [7:0]  out_r,
    output wire [7:0]  out_g,
    output wire [7:0]  out_b,
    output wire        out_de,
    output wire        out_hs,
    output wire        out_vs
);

    localparam [31:0] OVL_ID = 32'h4F564C01;

    reg [1:0]  status_mode;
    reg        debug_on;
    reg        led_en;
    reg        st_act, st_wr;
    reg        saved_pulse;
    reg [7:0]  progress, error_code;
    reg [15:0] debug_bits;

    reg [3:0]  txt_we;
    reg [5:0]  txt_waddr;
    reg [31:0] txt_wdata;

    wire [31:0] frame_count;
    wire        led_activity;

    wire       cyc   = wb_cyc_i & wb_stb_i & ~wb_ack_o;
    wire [7:0] off   = wb_adr_i[7:0];
    wire       is_tx = off[7];

    always @(posedge clk) begin
        if (rst) begin
            wb_ack_o    <= 1'b0;
            wb_dat_o    <= 32'd0;
            status_mode <= 2'd0;
            debug_on    <= 1'b0;
            led_en      <= 1'b0;
            st_act      <= 1'b0;
            st_wr       <= 1'b0;
            saved_pulse <= 1'b0;
            progress    <= 8'd0;
            error_code  <= 8'd0;
            debug_bits  <= 16'd0;
            txt_we      <= 4'd0;
            txt_waddr   <= 6'd0;
            txt_wdata   <= 32'd0;
        end else begin
            wb_ack_o    <= cyc;
            saved_pulse <= 1'b0;
            txt_we      <= 4'd0;

            if (cyc && wb_we_i) begin
                if (is_tx) begin
                    // text window 0x80-0xFF maps to text bytes 0x00-0x7F
                    // The SPI bridge sends 8-bit writes in the low lane with
                    // sel = 0001 at any byte address, 16-bit in the low half
                    // with sel = 0011; 32-bit writes are little-endian words.
                    txt_waddr <= {1'b0, off[6:2]};
                    case (wb_sel_i)
                        4'b0001: begin
                            txt_we    <= 4'b0001 << off[1:0];
                            txt_wdata <= {4{wb_dat_i[7:0]}};
                        end
                        4'b0011: begin
                            txt_we    <= off[1] ? 4'b1100 : 4'b0011;
                            txt_wdata <= {2{wb_dat_i[15:0]}};
                        end
                        default: begin
                            txt_we    <= wb_sel_i;
                            txt_wdata <= wb_dat_i;
                        end
                    endcase
                end else begin
                    case (off[6:2])
                        5'h01: begin                                   // CTRL
                            if (wb_sel_i[0]) begin
                                status_mode <= wb_dat_i[1:0];
                                debug_on    <= wb_dat_i[4];
                            end
                            if (wb_sel_i[1]) led_en <= wb_dat_i[8];
                        end
                        5'h02: begin                                   // STATUS
                            if (wb_sel_i[0]) begin
                                st_act      <= wb_dat_i[0];
                                st_wr       <= wb_dat_i[1];
                                saved_pulse <= wb_dat_i[2];
                            end
                            if (wb_sel_i[1]) progress   <= wb_dat_i[15:8];
                            if (wb_sel_i[2]) error_code <= wb_dat_i[23:16];
                        end
                        5'h03: begin                                   // DEBUG_BITS
                            if (wb_sel_i[0]) debug_bits[7:0]  <= wb_dat_i[7:0];
                            if (wb_sel_i[1]) debug_bits[15:8] <= wb_dat_i[15:8];
                        end
                        5'h05: begin                                   // LABEL
                            // label i lives at text byte 0x80 + 2i
                            txt_waddr <= 6'h20 + {3'd0, wb_dat_i[19:17]};
                            txt_we    <= wb_dat_i[16] ? 4'b1100 : 4'b0011;
                            txt_wdata <= {wb_dat_i[15:0], wb_dat_i[15:0]};
                        end
                        default: ;
                    endcase
                end
            end

            if (cyc && !wb_we_i) begin
                case (off)
                    8'h00:   wb_dat_o <= OVL_ID;
                    8'h04:   wb_dat_o <= {23'd0, led_en, 3'd0, debug_on, 2'd0, status_mode};
                    8'h08:   wb_dat_o <= {8'd0, error_code, progress, 5'd0, 1'b0, st_wr, st_act};
                    8'h0C:   wb_dat_o <= {16'd0, debug_bits};
                    8'h10:   wb_dat_o <= frame_count;
                    default: wb_dat_o <= 32'd0;
                endcase
            end
        end
    end

    assign led_out = led_en & led_activity;

    overlay_core #(
        .SCALE_SHIFT  (SCALE_SHIFT),
        .HOLD_FRAMES  (HOLD_FRAMES),
        .LED_HOLD_CLKS(LED_HOLD_CLKS),
        .FONT_FILE    (FONT_FILE)
    ) u_core (
        .hclk        (clk),
        .hrst        (rst),
        .status_mode (status_mode),
        .debug_on    (debug_on),
        .act         (act | st_act),
        .act_wr      (act_wr | st_wr),
        .saved       (saved_pulse),
        .progress    (progress),
        .error_code  (error_code),
        .debug_bits  (debug_bits),
        .txt_we      (txt_we),
        .txt_waddr   (txt_waddr),
        .txt_wdata   (txt_wdata),
        .led_activity(led_activity),
        .frame_count (frame_count),
        .pclk        (pclk),
        .in_r(in_r), .in_g(in_g), .in_b(in_b),
        .in_de(in_de), .in_hs(in_hs), .in_vs(in_vs),
        .out_r(out_r), .out_g(out_g), .out_b(out_b),
        .out_de(out_de), .out_hs(out_hs), .out_vs(out_vs)
    );

endmodule
