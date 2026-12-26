# papilio_overlay simulation tests

| Testbench | Checks |
|---|---|
| `tb_wb_overlay.v` | ID register; exact pass-through with 4-clock latency when off; both overlays drawn and nothing changed outside them; activity LED; FRAME counter; On activity shows then hides; error code shows the strip; 8-bit and 32-bit text writes. Writes `frame_on.ppm` (1280x720). |
| `tb_retrocade_overlay.v` | Off by default (older Companion); `TEXT_FILE` text loaded after reset; status strip on SD activity with `s=1`; debug panel with `d=1`; both off again. Writes `frame_core.ppm` (640x360, strip under the panel). |

Run all of them from this folder:

```
python run_all_sims.py
```

It uses Icarus Verilog (OSS CAD Suite on Windows, through `papilio_dev_tools` when it's in the workspace). `tb_wb_overlay` simulates about 25 short frames and takes about 5 minutes; `tb_retrocade_overlay` about 1 minute. Open the `.ppm` frames in any image viewer to check the drawing by eye.

`tb_text.hex` is made with `../../tools/make_text_hex.py`.
