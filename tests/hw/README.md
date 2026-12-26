# papilio_overlay hardware tests

PlatformIO Unity test. Needs a Papilio Retrocade running a template FPGA design with `papilio_wishbone_hdmi` and `wb_overlay` in slot 3 (base 0x0300), HDMI connected, and the SPI pins of the project template (set `OVERLAY_TEST_CS` if the chip select differs).

```
cd tests/hw
pio test -e esp32
```

Checks: the ID register, CTRL read-back, the frame counter running near 60 Hz, and 3 seconds of both overlays with text for a visual check (watch the screen or the HDMI capture). See `papilio_dev_tools/INTEGRATION_PATTERNS.md` for workspace setups.
