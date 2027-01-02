#pragma once
#include <stdbool.h>

// Zero disables one dimension. A new post is charged on entry, never on a loop.
typedef struct {
    int posts;
    double seconds;
} LTBudget;

typedef struct {
    LTBudget used;
    LTBudget extended;
    bool unlocked;
} LTUsage;

static inline bool LTExceeded(LTBudget used, LTBudget cap, bool next) {
    return (cap.posts > 0 && (used.posts > cap.posts || (next && used.posts == cap.posts))) ||
           (cap.seconds > 0 && used.seconds >= cap.seconds);
}

static inline bool LTCanWatch(LTUsage state, LTBudget limits, bool next) {
    if (state.unlocked || !LTExceeded(state.used, limits, next)) return true;
    if (!state.extended.posts && !state.extended.seconds) return false;
    return !LTExceeded(state.used, state.extended, next);
}

// Snooze extends only the dimensions the user configured. A dimension with no
// extra keeps the regular cap instead of becoming unlimited (0 disables it).
static inline void LTGrant(LTUsage *state, LTBudget limits, LTBudget extra) {
    state->extended.posts = limits.posts > 0 ? (extra.posts ? state->used.posts + extra.posts : limits.posts) : 0;
    state->extended.seconds = limits.seconds > 0 ? (extra.seconds ? state->used.seconds + extra.seconds : limits.seconds) : 0;
}

static inline void LTCredit(LTUsage *state, bool next, double elapsed) {
    if (next) ++state->used.posts;
    // A long scheduling gap (suspension) is not viewing time.
    if (elapsed > 0 && elapsed <= 2) state->used.seconds += elapsed;
}
