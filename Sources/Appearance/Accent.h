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

static inline bool LTAccentHex(const char *text, unsigned *rgb) {
    if (!text || !rgb || *text != '#') return false;
    unsigned value = 0;
    for (int i = 1; i <= 6; ++i) {
        char c = text[i];
        unsigned digit;
        if (c >= '0' && c <= '9') digit = c - '0';
        else if (c >= 'A' && c <= 'F') digit = c - 'A' + 10;
        else if (c >= 'a' && c <= 'f') digit = c - 'a' + 10;
        else return false;
        value = (value << 4) | digit;
    }
    if (text[7]) return false;
    *rgb = value;
    return true;
}

// Premultiplied sRGB samples from a known like icon, including antialiased edges.
static inline bool LTHeartPixel(unsigned r, unsigned g, unsigned b, unsigned a) {
    return a >= 96 && r * 100 >= 85 * a && g * 100 <= 38 * a &&
           b * 100 <= 55 * a && b * 100 >= g * 100 + 6 * a;
}
