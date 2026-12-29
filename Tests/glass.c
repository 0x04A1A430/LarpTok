#include "../Sources/Glass/ScrollGeometry.h"
#include "../Sources/Glass/TabMotion.h"
#include <assert.h>
#include <stdio.h>

static void checkLayout(LTBarLayout bar, int w, int h, int n) {
    assert(bar.slot >= 44 && bar.left >= 6);
    assert(bar.width <= 390 && bar.top >= 0);
    assert(bar.top + bar.height <= h);
    double end = bar.left + bar.inset + n * bar.slot;
    assert(end < w - bar.left);
    LTBarLayout compact = LTScrollingBar(bar, n);
    assert(compact.slot >= 44 && compact.height >= 44);
    assert(compact.width <= bar.width && compact.height <= bar.height);
    double dx = 2 * compact.left + compact.width - w;
    double dy = 2 * (compact.top - bar.top) + compact.height - bar.height;
    assert(dx > -0.001 && dx < 0.001 && dy > -0.001 && dy < 0.001);
    assert(compact.slot * n + 2 * compact.inset == compact.width);
    for (int rtl = 0; rtl <= 1; ++rtl) {
        for (int i = 0; i < n; ++i) {
            int position = LTBarPosition(i, n, rtl);
            LTBarLayout states[] = { bar, compact };
            for (int j = 0; j < 2; ++j) {
                LTBarLayout g = states[j];
                double hit = g.inset + (position + .5) * g.slot;
                double highlight = LTBarHighlightLeft(g, position) + fmin(g.slot, 60) / 2;
                assert(fabs(hit - highlight) < 1e-6);
                assert(fabs(hit - LTBarSlotCenter(g, position)) < 1e-6);
            }
        }
    }
}

int main(void) {
    LTBarLayout bar = LTBarGeometry(393, 83, 34, 5);
    assert(bar.left > 45 && bar.left < 47);
    assert(bar.top == 9 && bar.height == 50);
    assert(bar.slot > 58 && bar.slot < 59);
    LTBarLayout one = LTBarGeometry(393, 83, 34, 1);
    assert(one.slot == 62 && one.width == 70 && one.left * 2 + one.width == 393);
    LTBarLayout three = LTBarGeometry(393, 83, 34, 3);
    assert(three.slot == 62 && three.width == 194 && three.top == bar.top);
    assert(three.left * 2 + three.width == 393);
    LTBarLayout four = LTBarGeometry(393, 83, 34, 4);
    assert(four.slot == 62 && four.width > three.width && four.width < bar.width);
    LTBarLayout compact = LTScrollingBar(bar, 5);
    assert(compact.height == 45 && compact.width < bar.width);
    LTBarLayout fallback = LTBarStyledGeometry(393, 83, 34, 5, NAN, NAN, NAN, 1);
    assert(fallback.width == bar.width && fallback.height == bar.height && fallback.top == bar.top);
    assert(LTBarGeometry(NAN, 83, 34, 5).width == 0);
    assert(LTBarGeometry(393, INFINITY, 34, 5).width == 0);
    assert(LTBarGeometry(393, 83, NAN, 5).top == LTBarGeometry(393, 83, 0, 5).top);
    assert(LTBarGeometry(393, 83, 34, 0).width == 0);
    assert(LTBarGeometry(393, 83, 34, 7).width == 0);
    LTBarLayout wide = LTBarStyledGeometry(393, 83, 34, 3, 0.766, 50, 0, 0);
    assert(wide.width == bar.width && wide.slot > three.slot);
    LTBarLayout low = LTBarStyledGeometry(393, 83, 34, 5, 1, 80, -20, 1);
    assert(low.width == 393 * 0.95 && low.height == 60 && low.top == 12);
    LTBarLayout high = LTBarStyledGeometry(393, 83, 34, 5, 0.4, 25, 30, 1);
    assert(high.width == 393 * 0.62 && high.height == 44 && high.top == 0);
    assert(LTBarStyledGeometry(393, 83, 34, 5, 0.8, 50, 5, 1).top == bar.top - 5);
    LTBarLayout tight = LTScrollingBar(LTBarStyledGeometry(264, 44, 0, 6, 0.62, 60, 12, 0), 6);
    assert(tight.left == 0 && tight.top == 0 && tight.slot == 44 && tight.height == 44);
    assert(LTScrollingBar(one, 1).width < one.width);
    for (int w = 300; w <= 1024; w += 8) {
        for (int h = 44; h <= 104; ++h) {
            for (int n = 1; n <= 6; ++n) {
                int safe = h >= 80 ? 34 : 0;
                checkLayout(LTBarGeometry(w, h, safe, n), w, h, n);
                checkLayout(LTBarStyledGeometry(w, h, safe, n, 0.62, 44, 12, 1), w, h, n);
                checkLayout(LTBarStyledGeometry(w, h, safe, n, 0.95, 60, -8, 0), w, h, n);
            }
        }
    }
    puts("Tab layout OK");
}
