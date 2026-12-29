#pragma once
#include <stdbool.h>
#include <stddef.h>

typedef enum {
    LTReplyFinished, LTReplyWaiting, LTReplySent, LTReplyLimited, LTReplyFailed
} LTReplyResult;

// Budget pauses are not failures. A stalled thread must not hold up the list.
static inline bool LTReplyAdvance(LTReplyResult result, size_t *retries) {
    if (result == LTReplyLimited) return false;
    if (result == LTReplyWaiting && ++*retries < 40) return false;
    *retries = 0;
    return result != LTReplySent;
}
