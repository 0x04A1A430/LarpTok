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

typedef enum { LTPageScan, LTPageScroll, LTPageWait, LTPageDone } LTPageAction;

// Only an explicit full-list run follows pagination. Never rescan old sections
// if the table shrinks or a delayed response arrives after the run ends.
static inline LTPageAction LTReplyPage(bool follow, size_t section, size_t available,
                                     size_t *total, size_t *waits) {
    if (follow && available > *total) {
        *total = available;
        *waits = 0;
    }
    if (section < *total && section < available) return LTPageScan;
    if (!follow || available < *total || *waits >= 20) return LTPageDone;
    return (*waits)++ == 0 ? LTPageScroll : LTPageWait;
}

// A successful tap can precede both the loading flag and the new rows.
static inline bool LTReplyPending(size_t previous, size_t current, double sent, double now) {
    return current == previous && sent > 0 && now >= sent && now - sent < 3.0;
}

// UIKit can temporarily remove a footer while inserting the next page. Count
// consecutive missing views separately from scroll and network waits.
static inline LTReplyResult LTReplyMissingFooter(size_t *missing) {
    return ++*missing < 7 ? LTReplyWaiting : LTReplyFinished;
}

// Budget pauses are not failures. A stalled thread must not hold up the list.
static inline bool LTReplyAdvance(LTReplyResult result, size_t *retries) {
    if (result == LTReplyLimited) return false;
    if (result == LTReplyWaiting && ++*retries < 40) return false;
    *retries = 0;
    return result != LTReplySent;
}
