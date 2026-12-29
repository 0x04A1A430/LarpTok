#include "../Sources/Comments/ReplyState.h"
#include <assert.h>

int main(void) {
    size_t retries = 0;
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
