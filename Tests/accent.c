#include "../Sources/Appearance/Accent.h"
#include <assert.h>

int main(void) {
    assert(LTBrandRGB(254./255, 44./255, 85./255));
    assert(LTBrandRGB(1, 59./255, 92./255));
    assert(!LTBrandRGB(1, 76./255, 58./255)); // Negative
    assert(!LTBrandRGB(1, 59./255, 48./255)); // system red
    assert(!LTBrandRGB(1, 44./255, 85./255));
    assert(!LTBrandRGB(32./255, 213./255, 236./255));
    assert(!LTBrandRGB(NAN, 0, 0));
    assert(!LTBrandRGB(1.001, 59./255, 92./255));
}
