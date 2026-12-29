#pragma once
#import "../ModelAccess.h"

static inline BOOL LTGateCommentShrink(Class manager, NSString *name, BOOL (^keepVideo)(void)) {
    SEL selector = NSSelectorFromString(name);
    Method method = LTMethod(manager, selector, "B16@0:8");
    if (!method || !keepVideo) return NO;
    IMP original = method_getImplementation(method);
    // Leave unrelated video transforms and the panel's own animation callbacks intact.
    IMP hook = imp_implementationWithBlock(^_Bool(id owner) {
        return !keepVideo() && ((_Bool (*)(id, SEL))original)(owner, selector);
    });
    class_replaceMethod(manager, selector, hook, method_getTypeEncoding(method));
    return YES;
}

static inline BOOL LTInstallCommentMotion(Class arch, BOOL (^keepVideo)(void)) {
    // Both misspellings are part of TikTok's 48.3.0 selector. This moves the
    // video separately from the interactive sheet and its completion blocks.
    SEL move = NSSelectorFromString(@"executeFullScreenVideoTransfromWithDuration:orginTopOffset:finalTopOffset:");
    Method method = LTMethod(arch, move, "v40@0:8d16d24d32");
    if (!method || !keepVideo) return NO;
    void (*original)(id, SEL, double, double, double) = (void *)method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id owner, double duration, double from, double to) {
        if (!keepVideo()) original(owner, move, duration, from, to);
    });
    class_replaceMethod(arch, move, hook, method_getTypeEncoding(method));
    LTGateCommentShrink(arch, @"p_containerResizeRefitsVideoShrink", keepVideo);
    return YES;
}

static inline BOOL LTInstallVideoPosition(Class manager, BOOL (^keepVideo)(void)) {
    BOOL shrink = LTGateCommentShrink(manager, @"shouldShrinkInComment", keepVideo);
    BOOL motion = LTInstallCommentMotion(NSClassFromString(@"TTKCommentArchViewComponent"), keepVideo);
    return motion || shrink;
}
