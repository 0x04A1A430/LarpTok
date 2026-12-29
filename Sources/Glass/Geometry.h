#pragma once

typedef struct {
    double left, top, width, height, inset, slot;
} LTBarLayout;

// The reference is 393 x 852 pt. Retain 44 pt hit targets on compact phones.
static inline LTBarLayout LTBarGeometry(double width, double height, double safe, int count) {
    double capsule = width * 0.766;
    // Keep small sets of tabs grouped around the centre instead of stretching
    // three buttons over the width of the five-button layout.
    if (count > 0 && count < 5 && capsule > count * 62 + 8) capsule = count * 62 + 8;
    if (capsule < count * 44 + 8) capsule = count * 44 + 8;
    if (capsule > 390) capsule = 390;
    if (capsule > width - 12) capsule = width - 12;
    double h = height < 50 ? height : 50;
    double gap = safe > 10 ? safe - 10 : 6;
    if (gap > height - h) gap = (height - h) * 0.5;
    return (LTBarLayout){(width - capsule) / 2, height - gap - h, capsule, h, 4,
                         count ? (capsule - 8) / count : 0};
}
