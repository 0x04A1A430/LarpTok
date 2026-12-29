#import "../Runtime.h"

static __weak UIAlertController *pending;
static __weak UIView *pendingSource;
static BOOL replayingHome;
static __weak UIViewController *pullingFeed;

static void callIfPresent(id owner, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    Method method = LTMethod(object_getClass(owner), selector, "v16@0:8");
    if (method) ((void (*)(id, SEL))method_getImplementation(method))(owner, selector);
}

static void confirm(UIView *view, NSString *key, NSString *message, dispatch_block_t perform, dispatch_block_t cancel) {
    if (pending.presentingViewController) {
        if (view != pendingSource) cancel();
        return;
    }
    UIWindow *window = view.window;
    UIViewController *presenter = LTTopController(window);
    if (!window.isKeyWindow || !presenter || presenter.isBeingDismissed ||
        [presenter isKindOfClass:UIAlertController.class] || ![view isDescendantOfView:presenter.viewIfLoaded]) {
        cancel();
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
        style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) { cancel(); }]];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Обновить", @"Refresh")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (view.window == window && window.isKeyWindow) perform();
            else cancel();
        }]];
    pending = alert;
    pendingSource = view;
    LTRecord(key, 1);
    [presenter presentViewController:alert animated:YES completion:nil];
}

static void installHome(void) {
    Class cls = NSClassFromString(@"TTKTabBarHomepageItem");
    NSString *key = @"confirm.refreshHome";
    BOOL found = NO;
    for (NSString *name in @[@"itemDidRepeatClickWhenSelected", @"itemDidRepeatClickWhenRepeatSelect",
                             @"customHandleDoubleClick"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = LTMethod(cls, sel, "v16@0:8");
        if (!method) continue;
        found = YES;
        void (*original)(id, SEL) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner) {
            if (!NSThread.isMainThread || replayingHome || !LTEnabled(key) || !LTFlag(owner, @"p_refreshable")) {
                original(owner, sel);
                return;
            }
            UIViewController *root = LTObject(owner, @"rootViewController");
            if (![root isKindOfClass:UIViewController.class] || !root.viewIfLoaded.window) {
                original(owner, sel);
                return;
            }
            confirm(root.viewIfLoaded, key, LTTitle(@"Обновить главную ленту?", @"Refresh the Home feed?"), ^{
                // One repeat handler can synchronously dispatch to another.
                replayingHome = YES;
                @try { original(owner, sel); }
                @finally { replayingHome = NO; }
            }, ^{ callIfPresent(owner, @"p_cancelHomeButtonLoadingIfNeeded"); });
        }), method_getTypeEncoding(method));
    }
    LTRecord(key, found ? 0 : -1);
}

static BOOL feedPage(UIViewController *owner) {
    id container = LTObject(owner, @"contentViewController");
    id current = LTObject(container, @"currentFeedVC");
    id page = LTObject(current, @"pageName") ?: LTObject(owner, @"selectedPageName");
    return [page isKindOfClass:NSString.class] &&
        [@[@"homepage_hot", @"homepage_follow", @"homepage_following"] containsObject:page];
}

static void installFeedPull(void) {
    Class cls = NSClassFromString(@"AWEFeedRootViewController");
    NSString *key = @"confirm.refreshFeed";
    SEL pan = NSSelectorFromString(@"handlePanGesture:");
    SEL refresh = NSSelectorFromString(@"refreshWithType:completion:");
    Method gesture = LTMethod(cls, pan, "v24@0:8@16");
    Method method = LTMethod(cls, refresh, "v32@0:8q16@?24");
    BOOL available = gesture && method && LTMethod(cls, NSSelectorFromString(@"cancelRefreshing"), "v16@0:8");
    LTRecord(key, available ? 0 : -1);
    if (!available) return;
    void (*handle)(id, SEL, id) = (void *)method_getImplementation(gesture);
    void (*original)(id, SEL, NSInteger, id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, pan, imp_implementationWithBlock(^(UIViewController *owner, UIPanGestureRecognizer *sender) {
        if (!NSThread.isMainThread || ![sender isKindOfClass:UIPanGestureRecognizer.class] ||
            (sender.state != UIGestureRecognizerStateChanged && sender.state != UIGestureRecognizerStateEnded) ||
            [sender translationInView:sender.view].y <= 0 || !LTEnabled(key)) {
            handle(owner, pan, sender);
            return;
        }
        // Only refreshes requested inside this pan callback are user pulls.
        UIViewController *prior = pullingFeed;
        pullingFeed = owner;
        @try { handle(owner, pan, sender); }
        @finally { pullingFeed = prior; }
    }), method_getTypeEncoding(gesture));
    class_replaceMethod(cls, refresh, imp_implementationWithBlock(^(UIViewController *owner, NSInteger type, id completion) {
        if (!NSThread.isMainThread || owner != pullingFeed || !feedPage(owner)) {
            original(owner, refresh, type, completion);
            return;
        }
        id callback = [completion copy];
        confirm(owner.viewIfLoaded, key, LTTitle(@"Обновить ленту?", @"Refresh the feed?"), ^{
            original(owner, refresh, type, callback);
        }, ^{ callIfPresent(owner, @"cancelRefreshing"); });
    }), method_getTypeEncoding(method));
}

static BOOL inboxPull(UIView *header) {
    UIScrollView *scroll = LTObject(header, @"scrollView");
    if (![scroll isKindOfClass:UIScrollView.class] || !scroll.window ||
        scroll.contentOffset.y >= -scroll.adjustedContentInset.top) return NO;
    UIPanGestureRecognizer *pan = scroll.panGestureRecognizer;
    if (!(scroll.dragging || scroll.decelerating || pan.state == UIGestureRecognizerStateEnded) ||
        [pan translationInView:scroll].y <= 0) return NO;
    for (UIResponder *node = scroll.nextResponder; node; node = node.nextResponder) {
        if ([node isKindOfClass:NSClassFromString(@"TTKInboxWidgetViewController")])
            return LTObject(node, @"headerRefresher") == header;
        if ([node isKindOfClass:NSClassFromString(@"AWEIMMessageListViewController")])
            return LTObject(node, @"loadMoreHeaderView") == header;
    }
    return NO;
}

static void installInboxPull(void) {
    Class cls = NSClassFromString(@"MJRefreshHeader");
    NSString *key = @"confirm.refreshInbox";
    SEL sel = NSSelectorFromString(@"beginRefreshing");
    Method method = LTMethod(cls, sel, "v16@0:8");
    BOOL available = method && LTMethod(cls, NSSelectorFromString(@"endRefreshing"), "v16@0:8");
    LTRecord(key, available ? 0 : -1);
    if (!available) return;
    void (*original)(id, SEL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIView *header) {
        if (NSThread.isMainThread && header == pendingSource && pending.presentingViewController) return;
        if (!NSThread.isMainThread || !LTEnabled(key) || !inboxPull(header)) {
            original(header, sel);
            return;
        }
        confirm(header, key, LTTitle(@"Обновить сообщения?", @"Refresh messages?"), ^{
            original(header, sel);
        }, ^{ callIfPresent(header, @"endRefreshing"); });
    }), method_getTypeEncoding(method));
}

void LTInstallRefresh(void) {
    installHome();
    installFeedPull();
    installInboxPull();
}
