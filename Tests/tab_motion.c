#include "../Sources/Glass/TabMotion.h"
#include <assert.h>

int main(void) {
    assert(LTBarReservation(83, 83, 34));
    assert(LTBarReservation(49, 83, 34));
    assert(LTBarReservation(49, 49, 0));
    assert(!LTBarReservation(34, 83, 34));
    assert(!LTBarReservation(311, 83, 34));
    assert(!LTBarReservation(80, 83, 34));
    assert(LTBarViewport(393, 393, 852));
    assert(!LTBarViewport(852, 852, 393));
    assert(!LTBarViewport(320, 393, 852));
    assert(LTCanSlide(0, 4, 5, 4));
    assert(LTCanSlide(2, 1, 3, 3));
    assert(!LTCanSlide(0, 2, 5, 2));
    assert(!LTCanSlide(0, 0, 5, 0));
    assert(!LTCanSlide(0, 3, 3, 3));
    assert(!LTCanSlide(-1, 4, 5, 4));
    assert(!LTCanSlide(0, 1, 3, -1));
}
