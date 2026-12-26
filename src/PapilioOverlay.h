#ifndef PAPILIO_OVERLAY_H
#define PAPILIO_OVERLAY_H

#include <Arduino.h>
#include <WishboneSPI.h>

/**
 * @brief Status strip and debug panel drawn over the HDMI picture.
 *
 * Controls the wb_overlay gateware module (one 256-byte Wishbone slot).
 * Always available; no dependency on papilio_os. With ENABLE_PAPILIO_OS
 * the PapilioOverlayOS plugin adds the "overlay" CLI commands.
 *
 * @code
 * PapilioOverlay overlay(0x0300);      // slot 3
 * overlay.begin();
 * overlay.status(PapilioOverlay::STATUS_ACTIVITY);
 * overlay.print(PapilioOverlay::LINE_STATUS, "Loading demo");
 * overlay.progress(128);
 * @endcode
 */
class PapilioOverlay {
public:
    /** Status overlay modes */
    enum StatusMode : uint8_t {
        STATUS_OFF      = 0,   ///< never shown
        STATUS_ACTIVITY = 1,   ///< shown while active and about 2 s after
        STATUS_ALWAYS   = 2    ///< always shown
    };

    /** Text lines for print() */
    enum Line : uint8_t {
        LINE_STATUS = 0,       ///< the status strip, 24 characters shown
        LINE_DEBUG0 = 1,       ///< debug panel line 0, 32 characters
        LINE_DEBUG1 = 2,       ///< debug panel line 1
        LINE_DEBUG2 = 3        ///< debug panel line 2
    };

    static constexpr uint32_t ID_VALUE = 0x4F564C01;   ///< "OVL" version 1

    /**
     * @param baseAddress Wishbone base address of the slot (slot n = n * 0x100)
     */
    PapilioOverlay(uint16_t baseAddress = 0x0300);

    /**
     * @brief Check the ID register and turn both overlays off.
     * @return true if the overlay gateware answered with its ID
     */
    bool begin();

    /** @return true if the ID register reads 0x4F564C01 */
    bool isPresent();

    /** @brief Set the status overlay mode (Off, On activity, Always). */
    void status(StatusMode mode);

    /** @brief Turn the debug panel on or off. */
    void debug(bool on);

    /** @brief Drive the board LED output from the activity light. */
    void ledMirror(bool on);

    /**
     * @brief Write a text line. Longer text is cut, shorter text is padded.
     * @param line LINE_STATUS or LINE_DEBUG0..2
     * @param text ASCII text
     */
    void print(Line line, const char* text);

    /** @brief Blank the status line and the three debug lines. */
    void clear();

    /** @brief Signal activity (level): true while busy. */
    void activity(bool active, bool write = false);

    /** @brief Briefly mark a completed save (cyan dot). */
    void saved();

    /** @brief Progress bar: 0 hides it, 1-255 sets its length. */
    void progress(uint8_t value);

    /** @brief Show an error code (0 clears it). Shows the strip in any mode but Off. */
    void error(uint8_t code);

    /** @brief Set the 16 bits shown as green/red cells in the debug panel. */
    void debugBits(uint16_t bits);

    /**
     * @brief Set the 2-character label of one debug bit.
     * @param index bit 0-15
     * @param text  first two characters are used
     */
    void label(uint8_t index, const char* text);

    /** @return frames drawn since power-up (counts at the video frame rate) */
    uint32_t frameCount();

    /** @return current CTRL register value */
    uint32_t control();

    uint16_t getBaseAddress() const { return _baseAddress; }

    // Register offsets (byte addresses relative to the slot base)
    static constexpr uint16_t REG_ID         = 0x00;
    static constexpr uint16_t REG_CTRL       = 0x04;
    static constexpr uint16_t REG_STATUS     = 0x08;
    static constexpr uint16_t REG_DEBUG_BITS = 0x0C;
    static constexpr uint16_t REG_FRAME      = 0x10;
    static constexpr uint16_t REG_LABEL      = 0x14;
    static constexpr uint16_t REG_TEXT       = 0x80;

private:
    uint16_t _baseAddress;
    uint32_t _ctrl = 0;
    uint32_t _status = 0;   // shadow of STATUS without the saved pulse

    void writeStatus();
};

#endif // PAPILIO_OVERLAY_H
