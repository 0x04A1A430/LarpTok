#pragma once
#include <stdbool.h>
#include <math.h>

// AWEUIColor.bundle, Primary and Link in TikTok 48.3.0.
static inline bool LTBrandRGB(double r, double g, double b) {
    if (!(r >= 0 && r <= 1 && g >= 0 && g <= 1 && b >= 0 && b <= 1)) return false;
    unsigned rgb = ((unsigned)(r * 255 + .5) << 16) |
                   ((unsigned)(g * 255 + .5) << 8) | (unsigned)(b * 255 + .5);
    return rgb == 0xfe2c55 || rgb == 0xff3b5c;
}
