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

static inline void LTGrant(LTUsage *state, LTBudget extra) {
    state->extended.posts = extra.posts ? state->used.posts + extra.posts : 0;
    state->extended.seconds = extra.seconds ? state->used.seconds + extra.seconds : 0;
}

static inline void LTCredit(LTUsage *state, bool next, double elapsed) {
    if (next) ++state->used.posts;
    // A long scheduling gap (suspension) is not viewing time.
    if (elapsed > 0 && elapsed <= 2) state->used.seconds += elapsed;
}
