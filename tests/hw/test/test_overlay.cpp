// Hardware test for papilio_overlay. Needs the board running a template
// FPGA design with wb_overlay in slot 3 and HDMI connected (the frame
// counter only moves while video runs).
#include <unity.h>
#include <PapilioOverlay.h>
#include <WishboneSPI.h>

// ESP32-S3 to FPGA SPI link, as in papilio-project-template's main.cpp
static constexpr int kSpiClock = 1;
static constexpr int kSpiMiso = 4;
static constexpr int kSpiMosi = 2;
static constexpr int kSpiChipSelect = 3;
static SPIClass fpgaSPI;

PapilioOverlay overlay(0x0300);

void setUp(void) {}
void tearDown(void) {}

void test_present(void) {
    fpgaSPI.begin(kSpiClock, kSpiMiso, kSpiMosi, kSpiChipSelect);
    wishboneInit(&fpgaSPI, kSpiChipSelect);
    TEST_ASSERT_TRUE_MESSAGE(wishboneIsReady(), "FPGA not responding");
    TEST_ASSERT_TRUE_MESSAGE(overlay.begin(), "ID register is not 0x4F564C01");
}

void test_ctrl_roundtrip(void) {
    overlay.status(PapilioOverlay::STATUS_ALWAYS);
    overlay.debug(true);
    TEST_ASSERT_EQUAL_HEX32(0x12, overlay.control() & 0x13);
    overlay.status(PapilioOverlay::STATUS_OFF);
    overlay.debug(false);
    TEST_ASSERT_EQUAL_HEX32(0x00, overlay.control() & 0x13);
}

void test_frame_counter_runs(void) {
    uint32_t a = overlay.frameCount();
    delay(200);   // about 12 frames at 60 Hz
    uint32_t b = overlay.frameCount();
    TEST_ASSERT_TRUE_MESSAGE(b - a >= 8 && b - a <= 16, "frame counter not near 60 Hz (is HDMI running?)");
}

void test_visible_text(void) {
    // Check by eye or with the HDMI capture: both overlays with text for 3 s
    overlay.print(PapilioOverlay::LINE_STATUS, "HW TEST STATUS");
    overlay.print(PapilioOverlay::LINE_DEBUG0, "HW TEST DEBUG LINE 0");
    overlay.label(0, "T0");
    overlay.debugBits(0x0001);
    overlay.status(PapilioOverlay::STATUS_ALWAYS);
    overlay.debug(true);
    delay(3000);
    overlay.status(PapilioOverlay::STATUS_OFF);
    overlay.debug(false);
    TEST_PASS();
}

void setup() {
    delay(2000);
    UNITY_BEGIN();
    RUN_TEST(test_present);
    RUN_TEST(test_ctrl_roundtrip);
    RUN_TEST(test_frame_counter_runs);
    RUN_TEST(test_visible_text);
    UNITY_END();
}

void loop() {}
