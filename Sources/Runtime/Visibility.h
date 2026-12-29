#pragma once
#import "../ModelAccess.h"

// Only override zero-argument Boolean getters while the option is active.
static inline BOOL LTOverrideFlag(Class cls, NSString *getter, NSString *key, BOOL value, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    NSString *fullKey = [@"larptok." stringByAppendingString:key];
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id owner) {
        if ([prefs boolForKey:fullKey]) return value;
        return ((_Bool(*)(id,SEL))prior)(owner, sel);
    }), method_getTypeEncoding(method));
    return YES;
}
