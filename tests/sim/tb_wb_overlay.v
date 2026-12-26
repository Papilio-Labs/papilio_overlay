// tb_wb_overlay.v - simulation test for wb_overlay / overlay_core
//
// Checks: ID register, pass-through with fixed latency when off, both
// overlays drawn when on, "On activity" hold timing, FRAME counter, and
// writes frame_on.ppm (a 1280x720 frame with both overlays) for a visual check.
`timescale 1ns/1ps

module tb_wb_overlay;
    // Short frames keep the sim fast: 1280x720 active, little blanking
    localparam H_ACT = 1280, H_TOT = 1300, V_ACT = 720, V_TOT = 724;
    localparam HOLD  = 3;

    reg clk = 0, pclk = 0, rst = 1;
    always #18.5 clk = ~clk;    // 27 MHz
    always #6.7  pclk = ~pclk;  // about 74.6 MHz

    // ---------------- Wishbone master ----------------
    reg  [15:0] adr = 0; reg [31:0] dwr = 0; reg [3:0] sel = 0;
    reg  we = 0, cyc = 0, stb = 0;
    wire [31:0] drd; wire ack;

    task wb_write(input [15:0] a, input [31:0] d, input [3:0] s);
        begin
            @(posedge clk); adr <= a; dwr <= d; sel <= s; we <= 1; cyc <= 1; stb <= 1;
            @(posedge clk); while (!ack) @(posedge clk);
            cyc <= 0; stb <= 0; we <= 0;
        end
    endtask
    task wb_read(input [15:0] a, output [31:0] d);
        begin
            @(posedge clk); adr <= a; sel <= 4'hF; we <= 0; cyc <= 1; stb <= 1;
            @(posedge clk); while (!ack) @(posedge clk);
            d = drd; cyc <= 0; stb <= 0;
        end
    endtask
    // Write a string into the text window, one byte per write (like wishboneWrite8)
    task wb_text(input [15:0] base, input [8*32-1:0] s, input integer n);
        integer i; reg [7:0] c;
        begin
            for (i = 0; i < n; i = i + 1) begin
                c = s[8*(n-1-i) +: 8];
                wb_write(base + i, {24'd0, c}, 4'b0001);   // as the SPI bridge sends 8-bit writes
            end
        end
    endtask

    // ---------------- video source ----------------
    reg [11:0] hx = 0, vy = 0;
    always @(posedge pclk) begin
        if (hx == H_TOT - 1) begin hx <= 0; vy <= (vy == V_TOT - 1) ? 0 : vy + 1; end
        else hx <= hx + 1;
    end
    wire       de = (hx < H_ACT) && (vy < V_ACT);
    wire       hs = (hx >= H_ACT + 4) && (hx < H_ACT + 12);
    wire       vs = (vy == V_ACT + 2);
    wire [7:0] ir = de ? hx[9:2] : 8'd0;
    wire [7:0] ig = de ? vy[9:2] : 8'd0;
    wire [7:0] ib = de ? 8'h40   : 8'd0;

    wire [7:0] or_, og, ob; wire ode, ohs, ovs; wire led;
    reg act = 0;

    wb_overlay #(.HOLD_FRAMES(HOLD), .LED_HOLD_CLKS(400000),
                 .FONT_FILE("../../gateware/overlay_font.hex")) dut (
        .clk(clk), .rst(rst),
        .wb_adr_i(adr), .wb_dat_i(dwr), .wb_dat_o(drd), .wb_sel_i(sel),
        .wb_we_i(we), .wb_cyc_i(cyc), .wb_stb_i(stb), .wb_ack_o(ack),
        .act(act), .act_wr(1'b0), .led_out(led),
        .pclk(pclk), .in_r(ir), .in_g(ig), .in_b(ib),
        .in_de(de), .in_hs(hs), .in_vs(vs),
        .out_r(or_), .out_g(og), .out_b(ob),
        .out_de(ode), .out_hs(ohs), .out_vs(ovs));

    // Reference: input delayed by 4 clocks
    reg [26:0] dl0, dl1, dl2, dl3;
    always @(posedge pclk) begin
        dl0 <= {ir, ig, ib, de, hs, vs}; dl1 <= dl0; dl2 <= dl1; dl3 <= dl2;
    end
    wire [26:0] ref_ = dl3;

    // Output position counters
    reg [11:0] ox = 0, oy = 0; reg ode_d = 0, ovs_d = 0;
    always @(posedge pclk) begin
        ode_d <= ode; ovs_d <= ovs;
        if (ode & ~ode_d) ox <= 0; else ox <= ox + 1;
        if (ovs & ~ovs_d) oy <= 0; else if (ode_d & ~ode) oy <= oy + 1;
    end

    // Per-frame statistics
    integer mismatch = 0, dbg_px = 0, st_px = 0, white_dbg = 0, white_st = 0;
    reg counting = 0;
    always @(posedge pclk) if (counting && ode) begin
        if ({or_, og, ob, ode, ohs, ovs} !== ref_) begin
            mismatch = mismatch + 1;
            if (ox < 600 && oy < 100) dbg_px = dbg_px + 1;
            if (ox >= 800 && oy < 40) st_px = st_px + 1;
        end
        if ({or_, og, ob} == 24'hFFFFFF && ox < 600 && oy < 100) white_dbg = white_dbg + 1;
        if ({or_, og, ob} == 24'hFFFFFF && ox >= 800 && oy < 40) white_st = white_st + 1;
    end
    task clear_stats; begin mismatch = 0; dbg_px = 0; st_px = 0; white_dbg = 0; white_st = 0; end endtask

    task wait_frame; begin @(posedge ovs); @(negedge ovs); end endtask

    // PPM dump of one output frame
    integer fd; reg dumping = 0;
    always @(posedge pclk) if (dumping && ode) $fwrite(fd, "%c%c%c", or_, og, ob);

    integer errors = 0;
    reg [31:0] rd, f1, f2;

    initial begin
        repeat (20) @(posedge clk); rst <= 0;
        repeat (60) @(posedge clk);           // let the text buffer settle

        wb_read(16'h0000, rd);
        if (rd !== 32'h4F564C01) begin $display("FAIL: ID = %h", rd); errors = errors + 1; end
        else $display("PASS: ID register");

        // 1. Off: exact pass-through with latency 4
        wait_frame; clear_stats; counting = 1; wait_frame; counting = 0;
        if (mismatch != 0) begin $display("FAIL: pass-through, %0d pixels differ", mismatch); errors = errors + 1; end
        else $display("PASS: pass-through when off (latency 4)");

        // 2. Both on, with text, bits, labels, progress
        wb_text(16'h0080, "LOADING DEMO.D64", 16);
        wb_text(16'h00A0, "PAPILIO OVERLAY V1 TEST", 23);
        // line 1 as 32-bit little-endian words, as PapilioOverlay::print() sends it
        wb_write(16'h00C0, {"E","N","I","L"}, 4'hF);
        wb_write(16'h00C4, {" ",":","1"," "}, 4'hF);
        wb_write(16'h00C8, {"L","L","E","H"}, 4'hF);
        wb_write(16'h00CC, {" "," "," ","O"}, 4'hF);
        wb_text(16'h00E0, "LINE 2: 0123456789", 18);
        wb_write(16'h0014, {12'd0, 4'd0,  "D", "S"}, 4'hF);
        wb_write(16'h0014, {12'd0, 4'd1,  "D", "L"}, 4'hF);
        wb_write(16'h0014, {12'd0, 4'd15, "S", "O"}, 4'hF);
        wb_write(16'h000C, 32'h0000A5C3, 4'hF);
        wb_write(16'h0008, 32'h00008001, 4'hF);  // progress 0x80, activity on
        wb_write(16'h0004, 32'h00000112, 4'hF);  // status Always, debug on, LED on
        wait_frame; wait_frame;
        clear_stats; counting = 1;
        fd = $fopen("frame_on.ppm", "wb"); $fwrite(fd, "P6\n%0d %0d\n255\n", H_ACT, V_ACT);
        dumping = 1; wait_frame; dumping = 0; counting = 0; $fclose(fd);
        $display("     on: %0d changed px (debug %0d, status %0d), white debug %0d, white status %0d",
                 mismatch, dbg_px, st_px, white_dbg, white_st);
        if (white_dbg < 500 || white_st < 300) begin $display("FAIL: overlays not drawn"); errors = errors + 1; end
        else $display("PASS: both overlays drawn (frame_on.ppm)");
        if (mismatch != dbg_px + st_px) begin $display("FAIL: pixels changed outside the overlay areas"); errors = errors + 1; end
        else $display("PASS: nothing changed outside the overlay areas");
        if (!led) begin $display("FAIL: LED not on during activity"); errors = errors + 1; end
        else $display("PASS: activity LED");

        // 3. FRAME counter increments
        wb_read(16'h0010, f1); wait_frame; wait_frame; repeat (10) @(posedge clk); wb_read(16'h0010, f2);
        if (f2 - f1 < 1 || f2 - f1 > 3) begin $display("FAIL: FRAME %0d -> %0d", f1, f2); errors = errors + 1; end
        else $display("PASS: FRAME counter (%0d -> %0d)", f1, f2);

        // 4. On activity: shows after activity, hides HOLD frames later
        wb_write(16'h0008, 32'h00000000, 4'hF);       // activity off, no progress
        wb_write(16'h0004, 32'h00000001, 4'hF);       // status On activity, debug off
        repeat (HOLD + 3) wait_frame;
        clear_stats; counting = 1; wait_frame; counting = 0;
        if (mismatch != 0) begin $display("FAIL: strip visible with no activity (%0d px)", mismatch); errors = errors + 1; end
        else $display("PASS: On activity hidden when idle");
        @(posedge clk) act <= 1; repeat (3) @(posedge clk); act <= 0;
        wait_frame; wait_frame;
        clear_stats; counting = 1; wait_frame; counting = 0;
        if (st_px == 0) begin $display("FAIL: strip not shown after activity"); errors = errors + 1; end
        else $display("PASS: On activity shows after activity (%0d px)", st_px);
        repeat (HOLD + 2) wait_frame;
        clear_stats; counting = 1; wait_frame; counting = 0;
        if (mismatch != 0) begin $display("FAIL: strip still shown after hold (%0d px)", mismatch); errors = errors + 1; end
        else $display("PASS: On activity hides after %0d frames", HOLD);

        // 5. Error forces the strip on, in mode 1
        wb_write(16'h0008, 32'h00420000, 4'hF);
        wait_frame; wait_frame;
        clear_stats; counting = 1; wait_frame; counting = 0;
        if (st_px == 0) begin $display("FAIL: error not shown"); errors = errors + 1; end
        else $display("PASS: error code shows the strip");

        if (errors == 0) $display("ALL TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end

    initial begin #1500000000; $display("FAIL: timeout"); $finish; end
endmodule
