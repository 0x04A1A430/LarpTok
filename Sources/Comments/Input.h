#pragma once
#import "../ModelAccess.h"

// Only affect the editor. Zero and sentinel values belong to the native configuration.
static inline BOOL LTLongCommentLimit(Class cls, NSString *getter, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "Q16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^NSUInteger(id owner) {
        NSUInteger limit = ((NSUInteger(*)(id,SEL))prior)(owner, sel);
        if (!limit || limit >= 2200 || ![prefs boolForKey:@"larptok.comments.longInput"]) return limit;
        return 2200;
    }), method_getTypeEncoding(method));
    return YES;
}

static inline BOOL LTReplyButton(Class cls, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(@"hasCommentPanelBtn");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id owner) {
        return [prefs boolForKey:@"larptok.comments.replyPost"] ||
            [prefs boolForKey:@"larptok.comments.replyStory"] ||
            ((_Bool(*)(id,SEL))prior)(owner, sel);
    }), method_getTypeEncoding(method));
    return YES;
}
