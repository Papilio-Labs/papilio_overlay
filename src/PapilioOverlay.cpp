#include "PapilioOverlay.h"

PapilioOverlay::PapilioOverlay(uint16_t baseAddress) : _baseAddress(baseAddress) {}

bool PapilioOverlay::begin() {
    if (!isPresent()) return false;
    _ctrl = 0;
    _status = 0;
    wishboneWrite32(_baseAddress + REG_CTRL, _ctrl);
    writeStatus();
    debugBits(0);
    clear();
    return true;
}

bool PapilioOverlay::isPresent() {
    return wishboneRead32(_baseAddress + REG_ID) == ID_VALUE;
}

void PapilioOverlay::status(StatusMode mode) {
    _ctrl = (_ctrl & ~0x3u) | (mode & 0x3u);
    wishboneWrite32(_baseAddress + REG_CTRL, _ctrl);
}

void PapilioOverlay::debug(bool on) {
    _ctrl = on ? (_ctrl | 0x10u) : (_ctrl & ~0x10u);
    wishboneWrite32(_baseAddress + REG_CTRL, _ctrl);
}

void PapilioOverlay::ledMirror(bool on) {
    _ctrl = on ? (_ctrl | 0x100u) : (_ctrl & ~0x100u);
    wishboneWrite32(_baseAddress + REG_CTRL, _ctrl);
}

void PapilioOverlay::print(Line line, const char* text) {
    if (line > LINE_DEBUG2) return;
    uint16_t addr = _baseAddress + REG_TEXT + (uint16_t)line * 32;
    char buf[32];
    bool ended = false;
    for (uint8_t i = 0; i < 32; i++) {
        char c = ' ';
        if (!ended && text && text[i]) c = text[i];
        else ended = true;
        if (c < 0x20 || c > 0x7E) c = ' ';
        buf[i] = c;
    }
    // 8 little-endian word writes: the first character goes in bits [7:0]
    for (uint8_t i = 0; i < 32; i += 4) {
        uint32_t w = (uint8_t)buf[i] | ((uint32_t)(uint8_t)buf[i + 1] << 8) |
                     ((uint32_t)(uint8_t)buf[i + 2] << 16) | ((uint32_t)(uint8_t)buf[i + 3] << 24);
        wishboneWrite32(addr + i, w);
    }
}

void PapilioOverlay::clear() {
    for (uint8_t l = LINE_STATUS; l <= LINE_DEBUG2; l++) print((Line)l, "");
}

void PapilioOverlay::activity(bool active, bool write) {
    _status = (_status & ~0x3u) | (active ? 0x1u : 0u) | (write ? 0x2u : 0u);
    writeStatus();
}

void PapilioOverlay::saved() {
    wishboneWrite32(_baseAddress + REG_STATUS, _status | 0x4u);
}

void PapilioOverlay::progress(uint8_t value) {
    _status = (_status & ~0x0000FF00u) | ((uint32_t)value << 8);
    writeStatus();
}

void PapilioOverlay::error(uint8_t code) {
    _status = (_status & ~0x00FF0000u) | ((uint32_t)code << 16);
    writeStatus();
}

void PapilioOverlay::debugBits(uint16_t bits) {
    wishboneWrite32(_baseAddress + REG_DEBUG_BITS, bits);
}

void PapilioOverlay::label(uint8_t index, const char* text) {
    if (index > 15) return;
    char c0 = (text && text[0]) ? text[0] : ' ';
    char c1 = (text && text[0] && text[1]) ? text[1] : ' ';
    // {index[19:16], char1[15:8], char0[7:0]}; char0 is the left character
    wishboneWrite32(_baseAddress + REG_LABEL,
                    ((uint32_t)index << 16) | ((uint32_t)(uint8_t)c1 << 8) | (uint8_t)c0);
}

uint32_t PapilioOverlay::frameCount() {
    return wishboneRead32(_baseAddress + REG_FRAME);
}

uint32_t PapilioOverlay::control() {
    return wishboneRead32(_baseAddress + REG_CTRL);
}

void PapilioOverlay::writeStatus() {
    wishboneWrite32(_baseAddress + REG_STATUS, _status);
}
