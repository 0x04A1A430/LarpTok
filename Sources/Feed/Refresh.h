#pragma once
#include <stdbool.h>
#include <math.h>

static inline bool LTFeedPullDirection(double x, double y, bool released, bool tracked) {
    if (!isfinite(x) || !isfinite(y)) return false;
    return y > fabs(x) || (released && tracked && x == 0 && y == 0);
}

// MJRefreshHeader changes from Idle (1) to Pulling (2) before calling
// beginRefreshing. The first offset after release can have a reset recognizer.
static inline bool LTInboxPullRelease(bool armed, bool tracked, bool activeDownward,
                                      bool releasedOrReset, bool cancelled) {
    return armed && !cancelled && (activeDownward || (tracked && releasedOrReset));
}
