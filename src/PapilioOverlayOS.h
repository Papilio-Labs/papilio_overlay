#ifndef PAPILIO_OVERLAY_OS_H
#define PAPILIO_OVERLAY_OS_H

// Only compiled when papilio_os is enabled
#ifdef ENABLE_PAPILIO_OS

#include <PapilioOS.h>
#include "PapilioOverlay.h"

/**
 * @brief Papilio OS plugin for PapilioOverlay ("overlay" commands).
 *
 * Registers itself when constructed; no setup call needed.
 *
 *   overlay status off|activity|always   status strip mode
 *   overlay debug on|off                 debug panel
 *   overlay print <line> <text>          line: status, 0, 1 or 2
 *   overlay clear                        blank all text lines
 *   overlay info                         ID, mode and frame count
 *   overlay tutorial                     step-by-step guide
 *   overlay help                         list the commands
 */
class PapilioOverlayOS {
public:
    PapilioOverlayOS(PapilioOverlay* device);
    void setDevice(PapilioOverlay* device);

private:
    PapilioOverlay* _device;
    void registerCommands();

    static void handleStatus(int argc, char** argv);
    static void handleDebug(int argc, char** argv);
    static void handlePrint(int argc, char** argv);
    static void handleClear(int argc, char** argv);
    static void handleInfo(int argc, char** argv);
    static void handleHelp(int argc, char** argv);
    static void handleTutorial(int argc, char** argv);

    static bool ready();
    static bool tutorialStep(int n, const char* what, const char* command);

    static PapilioOverlayOS* _instance;
};

#endif // ENABLE_PAPILIO_OS
#endif // PAPILIO_OVERLAY_OS_H
