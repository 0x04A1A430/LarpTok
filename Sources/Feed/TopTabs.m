#import "../Runtime.h"
#import "TopTabs.h"

static LTTopTabs mask;
static NSHashTable<UIViewController *> *feeds;
static NSMapTable<UIView *, UIViewController *> *owners;
static char suppressed;

static void readTabs(void) {
    mask = (LTEnabled(@"hide.communityTab") ? LTTopCommunity : 0) |
           (LTEnabled(@"hide.followingTab") ? LTTopFollowing : 0) |
           (LTEnabled(@"hide.forYouTab") ? LTTopForYou : 0);
}

static void hidePart(UIView *view, BOOL hide) {
    if (![view isKindOfClass:UIView.class]) return;
    if (hide && !view.hidden) {
        objc_setAssociatedObject(view, &suppressed, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = YES;
    } else if (!hide && objc_getAssociatedObject(view, &suppressed)) {
        objc_setAssociatedObject(view, &suppressed, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = NO;
    }
}

static void refreshTabs(UIView *control, UIViewController *owner) {
    if (!owner || ![control isKindOfClass:UIView.class]) return;
    NSArray *items = LTObject(control, @"itemList");
    if (![items isKindOfClass:NSArray.class]) return;
    NSInteger selected = LTSelectedTopTab(control);
    id follow = LTObject(owner, @"followItemControl");
    BOOL hideIndicator = NO;
    NSInteger index = 0;
    for (UIView *item in items) {
        BOOL hide = mask && (LTTopTabRole(item, follow) & mask);
        hidePart(item, hide);
        if (index++ == selected) hideIndicator = hide;
    }
    hidePart(LTObject(control, @"indicatorView"), hideIndicator);
}

// Preserve the native list, index mapping and gesture routing. Give hidden
// tabs a minimal positive width so native scroll progress cannot divide by zero.
static void installTabSize(Class cls) {
    SEL sel = NSSelectorFromString(@"p_tabItemSizeWithTabItem:fontSize:contentEdgeInsets:widthPercent:");
    Method method = LTMethod(cls, sel, "{CGSize=dd}72@0:8@16Q24{UIEdgeInsets=dddd}32d64");
    if (!method) return;
    CGSize (*original)(id, SEL, id, NSUInteger, UIEdgeInsets, CGFloat) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^CGSize(UIView *control, id item, NSUInteger font,
                                                                     UIEdgeInsets insets, CGFloat percent) {
        CGSize size = original(control, sel, item, font, insets, percent);
        if (!mask || size.width <= 1 || !NSThread.isMainThread) return size;
        UIViewController *feed = [owners objectForKey:control];
        if (feed && (LTTopTabRole(item, LTObject(feed, @"followItemControl")) & mask)) size.width = 1;
        return size;
    }), method_getTypeEncoding(method));
}

static void installPagerPan(void) {
    SEL sel = @selector(gestureRecognizerShouldBegin:);
    // AWESlidingScrollView on older TikTok, AWEFeedSlidingScrollView on current.
    for (NSString *name in @[@"AWESlidingScrollView", @"AWEFeedSlidingScrollView"]) {
        Class cls = NSClassFromString(name);
        Method method = cls && [cls isSubclassOfClass:UIScrollView.class] ? class_getInstanceMethod(cls, sel) : NULL;
        if (!method) continue;
        LTRecord(@"display.lockFeedSwipe", 0);
        _Bool (*original)(id, SEL, id) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(UIScrollView *scroll, id gesture) {
            if (NSThread.isMainThread && gesture == scroll.panGestureRecognizer &&
                [gesture isKindOfClass:UIPanGestureRecognizer.class]) {
                for (UIViewController *owner in feeds) {
                    if (!LTIsFeedPagerPan(owner, scroll, gesture)) continue;
                    // Left (and unknown) horizontal slides stay locked; a right
                    // swipe is the profile gesture and must be allowed through.
                    UIPanGestureRecognizer *pan = gesture;
                    UIView *reference = pan.view.window ?: pan.view;
                    CGPoint motion = reference ? [pan translationInView:reference] : CGPointZero;
                    if (CGPointEqualToPoint(motion, CGPointZero) && reference) motion = [pan velocityInView:reference];
                    if (LTFeedHorizontalDirection(motion.x, motion.y) > 0) break;
                    LTRecord(@"display.lockFeedSwipe", 1);
                    return false;
                }
            }
            return original(scroll, sel, gesture);
        }), method_getTypeEncoding(method));
    }
}

void LTInstallTopTabs(void) {
    feeds = NSHashTable.weakObjectsHashTable;
    owners = NSMapTable.weakToWeakObjectsMapTable;
    readTabs();
    installPagerPan();
    NSString *controlName = @"TikTokFeedTabControl";
    Class cls = NSClassFromString(controlName);
    if (![cls isSubclassOfClass:UIView.class]) { LTRecord(@"feed.topTabs", -1); return; }
    installTabSize(cls);
    LTAfter(@"AWEFeedContainerViewController", @"viewDidLayoutSubviews", ^(UIViewController *owner) {
        if (![feeds containsObject:owner]) [feeds addObject:owner];
        if (!mask) return;
        UIView *control = LTObject(owner, @"tabControl");
        if (![control isKindOfClass:cls]) return;
        if ([owners objectForKey:control] != owner) {
            [owners setObject:owner forKey:control];
            [control invalidateIntrinsicContentSize];
            [control setNeedsLayout];
        }
        refreshTabs(control, owner);
    });
    for (NSString *event in @[@"layoutSubviews", @"didChangeTab", @"didChangeLanguage"]) {
        LTAfter(controlName, event, ^(UIView *control) {
            if (mask) refreshTabs(control, [owners objectForKey:control]);
        });
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            NSString *key = note.object;
            if (![key isEqual:@"hide.communityTab"] && ![key isEqual:@"hide.followingTab"] &&
                ![key isEqual:@"hide.forYouTab"]) return;
            LTTopTabs previous = mask;
            readTabs();
            if (mask == previous) return;
            for (UIViewController *owner in feeds.allObjects) {
                UIView *control = LTObject(owner, @"tabControl");
                if (![control isKindOfClass:cls]) continue;
                [owners setObject:owner forKey:control];
                refreshTabs(control, owner);
                [control invalidateIntrinsicContentSize];
                [control setNeedsLayout];
                [owner.viewIfLoaded setNeedsLayout];
            }
        }];
}
