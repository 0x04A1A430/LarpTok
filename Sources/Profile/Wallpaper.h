#pragma once
#import "../ModelAccess.h"

static inline BOOL LTEnableWallpaper(Class cls, NSUserDefaults *prefs) {
    SEL selector = NSSelectorFromString(@"profileBgInAllowList");
    // Both getters expose an integer experiment group, not a BOOL.
    Method getter = LTMethod(cls, selector, "q16@0:8");
    if (!getter) return NO;
    IMP previous = method_getImplementation(getter);
    IMP replacement = imp_implementationWithBlock(^NSInteger(id owner) {
        NSInteger group = ((NSInteger (*)(id, SEL))previous)(owner, selector);
        if (group == 0 && [prefs boolForKey:@"larptok.profile.enableBackground"]) return 1;
        return group;
    });
    class_replaceMethod(cls, selector, replacement, method_getTypeEncoding(getter));
    return YES;
}
