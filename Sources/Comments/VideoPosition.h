#pragma once
#import "../ModelAccess.h"

static inline BOOL LTInstallVideoPosition(Class manager, BOOL (^keepVideo)(void)) {
    SEL selector = NSSelectorFromString(@"shouldShrinkInComment");
    Method method = LTMethod(manager, selector, "B16@0:8");
    if (!method) return NO;
    IMP original = method_getImplementation(method);
    // Leave unrelated video transforms and the panel's own animation callbacks intact.
    IMP hook = imp_implementationWithBlock(^_Bool(id owner) {
        return !keepVideo() && ((_Bool (*)(id, SEL))original)(owner, selector);
    });
    class_replaceMethod(manager, selector, hook, method_getTypeEncoding(method));
    return YES;
}
