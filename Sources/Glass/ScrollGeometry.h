#pragma once
#include "Geometry.h"

// Keep the capsule centred and preserve 44 pt hit targets on narrow displays.
static inline LTBarLayout LTScrollingBar(LTBarLayout bar, int count) {
    if (count < 1 || count > 6 || bar.slot < 44 || bar.height < 44) return bar;
    double slot = fmax(44, bar.slot * 0.9);
    double height = fmax(44, bar.height * 0.9);
    double width = slot * count + 2 * bar.inset;
    bar.left += (bar.width - width) / 2;
    bar.top += (bar.height - height) / 2;
    bar.width = width;
    bar.height = height;
    bar.slot = slot;
    return bar;
}
