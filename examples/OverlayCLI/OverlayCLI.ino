/*
 * PapilioOverlay CLI example
 *
 * Shows a status strip and a debug panel over the HDMI picture, from the
 * API and from Papilio OS commands.
 *
 * Hardware: Papilio Retrocade with a template FPGA design that has
 * papilio_wishbone_hdmi and wb_overlay in slot 3 (base 0x0300).
 */

#include <Arduino.h>
#include <PapilioOverlay.h>

#define ENABLE_PAPILIO_OS

#ifdef ENABLE_PAPILIO_OS
#include <PapilioOS.h>
#include <PapilioOverlayOS.h>
#endif

PapilioOverlay overlay(0x0300);

#ifdef ENABLE_PAPILIO_OS
PapilioOverlayOS overlayOS(&overlay);    // registers the "overlay" commands
#endif

void setup() {
    Serial.begin(115200);
    // ... wishboneInit(...) as in the project template ...

    if (!overlay.begin()) {
        Serial.println("Overlay not found: check the slot number in the FPGA design");
        return;
    }

    // Debug panel: CLI equivalent "overlay debug on" / "overlay print 0 ..."
    overlay.print(PapilioOverlay::LINE_DEBUG0, "OverlayCLI example");
    overlay.label(0, "HB");                // bit 0 = heartbeat
    overlay.label(1, "BT");                // bit 1 = boot button
    overlay.debug(true);

    // Status strip only while something happens: "overlay status activity"
    overlay.status(PapilioOverlay::STATUS_ACTIVITY);
    overlay.ledMirror(true);
}

void loop() {
    static uint32_t last = 0;
    static uint8_t step = 0;
    if (millis() - last > 500) {
        last = millis();
        step++;
        overlay.debugBits(step & 1);       // heartbeat cell blinks

        // pretend to load something every 10 seconds
        if ((step % 20) == 0) {
            overlay.print(PapilioOverlay::LINE_STATUS, "Loading demo");
            overlay.activity(true);
        }
        if ((step % 20) < 8 && step >= 20) overlay.progress((step % 20) * 32);
        if ((step % 20) == 8) {
            overlay.progress(0);
            overlay.activity(false);
            overlay.saved();
            overlay.print(PapilioOverlay::LINE_STATUS, "Done");
        }
    }

#ifdef ENABLE_PAPILIO_OS
    PapilioOS.update();     // loop call name follows the library plan (decision on handle/process/update)
#endif
}
