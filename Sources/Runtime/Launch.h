#pragma once
#include <stdbool.h>
#include <stdint.h>

// Main queue only. Lower module numbers have priority.
typedef struct {
    uint64_t pending, installed;
    bool scheduled;
} LTLaunch;

static inline void LTRequest(LTLaunch *state, unsigned module, bool wanted) {
    uint64_t bit = UINT64_C(1) << module;
    if (wanted && !(state->installed & bit)) state->pending |= bit;
    else state->pending &= ~bit;
}

static inline bool LTClaim(LTLaunch *state, unsigned module) {
    uint64_t bit = UINT64_C(1) << module;
    if (state->installed & bit) return false;
    state->pending &= ~bit;
    state->installed |= bit;
    return true;
}

static inline bool LTArm(LTLaunch *state, bool active) {
    if (!active || state->scheduled || !state->pending) return false;
    state->scheduled = true;
    return true;
}

static inline int LTNext(LTLaunch *state, bool active) {
    state->scheduled = false;
    if (!active || !state->pending) return -1;
    return __builtin_ctzll(state->pending);
}
