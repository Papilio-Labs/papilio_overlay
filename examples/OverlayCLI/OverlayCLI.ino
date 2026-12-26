/*
 * PapilioOverlay CLI example
 *
 * Shows a status strip and a debug panel over the HDMI picture, from the
 * API and from Papilio OS commands.
 *
 * Hardware: Papilio Retrocade with a template FPGA design that has
 * papilio_wishbone_hdmi and wb_overlay in slot 3 (base 0x0300).
 *
 * Build: in papilio-project-template, add this library to lib_deps. The
 * template's platformio.ini already sets -DENABLE_PAPILIO_OS in build_flags,
 * which must be project-wide (not a #define in this sketch) so that
 * PapilioOverlayOS.cpp is compiled with it too. Without that flag the
 * example still runs, using the API only.
 */

#include <Arduino.h>
#include <WishboneSPI.h>
#include <PapilioOverlay.h>

#ifdef ENABLE_PAPILIO_OS
#include <PapilioOS.h>
#include <PapilioOverlayOS.h>
#endif

namespace {
// ESP32-S3 to FPGA SPI link, as in papilio-project-template's main.cpp
// (the one Retrocade pin map is still decision D1 in the library plan)
constexpr int kSpiClock = 1;
constexpr int kSpiMiso = 4;
constexpr int kSpiMosi = 2;
constexpr int kSpiChipSelect = 3;

SPIClass fpgaSPI;
}

PapilioOverlay overlay(0x0300);

#ifdef ENABLE_PAPILIO_OS
PapilioOverlayOS overlayOS(&overlay);    // registers the "overlay" commands
#endif

void setup() {
    Serial.begin(115200);
    delay(1000);

    fpgaSPI.begin(kSpiClock, kSpiMiso, kSpiMosi, kSpiChipSelect);
    wishboneInit(&fpgaSPI, kSpiChipSelect);

#ifdef ENABLE_PAPILIO_OS
    PapilioOS.begin();
#endif

    if (!overlay.begin()) {
        Serial.println("Overlay not found: check the slot number in the FPGA design");
        return;
    }

    // Debug panel: CLI equivalent "overlay debug on" / "overlay print 0 ..."
    overlay.print(PapilioOverlay::LINE_DEBUG0, "OverlayCLI example");
    overlay.label(0, "HB");                // bit 0 = heartbeat
    overlay.debug(true);

    // Status strip only while something happens: "overlay status activity"
    overlay.status(PapilioOverlay::STATUS_ACTIVITY);
    overlay.ledMirror(true);
}

void loop() {
#ifdef ENABLE_PAPILIO_OS
    PapilioOS.handle();
#endif

    static uint32_t last = 0;
    static uint8_t step = 0;
    if (millis() - last > 500) {
        last = millis();
        step++;
        overlay.debugBits(step & 1);       // heartbeat cell blinks

        // pretend to load something every 10 seconds
        uint8_t phase = step % 20;
        if (phase == 0) {
            overlay.print(PapilioOverlay::LINE_STATUS, "Loading demo");
            overlay.activity(true);
        }
        if (phase > 0 && phase < 8) overlay.progress(phase * 32);
        if (phase == 8) {
            overlay.progress(0);
            overlay.activity(false);
            overlay.saved();
            overlay.print(PapilioOverlay::LINE_STATUS, "Done");
        }
    }
    delay(10);
}
