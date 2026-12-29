#pragma once
#include <math.h>

typedef enum {
    LTTabSkip, LTTabHide, LTTabShow, LTTabRestore
} LTTabAction;

// A reused button can change type without a settings change.
static inline LTTabAction LTTabVisibility(unsigned mask, long type, int hidden, int owned) {
    if (hidden && !owned) return LTTabSkip;
    if (type >= 0 && type <= 6 && (mask & (1u << type))) return LTTabHide;
    return owned ? LTTabRestore : LTTabShow;
}

static inline int LTBarReservation(double offset, double height, double safe) {
    if (offset < 40 || height < 44 || height > 130 || safe < 0 || safe > height) return 0;
    return fabs(offset - height) < 1 || fabs(offset - (height - safe)) < 1;
}

static inline int LTBarViewport(double width, double barWidth, double windowHeight) {
    return width >= 300 && width < windowHeight && fabs(width - barWidth) < 1;
}

// Use the measured window, not the physical screen. A sheet, video preview,
// short player or a landscape presentation must keep its own bottom inset.
static inline int LTBarFullViewport(double width, double height, double barWidth, double windowHeight) {
    return LTBarViewport(width, barWidth, windowHeight) && fabs(height - windowHeight) < 1;
}

static inline double LTBarVideoExtension(double x, double y, double width, double height,
                                         double windowWidth, double windowHeight,
                                         double barHeight, double safe) {
    if (!isfinite(x) || !isfinite(y) || fabs(x) >= 1 || fabs(y) >= 1 ||
        !LTBarViewport(width, windowWidth, windowHeight) || height <= width) return 0;
    double gap = windowHeight - y - height;
    return LTBarReservation(gap, barHeight, safe) ? gap : 0;
}

static inline int LTBarPosition(int index, int count, int rtl) {
    if (count < 1 || count > 6 || index < 0 || index >= count) return -1;
    return rtl ? count - 1 - index : index;
}

static inline int LTCanSlide(int current, int next, int count, int kind) {
    return count >= 2 && count <= 6 && current >= 0 && current < count && next >= 0 &&
        next < count && current != next && (kind == 0 || kind == 3 || kind == 4 || kind == 6);
}
