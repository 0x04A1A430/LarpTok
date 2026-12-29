#pragma once
#include <math.h>

typedef struct {
    double left, top, width, height, inset, slot;
} LTBarLayout;

static inline double LTBarSlotCenter(LTBarLayout bar, int position) {
    return bar.inset + (position + 0.5) * bar.slot;
}

static inline double LTBarHighlightLeft(LTBarLayout bar, int position) {
    return LTBarSlotCenter(bar, position) - fmin(bar.slot, 60) / 2;
}

static inline LTBarLayout LTBarStyledGeometry(double width, double height, double safe, int count,
                                              double fraction, double preferredHeight, double lift, int compact) {
    if (count < 1 || count > 6 || !isfinite(width) || !isfinite(height) ||
        width < 44 * count || height < 44) return (LTBarLayout){0};
    if (!isfinite(safe) || safe < 0 || safe > height) safe = 0;
    fraction = isfinite(fraction) ? fmin(0.95, fmax(0.62, fraction)) : 0.766;
    preferredHeight = isfinite(preferredHeight) ? fmin(60, fmax(44, preferredHeight)) : 50;
    lift = isfinite(lift) ? fmin(12, fmax(-8, lift)) : 0;

    // Drop margins before sacrificing a 44 pt target.
    double inset = fmin(4, (width - 44 * count) / 2);
    double capsule = fmin(width * fraction, fmin(390, width - 12));
    if (compact && count < 5) capsule = fmin(capsule, count * 62 + 2 * inset);
    capsule = fmax(capsule, count * 44 + 2 * inset);

    // Resize around the reference centre so the icons stay put when height changes.
    double room = fmax(0, height - 50);
    double gap = safe > 10 ? safe - 10 : 6;
    double centre = height / 2 + (gap <= room ? room / 2 - gap : 0);
    double h = fmin(height, preferredHeight);
    double top = fmin(height - h, fmax(0, centre - lift - h / 2));
    return (LTBarLayout){(width - capsule) / 2, top, capsule, h, inset, (capsule - 2 * inset) / count};
}

static inline LTBarLayout LTBarGeometry(double width, double height, double safe, int count) {
    return LTBarStyledGeometry(width, height, safe, count, 0.766, 50, 0, 1);
}
