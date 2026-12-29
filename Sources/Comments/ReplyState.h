#pragma once
#include <stdbool.h>
#include <stddef.h>

typedef enum {
    LTReplyFinished, LTReplyWaiting, LTReplySent, LTReplyLimited, LTReplyFailed
} LTReplyResult;

// Skip only settled, empty sections. Yield periodically on long lists, and
// keep the current section while its replies are being inserted.
static inline bool LTReplySkipEmpty(double height, size_t retries, bool positioned) {
    return !positioned && !retries && height >= 0 && height <= 1;
}

enum { LTReplyScanLimit = 12 };

// Budget pauses are not failures. A stalled thread must not hold up the list.
static inline bool LTReplyAdvance(LTReplyResult result, size_t *retries) {
    if (result == LTReplyLimited) return false;
    if (result == LTReplyWaiting && ++*retries < 40) return false;
    *retries = 0;
    return result != LTReplySent;
}
