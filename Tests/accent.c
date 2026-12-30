#include "../Sources/Appearance/Accent.h"
#include <assert.h>

int main(void) {
    assert(LTHeartPixel(254, 44, 85, 255));
    assert(LTHeartPixel(128, 30, 46, 128));
    assert(!LTHeartPixel(0, 0, 0, 0));
    assert(!LTHeartPixel(255, 255, 255, 255));
    assert(!LTHeartPixel(255, 59, 48, 255));
    assert(!LTHeartPixel(32, 213, 236, 255));
    unsigned rgb = 0;
    assert(LTAccentHex("#a903F0", &rgb) && rgb == 0xa903f0);
    assert(LTAccentHex("#000000", &rgb) && rgb == 0);
    assert(LTAccentHex("#FFFFFF", &rgb) && rgb == 0xffffff);
    assert(!LTAccentHex("default", &rgb) && !LTAccentHex("#ff", &rgb));
    assert(!LTAccentHex("#00000!", &rgb) && !LTAccentHex("#ffffff00", &rgb));
    assert(LTBrandRGB(254./255, 44./255, 85./255));
    assert(LTBrandRGB(1, 59./255, 92./255));
    assert(!LTBrandRGB(1, 76./255, 58./255)); // Negative
    assert(!LTBrandRGB(1, 59./255, 48./255)); // system red
    assert(!LTBrandRGB(1, 44./255, 85./255));
    assert(!LTBrandRGB(32./255, 213./255, 236./255));
    assert(!LTBrandRGB(NAN, 0, 0));
    assert(!LTBrandRGB(1.001, 59./255, 92./255));
}
