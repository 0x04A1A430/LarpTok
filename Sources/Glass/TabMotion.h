#pragma once
#include <math.h>

static inline int LTDisplayUnread(int show, int type, int numbered, int hideDot) {
    return show && !(type == 3 && !numbered && hideDot);
}

// UIKit may return a pixel-rounded frame after applying fractional slot widths.
// Reapplying that same frame can invalidate layout on every pass.
static inline int LTTabNeedsMove(double current, double target, double scale) {
    if (!isfinite(target)) return 0;
    if (!isfinite(scale) || scale < 1) scale = 1;
    return !isfinite(current) || fabs(current - target) * scale > 0.500001;
}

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

static inline int LTBarDocked(double left, double bottom, double width, double height,
                              double windowWidth, double windowHeight) {
    return fabs(left) < 1 && fabs(bottom - windowHeight) < 1 && height >= 44 && height <= 130 &&
        LTBarViewport(width, windowWidth, windowHeight);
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

static inline int LTNavigationTab(long kind) {
    return kind == 0 || kind == 3 || kind == 4 || kind == 6;
}

typedef struct { double x, y, width, height; } LTTabIcon;

static inline LTTabIcon LTTabIconBox(long kind, double cx, double cy, double width, double height) {
    // Both glyphs must occupy the same box. Create uses a wide custom image.
    if (LTNavigationTab(kind)) width = height = 24;
    return (LTTabIcon){ cx - width / 2, cy - height / 2, width, height };
}

static inline int LTCompleteSlide(long requested, long actual, int finished) {
    return finished && requested == actual && LTNavigationTab(actual);
}

static inline int LTCanSlide(int current, int next, int count, int kind) {
    return count >= 2 && count <= 6 && current >= 0 && current < count && next >= 0 &&
        next < count && current != next && LTNavigationTab(kind);
}
