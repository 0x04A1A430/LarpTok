#import "../Runtime.h"
#import "Expand.h"

static char lastCountKey, scheduledKey, attemptsKey;

// Bound requests even if TikTok replaces its reply model after every load.
static BOOL allowReplyRequest(id info) {
    static NSTimeInterval windowStart;
    static NSUInteger requests;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now - windowStart >= 60) { windowStart = now; requests = 0; }
    NSUInteger attempts = [objc_getAssociatedObject(info, &attemptsKey) unsignedIntegerValue];
    if (requests >= 12 || attempts >= 3) return NO;
    objc_setAssociatedObject(info, &attemptsKey, @(attempts + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    requests++;
    return YES;
}

static void scheduleReplies(UIView *footer) {
    if (!LTEnabled(@"comments.expandAll") || objc_getAssociatedObject(footer, &scheduledKey)) return;
    id info = LTObject(footer, @"subCommentInfo");
    if (!info) return;
    objc_setAssociatedObject(footer, &scheduledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakFooter = footer;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *view = weakFooter;
        if (!view) return;
        objc_setAssociatedObject(view, &scheduledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!LTEnabled(@"comments.expandAll") || !view.window || view.hidden || view.alpha < 0.01) return;
        if (!CGRectIntersectsRect(view.window.bounds, [view convertRect:view.bounds toView:view.window])) return;
        if (!LTCanExpandReplies(view, info, objc_getAssociatedObject(info, &lastCountKey))) return;
        if (!allowReplyRequest(info)) return;
        NSArray *comments = LTObject(info, @"subComments");
        objc_setAssociatedObject(info, &lastCountKey, @(comments.count), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([view accessibilityActivate]) LTRecord(@"comments.expandAll", 1);
        else LTRecord(@"comments.expandUnavailable", 1);
    });
}

static void observeFooter(Class cls, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "v32@0:8@16@24");
    if (!method) return;
    IMP original = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIView *view, id source, id comment) {
        ((void(*)(id, SEL, id, id))original)(view, sel, source, comment);
        scheduleReplies(view);
    }), method_getTypeEncoding(method));
}

static void overrideFlag(Class cls, NSString *name, NSString *key, BOOL enabledValue) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "B16@0:8");
    LTRecord(key, method ? 0 : -1);
    if (!method) return;
    IMP original = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id owner) {
        if (!LTEnabled(key)) return ((_Bool(*)(id, SEL))original)(owner, sel);
        LTRecord(key, 1);
        return enabledValue;
    }), method_getTypeEncoding(method));
}

void LTInstallExpand(void) {
    overrideFlag(NSClassFromString(@"AWECommentModel"), @"ui_hasUnFold", @"comments.expand", YES);
    overrideFlag(object_getClass(NSClassFromString(@"AWEIMAppSettingsManager")),
                 @"enableTextMessageBigEmoji", @"chat.smallEmoji", NO);
    overrideFlag(NSClassFromString(@"AWEIMTextMessage"), @"isBigEmojiCandidate", @"chat.smallEmoji", NO);
    overrideFlag(NSClassFromString(@"AWEIMTextCellRenderContext"),
                 @"showsBigEmojiWithoutBubble", @"chat.smallEmoji", NO);
    overrideFlag(NSClassFromString(@"AWEIMTextMessageCellViewModel"),
                 @"shouldShowBigEmojisWithoutBubble", @"chat.smallEmoji", NO);
    Class footer = NSClassFromString(@"AWESubCommentFooterView");
    BOOL ready = LTMethod(footer, @selector(accessibilityActivate), "B16@0:8") &&
                 LTMethod(footer, NSSelectorFromString(@"shouldExpandWhenTapped"), "B16@0:8") &&
                 LTMethod(footer, NSSelectorFromString(@"willDisplayWithCommentListManager:mainComment:"), "v32@0:8@16@24");
    LTRecord(@"comments.expandAll", ready ? 0 : -1);
    if (!ready) return;
    observeFooter(footer, @"willDisplayWithCommentListManager:mainComment:");
    observeFooter(footer, @"updateWithSubCommentInfo:mainComment:");
}
