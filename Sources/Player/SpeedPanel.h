#pragma once
#import "../ModelAccess.h"
#include <math.h>

void LTInstallSpeedPanel(void);

static inline BOOL LTHorizontalMotion(double x, double y) {
    return isfinite(x) && isfinite(y) && fabs(x) > fabs(y);
}

static inline BOOL LTNeedsTripleSpeed(id values) {
    if (![values isKindOfClass:NSArray.class] || ![values count]) return NO;
    BOOL hasNormal = NO, hasFast = NO;
    for (id raw in values) {
        id value = raw;
        if ([value isKindOfClass:NSString.class]) value = [value stringByReplacingOccurrencesOfString:@"," withString:@"."];
        else if (![value isKindOfClass:NSNumber.class]) return NO;
        double rate = [value doubleValue];
        if (!isfinite(rate) || rate <= 0 || rate == 3) return NO;
        if (rate == 1) hasNormal = YES;
        if (rate > 1) hasFast = YES;
    }
    return hasNormal && hasFast;
}

static inline BOOL LTChangeSpeed(id player, double rate) {
    SEL action = NSSelectorFromString(@"changeToSpeed:");
    Method m = LTMethod(object_getClass(player), action, "v24@0:8d16");
    if (!m || !(rate >= 0.5 && rate <= 3)) return NO;
    ((void(*)(id,SEL,double))method_getImplementation(m))(player, action, rate);
    return YES;
}
