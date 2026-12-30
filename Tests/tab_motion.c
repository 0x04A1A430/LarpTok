#include "../Sources/Glass/TabMotion.h"
#include <assert.h>

int main(void) {
    assert(!LTDisplayUnread(1, 3, 0, 1));
    assert(LTDisplayUnread(1, 3, 1, 1));
    assert(LTDisplayUnread(1, 6, 0, 1));
    assert(LTDisplayUnread(1, 3, 0, 0));
    assert(!LTDisplayUnread(0, 3, 1, 0));
    assert(!LTTabNeedsMove(42, 42, 3));
    assert(!LTTabNeedsMove(42, 42 + 1.0 / 6, 3));
    assert(!LTTabNeedsMove(42, 42.25, 2));
    assert(LTTabNeedsMove(42, 42.25, 3));
    assert(LTTabNeedsMove(42, 41, NAN));
    assert(!LTTabNeedsMove(42, INFINITY, 3));
    assert(LTTabNeedsMove(NAN, 42, 3));
    unsigned mask = (1u << 2) | (1u << 6);
    assert(LTTabVisibility(mask, 2, 0, 0) == LTTabHide);
    assert(LTTabVisibility(mask, 6, 1, 1) == LTTabHide);
    assert(LTTabVisibility(mask, 3, 1, 1) == LTTabRestore);
    assert(LTTabVisibility(mask, 3, 0, 1) == LTTabRestore);
    assert(LTTabVisibility(mask, 3, 1, 0) == LTTabSkip);
    assert(LTTabVisibility(mask, 6, 1, 0) == LTTabSkip);
    assert(LTTabVisibility(0, 6, 1, 1) == LTTabRestore);
    assert(LTTabVisibility(mask, -1, 0, 0) == LTTabShow);
    assert(LTTabVisibility(mask, 66, 0, 0) == LTTabShow);
    assert(LTBarReservation(83, 83, 34));
    assert(LTBarReservation(49, 83, 34));
    assert(LTBarReservation(49, 49, 0));
    assert(!LTBarReservation(34, 83, 34));
    assert(!LTBarReservation(311, 83, 34));
    assert(!LTBarReservation(80, 83, 34));
    assert(LTBarViewport(393, 393, 852));
    assert(!LTBarViewport(852, 852, 393));
    assert(!LTBarViewport(320, 393, 852));
    assert(LTBarDocked(0, 852, 393, 83, 393, 852));
    assert(LTBarDocked(0.33, 851.67, 393, 83, 393, 852));
    assert(!LTBarDocked(393, 852, 393, 83, 393, 852));
    assert(!LTBarDocked(0, 860, 393, 83, 393, 852));
    assert(!LTBarDocked(0, 852, 393, 0, 393, 852));
    assert(!LTBarDocked(0, 852, 393, 300, 393, 852));
    assert(!LTBarDocked(0, 393, 852, 49, 852, 393));
    assert(LTBarFullViewport(393, 852, 393, 852));
    assert(!LTBarFullViewport(393, 769, 393, 852));
    assert(!LTBarFullViewport(852, 393, 852, 393));
    assert(LTBarVideoExtension(0, 0, 393, 769, 393, 852, 83, 34) == 83);
    assert(LTBarVideoExtension(0, 0, 393, 803, 393, 852, 83, 34) == 49);
    assert(!LTBarVideoExtension(0, 0, 393, 852, 393, 852, 83, 34));
    assert(!LTBarVideoExtension(0, 0, 393, 818, 393, 852, 83, 34));
    assert(!LTBarVideoExtension(0, 0, 393, 698, 393, 852, 83, 34));
    assert(!LTBarVideoExtension(0, 67, 393, 702, 393, 852, 83, 34));
    assert(!LTBarVideoExtension(0, 0, 345, 769, 393, 852, 83, 34));
    assert(!LTBarVideoExtension(0, 0, 852, 344, 852, 393, 49, 0));
    assert(!LTBarVideoExtension(NAN, 0, 393, 769, 393, 852, 83, 34));
    assert(LTBarPosition(0, 0, 0) == -1);
    for (int n = 1; n <= 6; n++) {
        assert(LTBarPosition(-1, n, 0) == -1);
        assert(LTBarPosition(n, n, 1) == -1);
        for (int i = 0; i < n; i++) {
            assert(LTBarPosition(i, n, 0) == i);
            assert(LTBarPosition(i, n, 1) == n - 1 - i);
        }
    }
    assert(LTCanSlide(0, 4, 5, 4));
    assert(LTCanSlide(2, 1, 3, 3));
    assert(!LTCanSlide(0, 2, 5, 2));
    assert(!LTCanSlide(0, 0, 5, 0));
    assert(!LTCanSlide(0, 3, 3, 3));
    assert(!LTCanSlide(-1, 4, 5, 4));
    assert(!LTCanSlide(0, 1, 3, -1));
    assert(LTCompleteSlide(6, 6, 1));
    assert(!LTCompleteSlide(6, 2, 1));
    assert(!LTCompleteSlide(6, 4, 1));
    assert(!LTCompleteSlide(6, 6, 0));
    assert(!LTCompleteSlide(2, 2, 1));
    int tabs[] = {0, 6, 3, 4};
    for (int i = 0; i < 4; ++i) {
        LTTabIcon normal = LTTabIconBox(tabs[i], 28.5, 25, 22, 22);
        LTTabIcon selected = LTTabIconBox(tabs[i], 28.5, 25, 28, 26);
        assert(normal.x == selected.x && normal.y == selected.y);
        assert(normal.width == selected.width && normal.height == selected.height);
        assert(normal.x + normal.width / 2 == 28.5 && normal.y + normal.height / 2 == 25);
        assert(normal.width == 24 && normal.height == 24);
    }
    LTTabIcon create = LTTabIconBox(2, 30, 25, 36, 22);
    assert(create.width == 36 && create.height == 22);
    assert(LTTabIconBox(-1, 25, 25, 20, 20).width == 20);
}
