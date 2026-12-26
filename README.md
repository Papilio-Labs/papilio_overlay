# papilio_overlay

An optional **status strip** and **debug panel** drawn over the HDMI picture, for Papilio library and template projects and for Papilio Retrocade cores.

- **Status overlay** (top right, for users): activity light, a status line, a progress bar and error codes. Modes: Off, On activity (shown while busy and about 2 s after), Always.
- **Debug overlay** (top left, for development and videos): three text lines, 16 labelled debug bits as green/red cells, frame counter and read/write activity counts. Modes: Off, On.

Both are off by default. The library builds with Gowin EDA and with the open-source tools, and uses no vendor IP.

![Both overlays in simulation](docs/frame_on_top.png)

## Two ways to use it

| Where | How it's switched | Gateware |
|---|---|---|
| Library / template project | firmware API, `overlay` Papilio OS commands (MCP tools later) | `wb_overlay` in a Wishbone slot, between the video source and the HDMI PHY |
| Retrocade core | FPGA Companion menu, value ids `s` and `d` | `retrocade_overlay`, before Companion's OSD mixer |

## Firmware API

```cpp
#include <PapilioOverlay.h>

PapilioOverlay overlay(0x0300);            // slot 3

void setup() {
    // after fpgaSPI.begin(...) and wishboneInit(&fpgaSPI, cs), as in the template
    overlay.begin();                       // false if the gateware isn't there
    overlay.status(PapilioOverlay::STATUS_ACTIVITY);
    overlay.print(PapilioOverlay::LINE_STATUS, "Loading demo");
    overlay.progress(128);
    overlay.debug(true);
    overlay.print(PapilioOverlay::LINE_DEBUG0, "my debug line");
    overlay.label(0, "HB");
    overlay.debugBits(0x0001);
}
```

| Call | What it does |
|---|---|
| `begin()` | checks the ID register, turns both overlays off, clears the text |
| `isPresent()` | true if the ID register reads `0x4F564C01` |
| `status(mode)` | `STATUS_OFF`, `STATUS_ACTIVITY` or `STATUS_ALWAYS` |
| `debug(on)` | debug panel on or off |
| `ledMirror(on)` | drive `led_out` from the activity light |
| `print(line, text)` | `LINE_STATUS` (24 characters shown) or `LINE_DEBUG0..2` (32) |
| `clear()` | blank all four text lines |
| `activity(active, write)` | activity level; `write` makes the dot amber |
| `saved()` | mark a finished save (cyan dot) |
| `progress(value)` | 0 hides the bar, 1-255 sets its length |
| `error(code)` | non-zero shows the strip in red with the code, in any mode but Off |
| `debugBits(bits)` | the 16 bit cells |
| `label(index, text)` | 2-character label for bit 0-15 |
| `frameCount()` | frames drawn since power-up |

## Papilio OS commands

Set `-DENABLE_PAPILIO_OS` in the project's `build_flags` (papilio-project-template already does), not as a `#define` in the sketch, so the library's own files see it too. Create `PapilioOverlayOS overlayOS(&overlay);` (it registers itself), call `PapilioOS.begin()` in `setup()` and `PapilioOS.handle()` in `loop()`.

```
overlay status off|activity|always
overlay debug on|off
overlay print status|0|1|2 <text>
overlay clear
overlay info
overlay help
overlay tutorial
```

Without `ENABLE_PAPILIO_OS` none of the plugin code is compiled and there is no dependency on `papilio_os`.

## Gateware

See [gateware/README.md](gateware/README.md) for where it goes in the video path, instantiation for both kinds of design, the register map, parameters and resource use.

## Tests

- Simulation: `python tests/sim/run_all_sims.py` (see [tests/sim/README.md](tests/sim/README.md)).
- Hardware: `tests/hw` (PlatformIO Unity test against a board running a template design with the overlay in slot 3).

## Status

Version 0.1.0, first cut. Both simulation testbenches pass and Yosys synthesizes it for the GW2A-18. It has not yet been placed and routed, timed, or run on a board. Spec: OpenSpec change `add-papilio-overlay` in dev_wishbone_bus.

## Licence

MIT (see LICENSE). The font is public domain (see NOTICE).
