#include "../Sources/Feed/Refresh.h"
#include <assert.h>

int main(void) {
    assert(LTFeedPullDirection(-3, 10, false, false));
    assert(!LTFeedPullDirection(10, 3, true, true));
    assert(!LTFeedPullDirection(0, -30, true, true));
    assert(!LTFeedPullDirection(NAN, 4, true, true));
    assert(!LTFeedPullDirection(0, 0, true, false));
    assert(LTFeedPullDirection(0, 0, true, true));
    assert(!LTFeedPullDirection(0, 0, false, true));

    // Below threshold, then a completed pull and a bounce after disarming.
    assert(!LTInboxPullRelease(false, true, true, false, false));
    assert(LTInboxPullRelease(true, true, true, true, false));
    assert(!LTInboxPullRelease(false, true, false, true, false));
    // Release without deceleration still counts, programmatic offsets do not.
    assert(LTInboxPullRelease(true, true, false, true, false));
    assert(!LTInboxPullRelease(true, false, false, true, false));
    assert(!LTInboxPullRelease(true, true, false, false, false));
    assert(!LTInboxPullRelease(true, true, true, true, true));
    return 0;
}
