#pragma once
#import "../ModelAccess.h"
#include <stdlib.h>

static inline NSMutableSet *LTVideoHookSet(void) {
    static NSMutableSet *set;
    if (!set) set = [NSMutableSet set];
    return set;
}

static inline BOOL LTTakeVideoHook(Class cls, SEL sel) {
    if (!cls || !sel) return NO;
    NSString *key = [NSString stringWithFormat:@"%s|%s", class_getName(cls), sel_getName(sel)];
    NSMutableSet *set = LTVideoHookSet();
    if ([set containsObject:key]) return NO;
    [set addObject:key];
    return YES;
}

static inline BOOL LTGateCommentShrink(Class cls, NSString *name, BOOL (^keepVideo)(void)) {
    SEL selector = NSSelectorFromString(name);
    Method method = LTMethod(cls, selector, "B16@0:8");
    if (!method || !keepVideo) return NO;
    if (LTTakeVideoHook(cls, selector)) {
        IMP original = method_getImplementation(method);
        // Leave unrelated video transforms and the panel's own animation callbacks intact.
        IMP hook = imp_implementationWithBlock(^_Bool(id owner) {
            return !keepVideo() && ((_Bool (*)(id, SEL))original)(owner, selector);
        });
        class_replaceMethod(cls, selector, hook, method_getTypeEncoding(method));
    }
    return YES;
}

static inline BOOL LTGateCommentMove(Class cls, NSString *name, BOOL (^keepVideo)(void)) {
    SEL move = NSSelectorFromString(name);
    Method method = LTMethod(cls, move, "v40@0:8d16d24d32");
    if (!method || !keepVideo) return NO;
    if (LTTakeVideoHook(cls, move)) {
        void (*original)(id, SEL, double, double, double) = (void *)method_getImplementation(method);
        IMP hook = imp_implementationWithBlock(^(id owner, double duration, double from, double to) {
            if (!keepVideo()) original(owner, move, duration, from, to);
        });
        class_replaceMethod(cls, move, hook, method_getTypeEncoding(method));
    }
    return YES;
}

static inline BOOL LTInstallCommentMotion(Class cls, BOOL (^keepVideo)(void)) {
    // TikTok 48.3 uses several spellings of the full-screen video motion
    // selector; gate all of them so comments never move the video away.
    BOOL moved = NO;
    for (NSString *name in @[@"executeFullScreenVideoTransfromWithDuration:orginTopOffset:finalTopOffset:",
                             @"executeFullScreenVideoTransfromWithDuration:originTopOffset:finalTopOffset:",
                             @"executeFullScreenVideoTransformWithDuration:originTopOffset:finalTopOffset:",
                             @"executeFullScreenVideoTransformWithDuration:orginTopOffset:finalTopOffset:"])
        moved |= LTGateCommentMove(cls, name, keepVideo);
    BOOL refit = LTGateCommentShrink(cls, @"p_containerResizeRefitsVideoShrink", keepVideo);
    refit |= LTGateCommentShrink(cls, @"containerResizeRefitsVideoShrink", keepVideo);
    refit |= LTGateCommentShrink(cls, @"shouldShrinkVideoForComment", keepVideo);
    return moved || refit;
}

static inline BOOL LTInstallVideoPosition(Class manager, BOOL (^keepVideo)(void)) {
    BOOL shrink = LTGateCommentShrink(manager, @"shouldShrinkInComment", keepVideo);
    BOOL motion = LTInstallCommentMotion(NSClassFromString(@"TTKCommentArchViewComponent"), keepVideo);
    return motion || shrink;
}

static inline BOOL LTCommentOwnsMethod(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL found = NO;
    for (unsigned int i = 0; i < count; i++) {
        if (sel_isEqual(method_getName(methods[i]), sel)) {
            found = YES;
            break;
        }
    }
    free(methods);
    return found;
}

// Comment sheet classes can be loaded lazily and their internal video manager
// names differ between TikTok builds. Hook every loaded owner of the relevant
// selectors instead of only two fixed class names.
static inline void LTScanCommentVideoHooks(BOOL (^keepVideo)(void)) {
    if (!keepVideo) return;
    Class manager = NSClassFromString(@"TTKPlayInteractionVideoTransformManager");
    Class arch = NSClassFromString(@"TTKCommentArchViewComponent");
    if (manager) LTGateCommentShrink(manager, @"shouldShrinkInComment", keepVideo);
    if (arch) LTInstallCommentMotion(arch, keepVideo);
    static int scans;
    if (scans++ >= 4) return;
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    __unsafe_unretained Class *classes = (__unsafe_unretained Class *)malloc((size_t)count * sizeof(Class));
    if (!classes) return;
    count = objc_getClassList(classes, count);
    NSArray<NSString *> *shrinkNames = @[@"shouldShrinkInComment", @"p_containerResizeRefitsVideoShrink",
        @"containerResizeRefitsVideoShrink", @"shouldShrinkVideoForComment"];
    NSArray<NSString *> *motionNames = @[@"executeFullScreenVideoTransfromWithDuration:orginTopOffset:finalTopOffset:",
        @"executeFullScreenVideoTransfromWithDuration:originTopOffset:finalTopOffset:",
        @"executeFullScreenVideoTransformWithDuration:originTopOffset:finalTopOffset:",
        @"executeFullScreenVideoTransformWithDuration:orginTopOffset:finalTopOffset:"];
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        const char *name = class_getName(cls);
        if (!name || (!strstr(name, "Comment") && !strstr(name, "Video") &&
                      !strstr(name, "PlayInteraction") && !strstr(name, "Arch"))) continue;
        for (NSString *gate in shrinkNames) {
            SEL sel = NSSelectorFromString(gate);
            if (LTCommentOwnsMethod(cls, sel)) LTGateCommentShrink(cls, gate, keepVideo);
        }
        for (NSString *motion in motionNames) {
            SEL sel = NSSelectorFromString(motion);
            if (LTCommentOwnsMethod(cls, sel)) LTGateCommentMove(cls, motion, keepVideo);
        }
    }
    free(classes);
}
