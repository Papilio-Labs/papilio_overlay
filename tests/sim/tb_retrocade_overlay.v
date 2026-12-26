// tb_retrocade_overlay.v - simulation test for the Retrocade core adapter
//
// Checks: TEXT_FILE copied in after reset (word by word), status mode 1
// shows the strip under the panel on SD activity and hides it after the
// hold, debug on draws the panel, and writes frame_core.ppm.
`timescale 1ns/1ps

module tb_retrocade_overlay;
    localparam H_ACT = 640, H_TOT = 660, V_ACT = 360, V_TOT = 364;

    reg clk = 0, pclk = 0, rst = 1;
    always #15.6 clk = ~clk;    // about 32 MHz core clock
    always #6.7  pclk = ~pclk;

    reg [11:0] hx = 0, vy = 0;
    always @(posedge pclk) begin
        if (hx == H_TOT - 1) begin hx <= 0; vy <= (vy == V_TOT - 1) ? 0 : vy + 1; end
        else hx <= hx + 1;
    end
    wire de = (hx < H_ACT) && (vy < V_ACT);
    wire hs = (hx >= H_ACT + 4) && (hx < H_ACT + 12);
    wire vs = (vy == V_ACT + 2);
    // a C64-ish blue screen, 5 bits per channel expanded to 8
    wire [4:0] c5r = 5'd8, c5g = 5'd8, c5b = 5'd26;
    wire [7:0] ir = de ? {c5r, c5r[4:2]} : 8'd0;
    wire [7:0] ig = de ? {c5g, c5g[4:2]} : 8'd0;
    wire [7:0] ib = de ? {c5b, c5b[4:2]} : 8'd0;

    reg [1:0] smode = 0; reg dbg = 0; reg sd_busy = 0;
    wire [7:0] or_, og, ob; wire ode, ohs, ovs, led;

    retrocade_overlay #(.HOLD_FRAMES(4), .LED_HOLD_CLKS(250000),
                        .FONT_FILE("../../gateware/overlay_font.hex"),
                        .TEXT_FILE("tb_text.hex")) dut (
        .clk(clk), .rst(rst), .status_mode(smode), .debug_on(dbg),
        .sd_busy(sd_busy), .sd_wr(1'b0), .loading(1'b0), .saved(1'b0),
        .progress(8'd0), .error_code(8'd0), .debug_bits(16'h00F1),
        .txt_we(4'd0), .txt_waddr(6'd0), .txt_wdata(32'd0),
        .led_activity(led),
        .pclk(pclk), .in_r(ir), .in_g(ig), .in_b(ib), .in_de(de), .in_hs(hs), .in_vs(vs),
        .out_r(or_), .out_g(og), .out_b(ob), .out_de(ode), .out_hs(ohs), .out_vs(ovs));

    reg [11:0] ox = 0, oy = 0; reg ode_d = 0, ovs_d = 0;
    always @(posedge pclk) begin
        ode_d <= ode; ovs_d <= ovs;
        if (ode & ~ode_d) ox <= 0; else ox <= ox + 1;
        if (ovs & ~ovs_d) oy <= 0; else if (ode_d & ~ode) oy <= oy + 1;
    end
    // On this 640-wide picture with the panel on, the strip sits under the
    // panel: panel y 4-91, strip y 96-123 from x 228.
    integer white_dbg = 0, white_st = 0; reg counting = 0;
    always @(posedge pclk) if (counting && ode && {or_, og, ob} == 24'hFFFFFF) begin
        if (oy < 92) white_dbg = white_dbg + 1;
        if (ox >= 228 && oy >= 96 && oy < 124) white_st = white_st + 1;
    end

    // Expected text buffer contents (TEXT_FILE)
    reg [31:0] expect_text [0:39];
    initial $readmemh("tb_text.hex", expect_text);
    integer errors = 0;
    task check_text_buffer;
        integer i, bad; reg [31:0] got;
        begin
            bad = 0;
            for (i = 0; i < 40; i = i + 1) begin
                got = {dut.u_core.lane3[i], dut.u_core.lane2[i], dut.u_core.lane1[i], dut.u_core.lane0[i]};
                if (got !== expect_text[i]) begin
                    if (bad < 4) $display("     text word %0d: got %h, expected %h", i, got, expect_text[i]);
                    bad = bad + 1;
                end
            end
            if (bad != 0) begin $display("FAIL: %0d text words differ from TEXT_FILE", bad); errors = errors + 1; end
            else $display("PASS: text buffer matches TEXT_FILE (status line, debug lines, labels)");
        end
    endtask
    task wait_frame; begin @(posedge ovs); @(negedge ovs); end endtask
    task count_frame; begin white_dbg = 0; white_st = 0; counting = 1; wait_frame; counting = 0; end endtask

    integer fd; reg dumping = 0;
    always @(posedge pclk) if (dumping && ode) $fwrite(fd, "%c%c%c", or_, og, ob);

    initial begin
        repeat (10) @(posedge clk); rst <= 0;
        repeat (100) @(posedge clk);
        check_text_buffer;

        // Older Companion: nothing sent, nothing drawn
        wait_frame; count_frame;
        if (white_dbg + white_st != 0) begin $display("FAIL: drawn while off"); errors = errors + 1; end
        else $display("PASS: off by default");

        // Companion sends s=1, d=1; then the core reads the SD card
        smode <= 2'd1; dbg <= 1'b1;
        repeat (2) wait_frame;
        @(posedge clk) sd_busy <= 1; repeat (2000) @(posedge clk); sd_busy <= 0;
        wait_frame;
        fd = $fopen("frame_core.ppm", "wb"); $fwrite(fd, "P6\n%0d %0d\n255\n", H_ACT, V_ACT);
        white_dbg = 0; white_st = 0; counting = 1; dumping = 1; wait_frame; dumping = 0; counting = 0; $fclose(fd);
        $display("     white debug %0d, white status %0d", white_dbg, white_st);
        if (white_dbg < 1000) begin $display("FAIL: debug panel missing"); errors = errors + 1; end
        else $display("PASS: debug panel drawn (frame_core.ppm)");
        if (white_st < 200) begin $display("FAIL: status strip not shown under the panel on SD activity"); errors = errors + 1; end
        else $display("PASS: status strip under the panel on SD activity");

        repeat (8) wait_frame; count_frame;
        if (white_st != 0) begin $display("FAIL: strip still shown %0d px after the hold", white_st); errors = errors + 1; end
        else $display("PASS: strip hides after the hold, panel stays (%0d px)", white_dbg);
        smode <= 2'd0; dbg <= 1'b0; repeat (2) wait_frame; count_frame;
        if (white_dbg + white_st != 0) begin $display("FAIL: still drawn after Companion turned both off"); errors = errors + 1; end
        else $display("PASS: both off again");

        if (errors == 0) $display("ALL TESTS PASSED"); else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
    initial begin #800000000; $display("FAIL: timeout"); $finish; end
endmodule
