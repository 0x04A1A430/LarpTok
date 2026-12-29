#pragma once
#include <stdbool.h>

// An interruption hides the tab even during the grace period.
typedef struct {
    bool granted;
    bool away;
    double leftAt;
} LTTabAccess;

static inline void LTLeaveTab(LTTabAccess *access, double now, int delay) {
    if (!access->away) access->leftAt = now;
    access->away = true;
    if (delay != 60 && delay != 300) access->granted = false;
}

static inline bool LTReturnToTab(LTTabAccess *access, double now, int delay) {
    if (access->away && (now < access->leftAt || now - access->leftAt >= delay ||
                        (delay != 60 && delay != 300))) access->granted = false;
    access->away = false;
    return access->granted;
}
