#import "../Runtime.h"
#import "ScrollGeometry.h"
#import "TabMotion.h"

extern UIViewController *LTActiveFeed(void);

static char glassKey;
static NSHashTable<UITabBar *> *bars;
static void layoutGlass(UITabBar *bar);

static NSInteger tabType(UIButton *button) {
    SEL selector = NSSelectorFromString(@"type");
    Method m = LTMethod(button.class, selector, "q16@0:8");
    return m ? ((NSInteger(*)(id, SEL))method_getImplementation(m))(button, selector) : -1;
}

static BOOL wantsHidden(NSInteger type) {
    switch (type) {
        case 0: return LTEnabled(@"tabs.home");
        case 6: return LTEnabled(@"tabs.friends");
        case 2: return LTEnabled(@"tabs.create");
        case 3: return LTEnabled(@"tabs.inbox");
        case 4: return LTEnabled(@"tabs.profile");
        default: return NO;
    }
}

@interface LTGlassState : NSObject
@property(nonatomic, strong) UIVisualEffectView *surface;
@property(nonatomic, strong) UIView *highlight;
@property(nonatomic, strong) NSMapTable<UIView *, NSValue *> *frames;
@property(nonatomic, strong) NSMapTable<UIView *, NSValue *> *placed;
@property(nonatomic, strong) NSHashTable<UIView *> *hidden;
@property(nonatomic, strong) NSMapTable<UIView *, UIColor *> *backgrounds;
@property(nonatomic) NSInteger selected;
@property(nonatomic) BOOL busy;
@property(nonatomic) BOOL floating;
@property(nonatomic) NSUInteger transition;
@property(nonatomic, weak) UIButton *pending;
@property(nonatomic, copy) NSArray<UIButton *> *visible;
@property(nonatomic, weak) UIPanGestureRecognizer *scrollPan;
- (void)setScrollPan:(UIPanGestureRecognizer *)pan forBar:(UITabBar *)bar;
@end

@implementation LTGlassState
+ (void)feedPan:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateChanged) return;
    BOOL begin = pan.state == UIGestureRecognizerStateBegan;
    if (begin) {
        CGPoint velocity = [pan velocityInView:pan.view];
        if (!LTEnabled(@"tabs.scale") || UIAccessibilityIsReduceMotionEnabled() ||
            fabs(velocity.y) <= fabs(velocity.x) || !pan.view.window) return;
    }
    for (UITabBar *bar in bars.allObjects) {
        LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
        if (!state.floating) continue;
        if (begin && bar.window == pan.view.window && !bar.hidden) {
            [state setScrollPan:pan forBar:bar];
            LTRecord(@"glass.scroll", 1);
        } else if (!begin && state.scrollPan == pan) {
            [state setScrollPan:nil forBar:bar];
        }
    }
}

- (void)setScrollPan:(UIPanGestureRecognizer *)pan forBar:(UITabBar *)bar {
    if (pan == self.scrollPan) return;
    self.scrollPan = pan;
    if (UIAccessibilityIsReduceMotionEnabled()) { layoutGlass(bar); return; }
    [UIView animateWithDuration:pan ? 0.15 : 0.22 delay:0
        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
        animations:^{ layoutGlass(bar); } completion:nil];
}

- (instancetype)init {
    if ((self = [super init])) {
        _frames = [NSMapTable weakToStrongObjectsMapTable];
        _placed = [NSMapTable weakToStrongObjectsMapTable];
        _backgrounds = [NSMapTable weakToStrongObjectsMapTable];
        _hidden = [NSHashTable weakObjectsHashTable];
        _selected = -1;
        UIVisualEffect *effect = nil;
        Class glass = NSClassFromString(@"UIGlassEffect");
        SEL factory = NSSelectorFromString(@"effectWithStyle:");
        Method create = LTMethod(object_getClass(glass), factory, "@24@0:8q16") ?:
                        LTMethod(object_getClass(glass), factory, "@24@0:8Q16");
        if (create && !UIAccessibilityIsReduceTransparencyEnabled()) {
            id candidate = ((id (*)(id, SEL, NSInteger))method_getImplementation(create))(glass, factory, 0);
            if ([candidate isKindOfClass:UIVisualEffect.class]) effect = candidate;
        }
        _surface = [[UIVisualEffectView alloc] initWithEffect:effect ?:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        _surface.userInteractionEnabled = NO;
        _surface.clipsToBounds = YES;
        _surface.layer.borderWidth = 0.8;
        _surface.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.23].CGColor;
        _surface.contentView.backgroundColor = [UIColor colorWithWhite:0.14 alpha:0.14];
        _highlight = [UIView new];
        _highlight.backgroundColor = [UIColor colorWithWhite:1 alpha:0.24];
        [_surface.contentView addSubview:_highlight];
    }
    return self;
}

- (void)conceal:(UIView *)view {
    if (![view isKindOfClass:UIView.class] || view.hidden) return;
    [self.hidden addObject:view];
    view.hidden = YES;
}

- (void)place:(UIView *)view frame:(CGRect)frame {
    if (CGRectEqualToRect(view.frame, frame)) return;
    NSValue *last = [self.placed objectForKey:view];
    if (!last || !CGRectEqualToRect(view.frame, last.CGRectValue)) {
        [self.frames setObject:[NSValue valueWithCGRect:view.frame] forKey:view];
    }
    view.frame = frame;
    [self.placed setObject:[NSValue valueWithCGRect:view.frame] forKey:view];
}

- (void)clearBackdrop:(UIView *)view {
    UIColor *color = view.backgroundColor;
    if (!color || [color isEqual:UIColor.clearColor]) return;
    [self.backgrounds setObject:color forKey:view];
    view.backgroundColor = UIColor.clearColor;
}

- (void)removeChrome:(UIView *)view buttons:(NSArray<UIButton *> *)buttons {
    if (![view isKindOfClass:UIView.class] || view == self.surface) return;
    for (UIButton *button in buttons) {
        if ([button isDescendantOfView:view]) {
            [self clearBackdrop:view];
            return;
        }
    }
    [self conceal:view];
}

- (void)restore:(UITabBar *)bar {
    self.busy = YES;
    self.transition++;
    self.pending = nil;
    [self.highlight.layer removeAllAnimations];
    [self.surface removeFromSuperview];
    for (UIView *view in self.hidden) view.hidden = NO;
    for (UIView *view in self.frames) {
        if (CGRectEqualToRect(view.frame, [self.placed objectForKey:view].CGRectValue))
            view.frame = [self.frames objectForKey:view].CGRectValue;
    }
    for (UIView *view in self.backgrounds) {
        if ([view.backgroundColor isEqual:UIColor.clearColor]) view.backgroundColor = [self.backgrounds objectForKey:view];
    }
    objc_setAssociatedObject(bar, &glassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

static void layoutGlass(UITabBar *bar) {
    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
    if (state.busy) return;
    [bars addObject:bar];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSArray *allButtons = LTObject(bar, @"buttons");
    CGFloat width = CGRectGetWidth(bar.bounds), height = CGRectGetHeight(bar.bounds);
    BOOL floating = [defaults boolForKey:@"larptok.glass.enabled"];
    if (state && state.floating != floating) {
        [state restore:bar];
        state = nil;
    }
    if (width < 300 || height < 44 ||
        ![allButtons isKindOfClass:NSArray.class]) {
        [state restore:bar];
        return;
    }
    NSMutableArray *buttons = [NSMutableArray array], *excluded = [NSMutableArray array];
    NSInteger destinations = 0;
    for (UIButton *button in allButtons) {
        if (![button isKindOfClass:UIButton.class] || ![button isDescendantOfView:bar]) {
            [state restore:bar];
            return;
        }
        if (button.hidden && ![state.hidden containsObject:button]) continue;
        NSInteger type = tabType(button);
        if (wantsHidden(type)) [excluded addObject:button];
        else {
            [buttons addObject:button];
            if (type != 2) destinations++;
        }
    }
    if (destinations < 2 || buttons.count > 6 ||
        (!floating && !excluded.count && !LTEnabled(@"tabs.labels"))) {
        [state restore:bar];
        return;
    }
    if (!state) {
        LTRecord(@"glass.attached", 1);
        LTRecord([NSString stringWithFormat:@"glass.buttons.%lu", (unsigned long)buttons.count], 1);
        state = [LTGlassState new];
        state.floating = floating;
        objc_setAssociatedObject(bar, &glassKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (floating) [LTActiveFeed().viewIfLoaded setNeedsLayout];
    }
    state.busy = YES;
    for (UIButton *button in excluded) [state conceal:button];
    if (!floating) {
        CGFloat slot = width / buttons.count;
        for (NSUInteger i = 0; i < buttons.count; i++) {
            UIButton *button = buttons[i];
            if (excluded.count) {
                CGRect rect = [button.superview convertRect:button.frame toView:bar];
                rect.origin.x = slot * (bar.effectiveUserInterfaceLayoutDirection ==
                    UIUserInterfaceLayoutDirectionRightToLeft ? buttons.count - 1 - i : i);
                rect.size.width = slot;
                [state place:button frame:[bar convertRect:rect toView:button.superview]];
            }
            if (LTEnabled(@"tabs.labels")) [state conceal:LTObject(LTObject(button, @"contentView"), @"textLabel")];
        }
        state.busy = NO;
        return;
    }
    state.visible = buttons;
    LTBarLayout g = LTBarGeometry(width, height, bar.window.safeAreaInsets.bottom, (int)buttons.count);
    if (state.scrollPan && state.scrollPan.view.window == bar.window && bar.window) {
        g = LTScrollingBar(g, (int)buttons.count);
    }
    [state clearBackdrop:bar];
    for (NSString *key in @[@"backgroundView", @"bgView", @"separatorLine", @"liquidGlassSnapshotHostView"]) {
        UIView *back = LTObject(bar, key);
        if (![back isKindOfClass:UIView.class] || back == bar || ![back isDescendantOfView:bar]) continue;
        [state removeChrome:back buttons:buttons];
    }
    for (UIView *view in bar.subviews) {
        if ([NSStringFromClass(view.class) isEqualToString:@"_UIBarBackground"] ||
            [view isKindOfClass:NSClassFromString(@"TTKTabBarBlurView")]) [state removeChrome:view buttons:buttons];
    }
    if (!state.surface.superview) [bar insertSubview:state.surface atIndex:0];
    state.surface.frame = CGRectMake(g.left, g.top, g.width, g.height);
    state.surface.layer.cornerRadius = g.height / 2;
    BOOL rtl = bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    NSInteger selected = -1;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        UIButton *button = buttons[i];
        NSInteger position = rtl ? buttons.count - 1 - i : i;
        CGFloat x = g.left + g.inset + position * g.slot;
        CGRect rect = [bar convertRect:CGRectMake(x, g.top, g.slot, g.height) toView:button.superview];
        [state place:button frame:rect];
        if (button.selected) selected = position;
        UIView *content = LTObject(button, @"contentView");
        if ([content isKindOfClass:UIView.class] && LTEnabled(@"tabs.labels")) {
            [state conceal:LTObject(content, @"textLabel")];
        }
    }
    if (selected < 0 && bar.selectedItem && (bar.items.count == allButtons.count || bar.items.count == buttons.count)) {
        NSUInteger index = [bar.items indexOfObjectIdenticalTo:bar.selectedItem];
        if (bar.items.count == allButtons.count && index < allButtons.count)
            index = [buttons indexOfObjectIdenticalTo:allButtons[index]];
        if (index < buttons.count) selected = rtl ? buttons.count - 1 - index : index;
    }
    if (state.pending) {
        NSUInteger pending = [buttons indexOfObjectIdenticalTo:state.pending];
        if (pending < buttons.count) selected = rtl ? buttons.count - 1 - pending : pending;
    }
    state.highlight.hidden = selected < 0;
    if (selected >= 0) {
        CGFloat highlightWidth = MIN(g.slot, 60);
        CGRect next = CGRectMake(g.inset + selected * g.slot + (g.slot - highlightWidth) / 2,
                                 g.inset, highlightWidth, g.height - 2*g.inset);
        state.highlight.layer.cornerRadius = next.size.height / 2;
        if (!state.pending && state.selected >= 0 && state.selected != selected && !UIAccessibilityIsReduceMotionEnabled()) {
            [UIView animateWithDuration:0.23 delay:0 options:UIViewAnimationOptionBeginFromCurrentState |
                UIViewAnimationOptionAllowUserInteraction animations:^{ state.highlight.frame = next; } completion:nil];
        } else {
            state.highlight.frame = next;
        }
    }
    BOOL switched = state.selected != selected && state.scrollPan != nil;
    state.selected = selected;
    state.busy = NO;
    if (switched) [state setScrollPan:nil forBar:bar];
}

static void centerIcons(UIView *content) {
    UITabBar *bar = nil;
    for (UIView *v = content.superview; v; v = v.superview) {
        if ([v isKindOfClass:UITabBar.class]) { bar = (UITabBar *)v; break; }
    }
    LTGlassState *state = bar ? objc_getAssociatedObject(bar, &glassKey) : nil;
    if (!state || state.busy || !LTEnabled(@"tabs.labels")) return;
    [state conceal:LTObject(content, @"textLabel")];
    for (NSString *key in @[@"imageView", @"selectedImageView"]) {
        UIView *icon = LTObject(content, key);
        if (icon.superview != content) continue;
        CGRect frame = icon.frame;
        frame.origin.y = CGRectGetMidY(content.bounds) - frame.size.height / 2;
        [state place:icon frame:frame];
    }
}

static void installDeferredSwitch(void) {
    Class cls = NSClassFromString(@"TTKTabBarButton");
    SEL event = NSSelectorFromString(@"onTouchUpInside:");
    Method m = LTMethod(cls, event, "v24@0:8@16");
    LTRecord(@"glass.deferred", m ? 0 : -1);
    if (!m || ![cls isSubclassOfClass:UIButton.class]) return;
    void (*original)(id, SEL, id) = (void *)method_getImplementation(m);
    class_replaceMethod(cls, event, imp_implementationWithBlock(^(UIButton *button, id sender) {
        UITabBar *bar = nil;
        for (UIView *v = button.superview; v; v = v.superview)
            if ([v isKindOfClass:UITabBar.class]) { bar = (UITabBar *)v; break; }
        LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
        NSUInteger index = [state.visible indexOfObjectIdenticalTo:button];
        NSUInteger count = state.visible.count;
        BOOL rtl = bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
        NSInteger next = index < count ? (NSInteger)(rtl ? count - 1 - index : index) : -1;
        if (state.pending) {
            state.transition++;
            state.pending = nil;
            layoutGlass(bar);
        }
        if (!state.floating || !bar.window.isKeyWindow || !LTEnabled(@"tabs.defer") ||
            UIAccessibilityIsReduceMotionEnabled() || LTFlag(bar, @"isLiquidGlassTabBarChromeEnabled") ||
            !LTCanSlide((int)state.selected, (int)next, (int)count, (int)tabType(button))) {
            original(button, event, sender);
            return;
        }
        NSUInteger token = ++state.transition;
        state.pending = button;
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut |
            UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
            animations:^{ layoutGlass(bar); } completion:^(BOOL finished) {
                if (state.transition != token || state.pending != button) return;
                state.pending = nil;
                if (bar.window.isKeyWindow && !bar.hidden && !button.hidden && button.enabled &&
                    [button isDescendantOfView:bar] && [state.visible containsObject:button] &&
                    bar.window.windowScene.activationState == UISceneActivationStateForegroundActive) {
                    LTRecord(@"glass.deferred", 1);
                    original(button, event, sender);
                }
                [bar setNeedsLayout];
            }];
    }), method_getTypeEncoding(m));
}

static UITabBar *visibleBar(void) {
    if (!NSThread.isMainThread || !LTEnabled(@"glass.enabled")) return nil;
    for (UITabBar *bar in bars.allObjects) {
        LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
        if (state.floating && bar.window.isKeyWindow && !bar.hidden && bar.alpha > 0.01 &&
            bar.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPhone) return bar;
    }
    return nil;
}

static void adjustOffset(NSString *getter) {
    Class service = NSClassFromString(@"AWEFeedModuleService");
    SEL sel = NSSelectorFromString(getter);
    Method m = LTMethod(service, sel, "d16@0:8");
    if (!m) return;
    double (*original)(id, SEL) = (void *)method_getImplementation(m);
    IMP replacement = imp_implementationWithBlock(^double(id object) {
        double value = original(object, sel);
        UITabBar *bar = visibleBar();
        if (bar && LTBarReservation(value, bar.bounds.size.height, bar.window.safeAreaInsets.bottom)) return 0;
        return value;
    });
    class_replaceMethod(service, sel, replacement, method_getTypeEncoding(m));
}

static void extendVideo(void) {
    adjustOffset(@"videoContentBottomOffset");
    adjustOffset(@"coverImageBottomOffset");
    Class cls = object_getClass(NSClassFromString(@"AWEFeedInteractionElementScreenAdaptor"));
    // The dynamic player also reserves a separate fixed blur strip below
    // the video. Only remove it when it matches the visible bar exactly.
    SEL blur = NSSelectorFromString(@"p_dynamicLayoutFixedBottomBlurHeightForViewportWidth:pageScene:isLandscape:ignoringLandscapePlaybackSession:");
    Method strip = LTMethod(cls, blur, "d40@0:8d16q24B32B36");
    if (strip) {
        double (*original)(id, SEL, double, NSInteger, _Bool, _Bool) = (void *)method_getImplementation(strip);
        IMP hook = imp_implementationWithBlock(^double(id owner, double width, NSInteger scene, _Bool landscape, _Bool ignore) {
            double height = original(owner, blur, width, scene, landscape, ignore);
            UITabBar *bar = visibleBar();
            if (!bar || landscape || !LTBarViewport(width, bar.bounds.size.width, bar.window.bounds.size.height))
                return height;
            return LTBarReservation(height, bar.bounds.size.height, bar.window.safeAreaInsets.bottom) ? 0 : height;
        });
        class_replaceMethod(cls, blur, hook, method_getTypeEncoding(strip));
    }
    SEL sel = NSSelectorFromString(@"p_dynamicLayoutContentExtendsToBottomForViewportWidth:");
    Method m = LTMethod(cls, sel, "B24@0:8d16");
    if (!m) return;
    IMP prior = method_getImplementation(m);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id owner, double width) {
        UITabBar *bar = visibleBar();
        if (bar && LTBarViewport(width, bar.bounds.size.width, bar.window.bounds.size.height)) return 1;
        return ((_Bool (*)(id, SEL, double))prior)(owner, sel, width);
    }), method_getTypeEncoding(m));
}

static void installBadges(void) {
    Class inbox = NSClassFromString(@"TTKTabBarInboxItem");
    SEL show = NSSelectorFromString(@"p_tryShowBadge:");
    Method m = LTMethod(inbox, show, "v24@0:8q16");
    LTRecord(@"tabs.inboxBadge", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        class_replaceMethod(inbox, show, imp_implementationWithBlock(^(id owner, NSInteger count) {
            ((void(*)(id,SEL,NSInteger))prior)(owner, show, LTEnabled(@"tabs.inboxBadge") ? 0 : count);
            LTRecord(@"tabs.inboxBadge", 1);
        }), method_getTypeEncoding(m));
    }
    Class friends = NSClassFromString(@"TTKTabBarFriendsItem");
    SEL showFriends = NSSelectorFromString(@"p_tryShowBadge:totalInfo:");
    m = LTMethod(friends, showFriends, "v32@0:8q16@24");
    LTRecord(@"tabs.friendsBadge", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        class_replaceMethod(friends, showFriends, imp_implementationWithBlock(^(id owner, NSInteger count, id info) {
            ((void(*)(id,SEL,NSInteger,id))prior)(owner, showFriends, LTEnabled(@"tabs.friendsBadge") ? 0 : count, info);
            LTRecord(@"tabs.friendsBadge", 1);
        }), method_getTypeEncoding(m));
    }
}

static void installScrollScale(void) {
    // Observe the feed's own recognizer without changing gesture arbitration.
    LTAfter(@"AWENewFeedTableViewController", @"viewDidLayoutSubviews", ^(id owner) {
        UIView *root = [(UIViewController *)owner viewIfLoaded];
        UIScrollView *feed = LTObject(owner, @"tableView");
        if (![feed isKindOfClass:UIScrollView.class]) {
            feed = [root isKindOfClass:UIScrollView.class] ? (UIScrollView *)root : nil;
            for (UIView *child in root.subviews) {
                if (feed) break;
                if ([child isKindOfClass:UITableView.class] || [child isKindOfClass:UICollectionView.class])
                    feed = (UIScrollView *)child;
            }
        }
        UIPanGestureRecognizer *pan = feed.panGestureRecognizer;
        static char observedKey;
        if (!pan || objc_getAssociatedObject(pan, &observedKey)) return;
        [pan addTarget:LTGlassState.class action:@selector(feedPan:)];
        objc_setAssociatedObject(pan, &observedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"glass.feedPan", 1);
    });
    for (NSString *name in @[UIAccessibilityReduceMotionStatusDidChangeNotification, UIApplicationWillResignActiveNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                for (UITabBar *bar in bars.allObjects) {
                    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
                    [state setScrollPan:nil forBar:bar];
                }
            }];
    }
}

void LTInstallGlass(void) {
    Class cls = NSClassFromString(@"TTKTabBar");
    BOOL available = [cls isSubclassOfClass:UITabBar.class];
    LTRecord(@"glass.attached", available ? 0 : -1);
    if (!available) return;
    installBadges();
    bars = [NSHashTable weakObjectsHashTable];
    installScrollScale();
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"larptok.glass.enabled": @YES, @"larptok.tabs.labels": @YES}];
    extendVideo();
    installDeferredSwitch();
    LTAfter(@"TTKTabBar", @"layoutSubviews", ^(id bar) { layoutGlass(bar); });
    LTAfter(@"TTKTabBarButtonDefaultContentView", @"layoutSubviews", ^(id view) { centerIcons(view); });
    LTAfter(@"TTKTabBarController", @"viewDidLayoutSubviews", ^(id controller) {
        UITabBar *bar = LTObject(controller, @"visualTabBar");
        if ([bar isKindOfClass:cls]) layoutGlass(bar);
    });
    for (NSString *name in @[@"LarpTokGlassChanged", @"LTOptionChanged", UIAccessibilityReduceTransparencyStatusDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                if ([name isEqual:@"LTOptionChanged"] && ![note.object hasPrefix:@"tabs."]) return;
                if ([name isEqual:@"LarpTokGlassChanged"]) [LTActiveFeed().viewIfLoaded setNeedsLayout];
                for (UITabBar *bar in bars.allObjects) {
                    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
                    if ([note.object isEqual:@"tabs.scale"]) {
                        [state setScrollPan:nil forBar:bar];
                        continue;
                    }
                    [state restore:bar];
                    [bar setNeedsLayout];
                }
            }];
    }
}
