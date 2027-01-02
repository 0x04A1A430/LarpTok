#import "../Runtime.h"
#import "Expand.h"

static char lastCountKey, scheduledKey, collapsedKey, sentKey, runKey;
static LTReplyBudget budget;

static BOOL visibleFooter(UIView *view) {
    if (!view.window.isKeyWindow || UIApplication.sharedApplication.applicationState != UIApplicationStateActive)
        return NO;
    UIViewController *top = LTTopController(view.window);
    if (!top.viewIfLoaded || ![view isDescendantOfView:top.viewIfLoaded]) return NO;
    CGRect rect = view.bounds;
    for (UIView *node = view; node; node = node.superview) {
        if (node.hidden || node.alpha < 0.01) return NO;
        if (node.clipsToBounds || node == view.window) rect = CGRectIntersection(rect, node.bounds);
        if (CGRectIsEmpty(rect)) return NO;
        if (node.superview) rect = [node convertRect:rect toView:node.superview];
    }
    return YES;
}

LTReplyResult LTStepReply(id footer, NSObject *runToken) {
    id model = LTObject(footer, @"subCommentInfo");
    if (!model || !visibleFooter(footer)) return runToken ? LTReplyWaiting : LTReplyFinished;
    if (objc_getAssociatedObject(model, &collapsedKey)) return LTReplyFinished;
    if (LTRepliesLoading(footer, model)) return LTReplyWaiting;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    NSNumber *last = objc_getAssociatedObject(model, &lastCountKey);
    NSArray *comments = LTObject(model, @"subComments");
    if (comments && ![comments isKindOfClass:NSArray.class]) return LTReplyFinished;
    if (last && LTReplyPending(last.unsignedIntegerValue, comments.count,
        [objc_getAssociatedObject(model, &sentKey) doubleValue], now)) return LTReplyWaiting;
    // A user-started second pass may retry a stalled request once. Never
    // retry it on layout, automatic scrolling or within the same pass.
    if (runToken && objc_getAssociatedObject(model, &runKey) != runToken) last = nil;
    if (!LTCanExpandReplies(footer, model, last)) return LTReplyFinished;
    if (LTReplyWait(&budget, now) > 0) return LTReplyLimited;
    if (runToken) objc_setAssociatedObject(model, &runKey, runToken, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(model, &lastCountKey, @(comments.count), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if ([footer accessibilityActivate]) {
        objc_setAssociatedObject(model, &sentKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"comments.expandAll", 1);
        return LTReplySent;
    }
    LTRecord(@"comments.expandUnavailable", 1);
    return LTReplyFailed;
}

static void queueReplies(UIView *footer, id info, NSTimeInterval delay, NSUInteger remaining) {
    if (!info || objc_getAssociatedObject(info, &collapsedKey) ||
        objc_getAssociatedObject(footer, &scheduledKey) == info) return;
    objc_setAssociatedObject(footer, &scheduledKey, info, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakFooter = footer;
    __weak id weakInfo = info;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *view = weakFooter;
        id model = weakInfo;
        if (!view || !model || objc_getAssociatedObject(view, &scheduledKey) != model) return;
        objc_setAssociatedObject(view, &scheduledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!LTEnabled(@"comments.expandAll") || LTBatchRunning(view) || LTObject(view, @"subCommentInfo") != model) return;
        LTReplyResult result = LTStepReply(view, nil);
        if (result == LTReplyWaiting && remaining) queueReplies(view, model, 0.5, remaining - 1);
        if (result == LTReplyLimited) queueReplies(view, model,
            MAX(0.1, budget.next[budget.index] - NSProcessInfo.processInfo.systemUptime + 0.05), remaining);
        if (result == LTReplySent) queueReplies(view, model, 0.5, 12);
    });
}

static void scheduleReplies(UIView *footer) {
    if (NSThread.isMainThread && LTEnabled(@"comments.expandAll"))
        queueReplies(footer, LTObject(footer, @"subCommentInfo"), 0.15, 12);
}

static char observeInstalledKey;

static void observeFooter(Class cls, NSString *name) {
    if (!cls) return;
    NSMutableSet<NSString *> *installed = objc_getAssociatedObject(cls, &observeInstalledKey);
    if ([installed containsObject:name]) return;
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "v32@0:8@16@24");
    if (!method) return;
    if (!installed) {
        installed = [NSMutableSet set];
        objc_setAssociatedObject(cls, &observeInstalledKey, installed, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [installed addObject:name];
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
    LTInstallReplyBatch();
    if (!ready) return;
    for (NSString *name in @[@"hiddenButtonTapped:", @"expandButtonTapped:"]) {
        SEL tap = NSSelectorFromString(name);
        Method handler = LTMethod(footer, tap, "v24@0:8@16");
        if (!handler) continue;
        BOOL hide = [name isEqual:@"hiddenButtonTapped:"];
        void (*original)(id, SEL, id) = (void *)method_getImplementation(handler);
        class_replaceMethod(footer, tap, imp_implementationWithBlock(^(UIView *view, id sender) {
            id info = LTObject(view, @"subCommentInfo");
            if (info && (LTEnabled(@"comments.expandAll") || LTBatchRunning(view) || objc_getAssociatedObject(info, &collapsedKey))) {
                objc_setAssociatedObject(info, &collapsedKey, hide ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                NSArray *comments = LTObject(info, @"subComments");
                if (!hide && [comments isKindOfClass:NSArray.class]) {
                    objc_setAssociatedObject(info, &lastCountKey, @(comments.count), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    objc_setAssociatedObject(info, &sentKey, @(NSProcessInfo.processInfo.systemUptime),
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
            original(view, tap, sender);
        }), method_getTypeEncoding(handler));
    }
    LTAfter(@"AWESubCommentFooterView", @"updateExpandButtonHiddenState", ^(id view) { scheduleReplies(view); });
    LTAfter(@"AWESubCommentFooterView", @"p_updateFooterExpandAndHideVisibility", ^(id view) { scheduleReplies(view); });
    observeFooter(footer, @"willDisplayWithCommentListManager:mainComment:");
    observeFooter(footer, @"updateWithSubCommentInfo:mainComment:");
}
