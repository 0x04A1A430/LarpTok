#include "../Sources/Chat/ReadAll.h"
#include <assert.h>

int main(void) {
    assert(!LTNoticeUpdated(NAN, 1));
    assert(!LTNoticeUpdated(-1, 0));
    assert(!LTNoticeUpdated(2, 1));
    assert(!LTNoticeUpdated(2, 2));
    assert(!LTNoticeUpdated(2, INFINITY));
    assert(LTNoticeUpdated(2, 3));
    for (int step = LTReadLoading; step <= LTReadDone; ++step) {
        for (int callback = LTReadLoading; callback <= LTReadDone; ++callback) {
            for (int active = 0; active <= 1; ++active) {
                LTReadStage phase = (LTReadStage)step;
                LTReadStage event = (LTReadStage)callback;
                bool valid = step == callback && step < LTReadDone;
                assert(LTAdvanceRead(&phase, event, active) == (valid && active));
                int target = !valid ? step : active ? step + 1 : LTReadDone;
                assert((int)phase == target);
                assert(!LTAdvanceRead(&phase, event, true));
                assert((int)phase == target);
            }
        }
    }
    return 0;
}
