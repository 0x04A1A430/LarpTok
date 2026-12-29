#pragma once
#import "../ModelAccess.h"

// An untouched switch must leave TikTok's experiment assignment in control.
static inline NSNumber *LTDuoChoice(NSString *key) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:[@"larptok." stringByAppendingString:key]];
    return [value isKindOfClass:NSNumber.class] ? value : nil;
}

static inline BOOL LTInstallAdaptiveFold(Class gate) {
    Class meta = object_getClass(gate);
    SEL enabled = NSSelectorFromString(@"isEnabled");
    SEL width = NSSelectorFromString(@"appWidthThreshold");
    SEL forView = NSSelectorFromString(@"isEnabledForView:");
    Method flag = LTMethod(meta, enabled, "B16@0:8");
    Method threshold = LTMethod(meta, width, "d16@0:8");
    Method local = LTMethod(meta, forView, "B24@0:8@16");
    if (!flag || !threshold || !local) return NO;
    IMP original = method_getImplementation(flag);
    IMP originalWidth = method_getImplementation(threshold);
    IMP originalView = method_getImplementation(local);
    class_replaceMethod(meta, enabled, imp_implementationWithBlock(^_Bool(id owner) {
        NSNumber *choice = LTDuoChoice(@"tabs.adaptive");
        return choice ? choice.boolValue : ((_Bool(*)(id,SEL))original)(owner, enabled);
    }), method_getTypeEncoding(flag));
    class_replaceMethod(meta, width, imp_implementationWithBlock(^double(id owner) {
        return LTDuoChoice(@"tabs.adaptive").boolValue ? 0.0 :
            ((double(*)(id,SEL))originalWidth)(owner, width);
    }), method_getTypeEncoding(threshold));
    class_replaceMethod(meta, forView, imp_implementationWithBlock(^_Bool(id owner, id view) {
        NSNumber *choice = LTDuoChoice(@"tabs.adaptive");
        if (choice && !choice.boolValue) return 0;
        // Enabling removes only the width limit, retaining per-view eligibility.
        return ((_Bool(*)(id,SEL,id))originalView)(owner, forView, view);
    }), method_getTypeEncoding(local));
    return YES;
}
