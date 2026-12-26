#include "PapilioOverlayOS.h"

#ifdef ENABLE_PAPILIO_OS

PapilioOverlayOS* PapilioOverlayOS::_instance = nullptr;

PapilioOverlayOS::PapilioOverlayOS(PapilioOverlay* device) : _device(device) {
    _instance = this;
    registerCommands();
}

void PapilioOverlayOS::setDevice(PapilioOverlay* device) { _device = device; }

void PapilioOverlayOS::registerCommands() {
    PapilioOS.registerCommand("overlay", "status", handleStatus,
                              "Status strip: overlay status off|activity|always");
    PapilioOS.registerCommand("overlay", "debug", handleDebug,
                              "Debug panel: overlay debug on|off");
    PapilioOS.registerCommand("overlay", "print", handlePrint,
                              "Write text: overlay print status|0|1|2 <text>");
    PapilioOS.registerCommand("overlay", "clear", handleClear,
                              "Blank all overlay text lines");
    PapilioOS.registerCommand("overlay", "info", handleInfo,
                              "Show ID, modes and frame count");
    PapilioOS.registerCommand("overlay", "help", handleHelp,
                              "List the overlay commands");
    PapilioOS.registerCommand("overlay", "tutorial", handleTutorial,
                              "Step-by-step overlay tutorial");
}

bool PapilioOverlayOS::ready() {
    if (!_instance || !_instance->_device) {
        Serial.println("Error: overlay not initialized (create PapilioOverlay and call begin())");
        return false;
    }
    return true;
}

void PapilioOverlayOS::handleStatus(int argc, char** argv) {
    if (!ready()) return;
    if (argc < 2) { Serial.println("Usage: overlay status off|activity|always"); return; }
    PapilioOverlay::StatusMode m;
    if (!strcasecmp(argv[1], "off"))           m = PapilioOverlay::STATUS_OFF;
    else if (!strcasecmp(argv[1], "activity")) m = PapilioOverlay::STATUS_ACTIVITY;
    else if (!strcasecmp(argv[1], "always"))   m = PapilioOverlay::STATUS_ALWAYS;
    else { Serial.println("Usage: overlay status off|activity|always"); return; }
    _instance->_device->status(m);
    Serial.printf("Status overlay: %s\n", argv[1]);
}

void PapilioOverlayOS::handleDebug(int argc, char** argv) {
    if (!ready()) return;
    if (argc < 2 || (strcasecmp(argv[1], "on") && strcasecmp(argv[1], "off"))) {
        Serial.println("Usage: overlay debug on|off");
        return;
    }
    bool on = !strcasecmp(argv[1], "on");
    _instance->_device->debug(on);
    Serial.printf("Debug overlay: %s\n", on ? "on" : "off");
}

void PapilioOverlayOS::handlePrint(int argc, char** argv) {
    if (!ready()) return;
    if (argc < 2) { Serial.println("Usage: overlay print status|0|1|2 <text>"); return; }
    PapilioOverlay::Line line;
    if (!strcasecmp(argv[1], "status")) line = PapilioOverlay::LINE_STATUS;
    else if (!strcmp(argv[1], "0"))     line = PapilioOverlay::LINE_DEBUG0;
    else if (!strcmp(argv[1], "1"))     line = PapilioOverlay::LINE_DEBUG1;
    else if (!strcmp(argv[1], "2"))     line = PapilioOverlay::LINE_DEBUG2;
    else { Serial.println("Line must be status, 0, 1 or 2"); return; }
    // join the remaining words with single spaces
    char text[33] = {0};
    size_t n = 0;
    for (int i = 2; i < argc && n < 32; i++) {
        if (i > 2 && n < 32) text[n++] = ' ';
        for (const char* p = argv[i]; *p && n < 32; p++) text[n++] = *p;
    }
    _instance->_device->print(line, text);
    Serial.printf("Wrote \"%s\"\n", text);
}

void PapilioOverlayOS::handleClear(int argc, char** argv) {
    if (!ready()) return;
    _instance->_device->clear();
    Serial.println("Overlay text cleared");
}

void PapilioOverlayOS::handleInfo(int argc, char** argv) {
    if (!ready()) return;
    PapilioOverlay* d = _instance->_device;
    uint32_t ctrl = d->control();
    static const char* modes[] = {"off", "activity", "always", "?"};
    Serial.printf("Overlay at 0x%04X: %s\n", d->getBaseAddress(),
                  d->isPresent() ? "present" : "NOT FOUND (check the slot)");
    Serial.printf("  Status overlay: %s\n", modes[ctrl & 3]);
    Serial.printf("  Debug overlay:  %s\n", (ctrl & 0x10) ? "on" : "off");
    Serial.printf("  LED mirror:     %s\n", (ctrl & 0x100) ? "on" : "off");
    Serial.printf("  Frames:         %lu\n", (unsigned long)d->frameCount());
}

void PapilioOverlayOS::handleHelp(int argc, char** argv) {
    Serial.println("\nPapilioOverlay commands:");
    Serial.println("  overlay status off|activity|always  Status strip (top right)");
    Serial.println("  overlay debug on|off                Debug panel (top left)");
    Serial.println("  overlay print status|0|1|2 <text>   Write a text line");
    Serial.println("  overlay clear                       Blank all text lines");
    Serial.println("  overlay info                        ID, modes and frame count");
    Serial.println("  overlay tutorial                    Step-by-step guide");
}

bool PapilioOverlayOS::tutorialStep(int n, const char* what, const char* command) {
    Serial.printf("\nStep %d: %s\n", n, what);
    Serial.printf("Try: %s\n", command);
    Serial.print("Press Enter to continue (or type exit): ");
    while (!Serial.available()) delay(10);
    String in = Serial.readStringUntil('\n');
    in.trim();
    if (in.equalsIgnoreCase("exit") || in.equalsIgnoreCase("quit")) {
        Serial.println("\nTutorial ended.");
        return false;
    }
    return true;
}

void PapilioOverlayOS::handleTutorial(int argc, char** argv) {
    Serial.println("\n=== PapilioOverlay tutorial ===");
    Serial.println("The overlay draws a status strip and a debug panel over the HDMI picture.");
    if (!_instance || !_instance->_device) {
        Serial.println("The overlay isn't set up in this sketch yet. In setup() you would write:");
        Serial.println("  PapilioOverlay overlay(0x0300);   // its Wishbone slot");
        Serial.println("  overlay.begin();");
        Serial.println("The commands below show what each step does.");
    }
    if (!tutorialStep(1, "Check the overlay is in the FPGA design", "overlay info")) return;
    if (!tutorialStep(2, "Show the status strip all the time", "overlay status always")) return;
    if (!tutorialStep(3, "Put text in the strip", "overlay print status Hello from Papilio")) return;
    if (!tutorialStep(4, "Turn on the debug panel", "overlay debug on")) return;
    if (!tutorialStep(5, "Write a debug line", "overlay print 0 my first debug line")) return;
    if (!tutorialStep(6, "Only show the strip while something is happening", "overlay status activity")) return;
    if (!tutorialStep(7, "Turn the debug panel off again", "overlay debug off")) return;
    Serial.println("\nDone. See README.md for the API and register map.");
}

#endif // ENABLE_PAPILIO_OS
