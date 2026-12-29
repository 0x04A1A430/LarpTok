#pragma once
#include <math.h>

static inline int LTBarReservation(double offset, double height, double safe) {
    if (offset < 40 || height < 44 || height > 130 || safe < 0 || safe > height) return 0;
    return fabs(offset - height) < 1 || fabs(offset - (height - safe)) < 1;
}

static inline int LTBarViewport(double width, double barWidth, double windowHeight) {
    return width >= 300 && width < windowHeight && fabs(width - barWidth) < 1;
}

static inline int LTCanSlide(int current, int next, int count, int kind) {
    return count >= 2 && count <= 6 && current >= 0 && current < count && next >= 0 &&
        next < count && current != next && (kind == 0 || kind == 3 || kind == 4 || kind == 6);
}
