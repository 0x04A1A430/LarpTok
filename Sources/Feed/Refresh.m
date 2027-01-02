#import "../Runtime.h"
#import "Refresh.h"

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
        style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *action) { cancel(); }]];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Обновить", @"Refresh")
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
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

static NSString *feedPage(UIViewController *owner) {
    id container = LTObject(owner, @"contentViewController");
    id current = LTObject(container, @"currentFeedVC");
    id page = LTObject(current, @"pageName") ?: LTObject(owner, @"selectedPageName");
    return [page isKindOfClass:NSString.class] &&
        [@[@"homepage_hot", @"homepage_follow", @"homepage_following"] containsObject:page] ? page : nil;
}

static BOOL downward(UIPanGestureRecognizer *pan) {
    static char trackedKey;
    BOOL changed = pan.state == UIGestureRecognizerStateChanged;
    BOOL ended = pan.state == UIGestureRecognizerStateEnded;
    BOOL tracked = objc_getAssociatedObject(pan, &trackedKey) != nil;
    if (!changed && tracked) objc_setAssociatedObject(pan, &trackedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!changed && !ended) return NO;
    CGPoint delta = [pan translationInView:pan.view];
    BOOL down = LTFeedPullDirection(delta.x, delta.y, ended, tracked);
    if (changed && down != tracked)
        objc_setAssociatedObject(pan, &trackedKey, down ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return down;
}

static BOOL confirmFeed(UIViewController *owner, dispatch_block_t perform) {
    if (!NSThread.isMainThread || !owner || owner != pullingFeed) return NO;
    NSString *page = [feedPage(owner) copy];
    if (!page) return NO;
    id container = LTObject(owner, @"contentViewController");
    id current = LTObject(container, @"currentFeedVC");
    confirm(owner.viewIfLoaded, @"confirm.refreshFeed", LTTitle(@"Обновить ленту?", @"Refresh the feed?"), ^{
        if (container == LTObject(owner, @"contentViewController") &&
            current == LTObject(container, @"currentFeedVC") && [page isEqualToString:feedPage(owner)]) perform();
        else callIfPresent(owner, @"cancelRefreshing");
    }, ^{ callIfPresent(owner, @"cancelRefreshing"); });
    return YES;
}

static void installFeedPull(void) {
    Class cls = NSClassFromString(@"AWEFeedRootViewController");
    NSString *key = @"confirm.refreshFeed";
    SEL pan = NSSelectorFromString(@"handlePanGesture:");
    SEL refresh = NSSelectorFromString(@"refreshWithType:completion:");
    Method gesture = LTMethod(cls, pan, "v24@0:8@16");
    Method method = LTMethod(cls, refresh, "v32@0:8q16@?24");
    Class animation = NSClassFromString(@"AWEFeedRefreshAnimation_UILoading");
    SEL drag = NSSelectorFromString(@"dragToEndWithProgress:refreshBlock:");
    Method finish = LTMethod(animation, drag, "v32@0:8d16@?24");
    NSArray *entryPoints = @[@"refreshWithCompletion:", @"refreshAndClearWithCompletion:"];
    BOOL supported = method || finish;
    for (NSString *name in entryPoints) {
        if (LTMethod(cls, NSSelectorFromString(name), "B24@0:8@?16")) supported = YES;
    }
    BOOL available = gesture && supported && LTMethod(cls, NSSelectorFromString(@"cancelRefreshing"), "v16@0:8");
    LTRecord(key, available ? 0 : -1);
    if (!available) return;
    void (*handle)(id, SEL, id) = (void *)method_getImplementation(gesture);
    class_replaceMethod(cls, pan, imp_implementationWithBlock(^(UIViewController *owner, UIPanGestureRecognizer *sender) {
        if (!NSThread.isMainThread || ![sender isKindOfClass:UIPanGestureRecognizer.class] ||
            !downward(sender) || !LTEnabled(key)) {
            handle(owner, pan, sender);
            return;
        }
        // Only refreshes requested inside this pan callback are user pulls.
        UIViewController *prior = pullingFeed;
        pullingFeed = owner;
        @try { handle(owner, pan, sender); }
        @finally { pullingFeed = LTObject(owner, @"refreshAnimation") ? owner : prior; }
    }), method_getTypeEncoding(gesture));
    // 48.3.0 hands the actual refresh to a block which later calls the
    // container's animatedRefreshWithType:completion: outside the pan scope.
    if (finish) {
        void (*endDrag)(id, SEL, double, dispatch_block_t) = (void *)method_getImplementation(finish);
        class_replaceMethod(animation, drag, imp_implementationWithBlock(^(id indicator, double progress, dispatch_block_t block) {
            UIViewController *owner = NSThread.isMainThread ? pullingFeed : nil;
            BOOL confirmed = owner && block && LTObject(owner, @"refreshAnimation") == indicator && confirmFeed(owner, ^{
                if (LTObject(owner, @"refreshAnimation") == indicator) endDrag(indicator, drag, progress, block);
                else callIfPresent(owner, @"cancelRefreshing");
            });
            if (owner) pullingFeed = nil;
            if (confirmed) return;
            endDrag(indicator, drag, progress, block);
        }), method_getTypeEncoding(finish));
    }
    // Gate the outer request before TikTok schedules asynchronous work. During
    // replay the pan has returned, so nested refresh calls pass through.
    for (NSString *name in entryPoints) {
        SEL entry = NSSelectorFromString(name);
        Method request = LTMethod(cls, entry, "B24@0:8@?16");
        if (!request) continue;
        BOOL (*invoke)(id, SEL, id) = (void *)method_getImplementation(request);
        class_replaceMethod(cls, entry, imp_implementationWithBlock(^BOOL(UIViewController *owner, id completion) {
            if (confirmFeed(owner, ^{ invoke(owner, entry, completion); })) return YES;
            return invoke(owner, entry, completion);
        }), method_getTypeEncoding(request));
    }
    if (!method) return;
    void (*original)(id, SEL, NSInteger, id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, refresh, imp_implementationWithBlock(^(UIViewController *owner, NSInteger type, id completion) {
        if (!confirmFeed(owner, ^{ original(owner, refresh, type, completion); }))
            original(owner, refresh, type, completion);
    }), method_getTypeEncoding(method));
}

static __weak UIView *pullingHeader;
static char draggedKey, requestKey;

static BOOL inboxHeader(UIView *header, UIScrollView *scroll) {
    if (![scroll isKindOfClass:UIScrollView.class] || !scroll.window) return NO;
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
    SEL offset = NSSelectorFromString(@"scrollViewContentOffsetDidChange:");
    Method change = LTMethod(cls, offset, "v24@0:8@16");
    SEL state = NSSelectorFromString(@"state");
    SEL reset = NSSelectorFromString(@"setState:");
    BOOL available = method && change && LTMethod(cls, state, "q16@0:8") &&
        LTMethod(cls, reset, "v24@0:8q16");
    LTRecord(key, available ? 0 : -1);
    if (!available) return;
    void (*observe)(id, SEL, id) = (void *)method_getImplementation(change);
    class_replaceMethod(cls, offset, imp_implementationWithBlock(^(UIView *header, id info) {
        if (!NSThread.isMainThread) {
            observe(header, offset, info);
            return;
        }
        UIView *prior = pullingHeader;
        pullingHeader = nil;
        UIScrollView *scroll = LTObject(header, @"scrollView");
        BOOL tracked = objc_getAssociatedObject(header, &draggedKey) != nil;
        BOOL keep = NO;
        if ([scroll isKindOfClass:UIScrollView.class] && (tracked || scroll.contentOffset.y < -scroll.adjustedContentInset.top) &&
            LTEnabled(key) && inboxHeader(header, scroll)) {
            UIPanGestureRecognizer *pan = scroll.panGestureRecognizer;
            BOOL down = downward(pan);
            BOOL released = pan.state == UIGestureRecognizerStatePossible || pan.state == UIGestureRecognizerStateEnded;
            BOOL cancelled = pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed;
            keep = down && pan.state == UIGestureRecognizerStateChanged && scroll.contentOffset.y < -scroll.adjustedContentInset.top;
            Method getter = LTMethod(object_getClass(header), state, "q16@0:8");
            BOOL armed = getter && ((NSInteger (*)(id, SEL))method_getImplementation(getter))(header, state) == 2;
            if (LTInboxPullRelease(armed, tracked, down, released, cancelled))
                pullingHeader = header;
        }
        if (tracked != keep) objc_setAssociatedObject(header, &draggedKey, keep ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { observe(header, offset, info); }
        @finally { pullingHeader = prior; }
    }), method_getTypeEncoding(change));
    void (*original)(id, SEL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIView *header) {
        Method setter = LTMethod(object_getClass(header), reset, "v24@0:8q16");
        if (!NSThread.isMainThread || header != pullingHeader || !setter) {
            // A programmatic refresh supersedes a pending pull, even if it
            // finishes before the user answers the alert.
            if (NSThread.isMainThread && objc_getAssociatedObject(header, &requestKey))
                objc_setAssociatedObject(header, &requestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            original(header, sel);
            return;
        }
        objc_setAssociatedObject(header, &draggedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // Disarm synchronously. An asynchronous endRefreshing leaves state 2
        // for the next bounce frame and would start a second request.
        ((void (*)(id, SEL, NSInteger))method_getImplementation(setter))(header, reset, 1);
        if (pendingSource == header && pending.presentingViewController) return;
        id token = [NSObject new];
        objc_setAssociatedObject(header, &requestKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIScrollView *scroll = LTObject(header, @"scrollView");
        confirm(header, key, LTTitle(@"Обновить сообщения?", @"Refresh messages?"), ^{
            if (objc_getAssociatedObject(header, &requestKey) != token) return;
            objc_setAssociatedObject(header, &requestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (scroll == LTObject(header, @"scrollView") && inboxHeader(header, scroll) && !LTFlag(header, @"isRefreshing"))
                original(header, sel);
        }, ^{
            if (objc_getAssociatedObject(header, &requestKey) == token)
                objc_setAssociatedObject(header, &requestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        });
    }), method_getTypeEncoding(method));
}

void LTInstallRefresh(void) {
    installHome();
    installFeedPull();
    installInboxPull();
}
