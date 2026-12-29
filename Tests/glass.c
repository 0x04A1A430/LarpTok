#include "../Sources/Glass/Geometry.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    LTBarLayout bar = LTBarGeometry(393, 83, 34, 5);
    assert(bar.left > 45 && bar.left < 47);
    assert(bar.top == 9 && bar.height == 50);
    assert(bar.slot > 58 && bar.slot < 59);
    for (int w = 320; w <= 1024; w += 8) {
        for (int h = 44; h <= 104; ++h) {
            for (int n = 2; n <= 6; ++n) {
                bar = LTBarGeometry(w, h, h >= 80 ? 34 : 0, n);
                assert(bar.slot >= 44 && bar.left >= 6);
                assert(bar.width <= 390 && bar.top >= 0);
                assert(bar.top + bar.height <= h);
                double end = bar.left + bar.inset + n * bar.slot;
                assert(end < w - bar.left);
            }
        }
    }
    puts("Tab layout OK");
}
