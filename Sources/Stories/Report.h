#pragma once
#import "../ModelAccess.h"

static inline BOOL LTStoryLocalOnly(NSUserDefaults *prefs) {
    return [prefs boolForKey:@"larptok.story.localSeen"] || [prefs boolForKey:@"larptok.story.noReport"];
}

// 48.3.0 has three report paths. Local markStoryReaded: is independent.
static inline BOOL LTBindStoryReports(Class manager, BOOL (^blocked)(void)) {
    NSArray *requests = @[@"reportMarkRead:", @"retryReportMarkReadIfNeeded:"];
    SEL send = NSSelectorFromString(@"_reportStoryRead:authorID:unlocked:retryCnt:");
    Method report = LTMethod(manager, send, "v48@0:8@16@24@32q40");
    if (!report || !blocked) return NO;
    for (NSString *name in requests)
        if (!LTMethod(manager, NSSelectorFromString(name), "v24@0:8@16")) return NO;

    // unlocked is an object in this ABI. Preserve it when forwarding.
    void (*forward)(id, SEL, id, id, id, NSInteger) = (void *)method_getImplementation(report);
    IMP hook = imp_implementationWithBlock(^(id owner, id story, id author, id unlocked, NSInteger retries) {
        if (!blocked()) forward(owner, send, story, author, unlocked, retries);
    });
    class_replaceMethod(manager, send, hook, method_getTypeEncoding(report));
    for (NSString *name in requests) {
        SEL sel = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(manager, sel);
        void (*original)(id, SEL, id) = (void *)method_getImplementation(method);
        class_replaceMethod(manager, sel, imp_implementationWithBlock(^(id owner, id item) {
            if (!blocked()) original(owner, sel, item);
        }), method_getTypeEncoding(method));
    }
    return YES;
}
