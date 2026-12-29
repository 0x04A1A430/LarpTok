#pragma once
#include <stdbool.h>
#include <math.h>

#ifdef __OBJC__
#import "../ModelAccess.h"
static inline double LTNoticeTime(id service) {
    SEL sel = NSSelectorFromString(@"serverTime");
    Method getter = LTMethod(object_getClass(service), sel, "d16@0:8");
    return getter ? ((double (*)(id, SEL))method_getImplementation(getter))(service, sel) : NAN;
}
#endif

static inline bool LTNoticeUpdated(double before, double after) {
    return isfinite(before) && isfinite(after) && before >= 0 && after > before;
}

typedef enum {
    LTReadLoading, LTReadMarking, LTReadChecking, LTReadDone
} LTReadStage;

// Completions can arrive after a timeout or twice. A duplicate must never
// repeat an action or make a later request look successful.
static inline bool LTAdvanceRead(LTReadStage *stage, LTReadStage expected, bool active) {
    if (*stage != expected || expected == LTReadDone) return false;
    *stage = active ? (LTReadStage)(expected + 1) : LTReadDone;
    return active;
}
