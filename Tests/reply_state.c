#include "../Sources/Comments/ReplyState.h"
#include <assert.h>

int main(void) {
    size_t total = 2, waits = 0;
    assert(LTReplyPage(false, 2, 4, &total, &waits) == LTPageDone && total == 2);
    assert(LTReplyPage(true, 2, 2, &total, &waits) == LTPageScroll);
    assert(LTReplyPage(true, 2, 2, &total, &waits) == LTPageWait);
    assert(LTReplyPage(true, 2, 7, &total, &waits) == LTPageScan && total == 7 && !waits);
    assert(LTReplyPage(true, 7, 6, &total, &waits) == LTPageDone);
    assert(LTReplyPage(true, 7, 7, &total, &waits) == LTPageScroll);
    for (int i = 1; i < 20; i++) assert(LTReplyPage(true, 7, 7, &total, &waits) == LTPageWait);
    assert(LTReplyPage(true, 7, 7, &total, &waits) == LTPageDone);
    assert(LTReplyPending(0, 0, 12, 12.6));
    assert(LTReplyPending(3, 3, 12, 14.99));
    assert(!LTReplyPending(3, 4, 12, 12.1));
    assert(!LTReplyPending(3, 3, 12, 15));
    assert(!LTReplyPending(3, 3, 12, 11));
    assert(!LTReplyPending(3, 3, 0, 1));
    assert(LTReplySkipEmpty(0, 0, false));
    assert(LTReplySkipEmpty(0.01, 0, false));
    assert(!LTReplySkipEmpty(44, 0, false));
    assert(!LTReplySkipEmpty(0, 1, false));
    assert(!LTReplySkipEmpty(0, 0, true));
    assert(!LTReplySkipEmpty(-1, 0, false));
    // Two batches of empty sections, followed by a real thread.
    const double heights[LTReplyScanLimit * 2 + 2] = {[LTReplyScanLimit * 2] = 44};
    size_t index = 0;
    for (size_t tick = 0; tick < 3; ++tick) {
        for (size_t i = 0; i < LTReplyScanLimit && index < sizeof heights / sizeof heights[0]; ++i) {
            if (!LTReplySkipEmpty(heights[index], 0, false)) break;
            ++index;
        }
        assert(index == (tick == 0 ? LTReplyScanLimit : 2 * LTReplyScanLimit));
    }
    size_t retries = 0;
    // A visible footer disappears during insertion and returns on the same thread.
    size_t missing = 0;
    assert(!LTReplySkipEmpty(44, retries, true));
    assert(!LTReplyAdvance(LTReplySent, &retries));
    for (int i = 0; i < 5; ++i) {
        assert(!LTReplySkipEmpty(0, retries, true));
        assert(!LTReplyAdvance(LTReplyMissingFooter(&missing), &retries));
    }
    assert(!LTReplySkipEmpty(44, retries, true));
    missing = 0;
    assert(!LTReplyAdvance(LTReplySent, &retries) && !retries);
    // A genuinely removed footer must not stall the batch.
    for (int i = 0; i < 6; ++i)
        assert(!LTReplyAdvance(LTReplyMissingFooter(&missing), &retries));
    assert(LTReplyAdvance(LTReplyMissingFooter(&missing), &retries) && !retries);
    for (int i = 0; i < 39; ++i) assert(!LTReplyAdvance(LTReplyWaiting, &retries));
    for (int i = 0; i < 60; ++i) assert(!LTReplyAdvance(LTReplyLimited, &retries));
    assert(retries == 39);
    assert(!LTReplyAdvance(LTReplySent, &retries) && !retries);
    for (int i = 0; i < 39; ++i) assert(!LTReplyAdvance(LTReplyWaiting, &retries));
    assert(LTReplyAdvance(LTReplyWaiting, &retries) && !retries);
    assert(LTReplyAdvance(LTReplyFailed, &retries));
    assert(LTReplyAdvance(LTReplyFinished, &retries));
    return 0;
}
