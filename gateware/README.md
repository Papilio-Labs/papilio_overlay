# papilio_overlay gateware

| File | What it is |
|---|---|
| `wb_overlay.v` | **Canonical module.** Wishbone slave, one 256-byte slot, wrapping `overlay_core`. |
| `overlay_core.v` | Bus-less renderer: status strip, debug panel, font ROM, text buffer, mixer. |
| `retrocade_overlay.v` | Adapter for Retrocade cores (no bus): FPGA Companion ids `s`/`d`, SD activity. |
| `overlay_font.hex` | 8x8 font, code points 0x00-0x7F (public domain, see NOTICE). |
| `constraints/papilio_retrocade.cst` | No pins of its own; notes on routing the LED. |

All files are portable Verilog-2001 with inferred memories and no vendor IP. They build with Gowin EDA and with the open-source flow (Yosys `synth_gowin`, nextpnr-himbaechel, Apicula).

## Where it goes in the video path

The overlay takes an RGB888 stream with DE, HS and VS and returns the same stream with the overlay mixed in, **4 pixel clocks later on every signal, sync included**. x/y are counted from DE and VS, so any sync polarity works.

- **Library projects:** between `papilio_wishbone_hdmi`'s video mode mux and `hdmi_phy_720p` (the `rgb_*` signals in `video_top_modular.v`).
- **Retrocade cores:** between the core's picture and Companion's OSD mixer, so the OSD menu draws on top.

## Instantiation (library project)

```verilog
`SLOT_CONNECT(3, wb_overlay, slot3_overlay),
    .act(1'b0), .act_wr(1'b0), .led_out(led_activity),
    .pclk(clk_pixel),
    .in_r(vid_r), .in_g(vid_g), .in_b(vid_b),
    .in_de(vid_de), .in_hs(vid_hs), .in_vs(vid_vs),
    .out_r(phy_r), .out_g(phy_g), .out_b(phy_b),
    .out_de(phy_de), .out_hs(phy_hs), .out_vs(phy_vs) );
```

`act` / `act_wr` let the design feed its own activity (for example an SD controller's busy line); they are ORed with the STATUS register bits.

## Instantiation (Retrocade core)

```verilog
// sysctrl.v: two new value ids from FPGA Companion
//   if(id == "s") overlay_status <= data_in[1:0];
//   if(id == "d") overlay_debug  <= data_in[0];

retrocade_overlay #(
    .LED_HOLD_CLKS(32'd1_600_000),          // 50 ms of the core clock
    .TEXT_FILE("overlay_text.hex")          // from tools/make_text_hex.py
) overlay (
    .clk(clk_sys), .rst(reset),
    .status_mode(overlay_status), .debug_on(overlay_debug),
    .sd_busy(sd_busy), .sd_wr(sd_wr), .loading(loading), .saved(1'b0),
    .progress(8'd0), .error_code(8'd0),
    .debug_bits({pll_lock, sdram_ready, ...}),
    .txt_we(4'd0), .txt_waddr(6'd0), .txt_wdata(32'd0),
    .led_activity(led_disk),
    .pclk(clk_pixel),
    .in_r({core_r, core_r[4:2]}), .in_g({core_g, core_g[4:2]}), .in_b({core_b, core_b[4:2]}),
    .in_de(core_de), .in_hs(core_hs), .in_vs(core_vs),
    .out_r(ovl_r), .out_g(ovl_g), .out_b(ovl_b),
    .out_de(ovl_de), .out_hs(ovl_hs), .out_vs(ovl_vs) );
```

An older Companion never sends `s` or `d`, so the overlays stay off.

## Register map (`wb_overlay`, byte offsets in the slot)

| Offset | Name | Access | Bits |
|---|---|---|---|
| 0x00 | ID | RO | `0x4F564C01` ("OVL", version 1) |
| 0x04 | CTRL | RW | [1:0] status mode: 0 Off, 1 On activity, 2 Always. [4] debug panel on. [8] drive `led_out` from the activity light |
| 0x08 | STATUS | RW | [0] activity. [1] write activity. [2] saved pulse (write 1, reads 0). [15:8] progress, 0 hides the bar. [23:16] error code, 0 = none |
| 0x0C | DEBUG_BITS | RW | [15:0] bits drawn as green (1) / red (0) cells |
| 0x10 | FRAME | RO | frame counter (crosses clock domains in Gray code) |
| 0x14 | LABEL | WO | `{index[19:16], char1[15:8], char0[7:0]}`: 2-character label of one bit; char0 is the left character |
| 0x18-0x7F | | RO | reserved, read 0 |
| 0x80-0x9F | TEXT status | WO | status line, 24 characters shown |
| 0xA0-0xBF | TEXT line 0 | WO | debug line 0, 32 characters |
| 0xC0-0xDF | TEXT line 1 | WO | debug line 1 |
| 0xE0-0xFF | TEXT line 2 | WO | debug line 2 |

Text accepts 8-bit writes at any byte address (the SPI bridge sends them in the low lane with sel = 0001) or 32-bit little-endian words (first character in [7:0]).

## What is drawn (SCALE_SHIFT = 1, 16x16 pixel cells)

- **Status strip**, top right, 400 x 16 px plus a 4 px border: activity dot (grey idle, green active, amber write, cyan saved, red error), then 24 characters. With an error code the first cells show `E` and the code in hex. A 2 px progress bar runs under the text. On pictures narrower than 952 px (cores at 640 or 720 wide) it moves under the debug panel while the panel is on.
- **Debug panel**, top left, 512 x 80 px plus border: debug lines 0-2, a row of 16 labelled bit cells, and `FRM` frame counter, `RD`/`WR` activity counts.
- Backgrounds are 50% dithered so the picture stays visible.

## Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `SCALE_SHIFT` | 1 | glyph scale 1 << n (0, 1, 2) |
| `HOLD_FRAMES` | 120 | "On activity" stays visible this many frames after activity (about 2 s at 60 Hz) |
| `LED_HOLD_CLKS` | 1350000 | activity stretch, 50 ms of `hclk` (27 MHz). Must be longer than one frame |
| `FONT_FILE` | `overlay_font.hex` | font init file |
| `TEXT_FILE` (adapter) | "" | initial text (core name, build, labels) |

## Resources (Yosys `synth_gowin -family gw2a`, Dec 26 2026)

| Top | LUT4 equiv. | ALU | FF | Block RAM | LUT RAM |
|---|---|---|---|---|---|
| `wb_overlay` | about 1,000 | 532 | about 800 | 1 (font) | 24 RAM16SDP4 (text) |
| `retrocade_overlay` | about 830 | 507 | about 600 | 1 (font) | 24 RAM16SDP4 (text) |

Most ALUs are the geometry comparators; shrinking those is a follow-up before the fullest cores. Not yet built with nextpnr or Gowin EDA, so timing is unchecked.

## Simulation

See `tests/sim/README.md`.
