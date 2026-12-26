# AI skill: papilio_overlay

Library-specific notes. For general Papilio development, simulation, testing and VCD analysis, see `papilio_dev_tools/AI_SKILL.md` and `papilio_dev_tools/docs/`.

## Purpose and architecture

Draws an optional status strip (top right) and debug panel (top left) over an RGB888 pixel stream. Three gateware layers:

- `overlay_core.v`: the renderer. Two clock domains: `hclk` (controls, text writes, activity, LED) and `pclk` (video). Pipeline of 4 pixel clocks: p0 input + x/y counters, p1 text buffer read, p2 font ROM read, out = mix. Controls are 2-FF synchronised and sampled at frame start; counters cross in Gray code.
- `wb_overlay.v`: canonical Wishbone slave (one slot) for library projects.
- `retrocade_overlay.v`: core adapter; settings from FPGA Companion ids `s` (0/1/2) and `d` (0/1) via the core's `sysctrl.v`; copies `TEXT_FILE` into the text buffer after reset.

## Register map

| Offset | Name | Access | Bits |
|---|---|---|---|
| 0x00 | ID | RO | `0x4F564C01` |
| 0x04 | CTRL | RW | [1:0] status mode, [4] debug on, [8] LED mirror |
| 0x08 | STATUS | RW | [0] act, [1] write act, [2] saved pulse, [15:8] progress, [23:16] error |
| 0x0C | DEBUG_BITS | RW | [15:0] |
| 0x10 | FRAME | RO | frame counter |
| 0x14 | LABEL | WO | `{index[19:16], char1[15:8], char0[7:0]}` |
| 0x80-0xFF | TEXT | WO | status line, debug lines 0-2 (32 bytes each) |

Text buffer inside `overlay_core` (byte addresses): 0x00 status, 0x20/0x40/0x60 debug lines, 0x80-0x9F labels. The Wishbone TEXT window maps 0x80-0xFF onto text bytes 0x00-0x7F; LABEL writes text byte 0x80 + 2 x index.

## Firmware patterns

- Keep a shadow of CTRL and STATUS in the class (`_ctrl`, `_status`) and write the whole register; `saved()` writes STATUS with bit 2 set once, the shadow never holds it.
- Text goes as 32-bit little-endian words (8 writes per line). Single-byte writes also work: the SPI bridge puts 8-bit data in the low lane with sel = 0001 at any byte address, and `wb_overlay` moves it to the right lane.

## Adding a register

1. Pick a free offset in 0x18-0x7F (32-bit aligned).
2. Add it to the write `case (off[6:2])` and read `case (off)` in `wb_overlay.v`.
3. Add the `REG_` constant and a method in `PapilioOverlay.h/.cpp`; add a CLI command if it's user-facing.
4. Update this file, `gateware/README.md` and `README.md`; add a check to `tests/sim/tb_wb_overlay.v`.

## Adding something to the picture

Work in `overlay_core.v` stage p0 -> p1 (`always @*` block that sets `src_c`, `baddr_c`, `lit_c`): pick a region from `x0`/`y0`, choose a source (`SRC_BUF` text buffer, `SRC_LIT` computed character, `SRC_DOT`), and carry any flag through p1 and p2 to the mixer. Keep every path at the same latency. Check by running `tb_wb_overlay` and opening `frame_on.ppm`.

## Using it in a Retrocade core

1. Add `if(id == "s") ...` and `if(id == "d") ...` registers to the core's `sysctrl.v` (lowercase ids are unused by all cores checked so far; check before adding to a new core).
2. Instantiate `retrocade_overlay` before Companion's OSD mixer; expand 5-bit colour as `{c, c[4:2]}`.
3. Make the text file: `python tools/make_text_hex.py -o overlay_text.hex --line0 "<core> <version> <git hash>" --labels "SD,LD,..."`.
4. Set `LED_HOLD_CLKS` to 50 ms of the core clock (must be longer than one frame).
5. Pick 16 `debug_bits` that matter for bring-up (PLL lock, SDRAM ready, reset, loader state).

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| ID reads 0 or 0xDEADBEEF | wrong slot base address, or the module isn't in the design |
| FRAME doesn't move | no video on `pclk`/`in_vs`, or `pclk` not running |
| Picture shifted or tearing at the edges | sync not delayed with the pixels: use all six `out_*` signals together |
| Strip never shows in "On activity" | `LED_HOLD_CLKS` shorter than a frame, so the per-frame sample misses short pulses |
| Strip overlaps the panel | picture narrower than 952 px with the panel off: expected; with it on the strip moves below |
| Text garbled | 32-bit text words not little-endian (first character must be in [7:0]) |
