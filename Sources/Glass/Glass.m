#import "../Runtime.h"
#import "ScrollGeometry.h"
#import "TabMotion.h"
#import <QuartzCore/QuartzCore.h>

extern UIViewController *LTActiveFeed(void);

static char glassKey, layoutKey;
static NSHashTable<UITabBar *> *bars;
static void layoutGlass(UITabBar *bar);

static BOOL needsFrame(UIView *view, CGRect target) {
    if (CGRectIsEmpty(target) || !isfinite(target.origin.x) || !isfinite(target.origin.y) ||
        !isfinite(target.size.width) || !isfinite(target.size.height)) return NO;
    CGRect current = view.frame;
    if (CGRectEqualToRect(current, target)) return NO;
    CGFloat scale = view.contentScaleFactor;
    return LTTabNeedsMove(current.origin.x, target.origin.x, scale) ||
           LTTabNeedsMove(current.origin.y, target.origin.y, scale) ||
           LTTabNeedsMove(current.size.width, target.size.width, scale) ||
           LTTabNeedsMove(current.size.height, target.size.height, scale);
}

static NSInteger tabType(UIButton *button) {
    SEL selector = NSSelectorFromString(@"type");
    Method m = LTMethod(button.class, selector, "q16@0:8");
    return m ? ((NSInteger(*)(id, SEL))method_getImplementation(m))(button, selector) : -1;
}

static id nativeSelection(UITabBar *bar) {
    id controller = LTObject(bar, @"layoutDelegate");
    if (![controller isKindOfClass:NSClassFromString(@"TTKTabBarController")] ||
        LTObject(controller, @"visualTabBar") != bar) return nil;
    SEL type = NSSelectorFromString(@"selectedButtonType"), button = NSSelectorFromString(@"buttonForType:");
    Method read = LTMethod(object_getClass(controller), type, "q16@0:8");
    Method lookup = LTMethod(object_getClass(controller), button, "@24@0:8q16");
    if (!read || !lookup) return nil;
    NSInteger selected = ((NSInteger (*)(id, SEL))method_getImplementation(read))(controller, type);
    return ((id (*)(id, SEL, NSInteger))method_getImplementation(lookup))(controller, button, selected);
}

// Main-thread snapshot. Layout and video sizing can run several times per frame.
static struct {
    BOOL enabled, labels, compact, border, light, scale, deferred, reordered;
    unsigned hidden;
    NSInteger rank[7];
    double width, height, lift, tint, highlight, fade;
    NSUInteger color;
} style;

static void readStyle(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    style.enabled = LTEnabled(@"glass.enabled");
    style.labels = LTEnabled(@"tabs.labels");
    style.compact = LTEnabled(@"glass.compact");
    style.border = LTEnabled(@"glass.border");
    style.light = LTEnabled(@"glass.light") || NSProcessInfo.processInfo.lowPowerModeEnabled ||
        NSProcessInfo.processInfo.thermalState >= NSProcessInfoThermalStateSerious;
    style.scale = !style.light && LTEnabled(@"tabs.scale");
    style.deferred = !style.light && LTEnabled(@"tabs.defer");
    style.width = [d doubleForKey:@"larptok.glass.width"];
    style.height = [d doubleForKey:@"larptok.glass.height"];
    style.lift = [d doubleForKey:@"larptok.glass.lift"];
    style.fade = fmin(1, fmax(0, [d doubleForKey:@"larptok.glass.fade"]));
    style.tint = fmin(0.75, fmax(0, [d doubleForKey:@"larptok.glass.tint"]));
    style.highlight = fmin(0.5, fmax(0, [d doubleForKey:@"larptok.glass.highlight"]));
    style.color = [d integerForKey:@"larptok.glass.color"];
    style.hidden = LTEnabled(@"tabs.home") | (LTEnabled(@"tabs.friends") << 6) |
        (LTEnabled(@"tabs.create") << 2) | (LTEnabled(@"tabs.inbox") << 3) | (LTEnabled(@"tabs.profile") << 4);
    NSString *order = [d stringForKey:@"larptok.glass.order"];
    NSArray *ids = [order componentsSeparatedByString:@","];
    style.reordered = ids.count == 5 && ![order isEqual:@"0,6,2,3,4"] &&
        [[NSSet setWithArray:ids] isEqualToSet:[NSSet setWithArray:@[@"0",@"6",@"2",@"3",@"4"]]];
    if (style.reordered) {
        for (NSInteger i = 0; i < 7; i++) style.rank[i] = 5;
        for (NSInteger i = 0; i < 5; i++) style.rank[[ids[i] integerValue]] = i;
    }
}

static NSInteger positionRank(UIButton *button) {
    NSInteger type = tabType(button);
    return type >= 0 && type <= 6 ? style.rank[type] : 5;
}

@interface LTBarFadeMask : UIView
@end
@implementation LTBarFadeMask
+ (Class)layerClass { return CAGradientLayer.class; }
@end

static UIColor *nativeGlassTint(void) {
    if (style.tint <= 0.001) return nil;
    // UIGlassEffect applies tint inside the material instead of a flat overlay.
    return [UIColor colorWithWhite:0 alpha:style.tint];
}

static UIVisualEffect *nativeGlass(void) {
    if (@available(iOS 26.0, *)) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
        UIGlassEffect *glass = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
        glass.interactive = NO;
        glass.tintColor = nativeGlassTint();
        return glass;
#else
        Class cls = NSClassFromString(@"UIGlassEffect");
        SEL factory = NSSelectorFromString(@"effectWithStyle:");
        Method create = LTMethod(object_getClass(cls), factory, "@24@0:8q16") ?:
                        LTMethod(object_getClass(cls), factory, "@24@0:8Q16");
        if (!create) return nil;
        id glass = ((id (*)(id, SEL, NSInteger))method_getImplementation(create))(cls, factory, 0);
        if (![glass isKindOfClass:UIVisualEffect.class]) return nil;
        UIColor *tint = nativeGlassTint();
        if (tint) {
            SEL setter = NSSelectorFromString(@"setTintColor:");
            Method set = LTMethod(object_getClass(glass), setter, "v24@0:8@16");
            if (set) ((void (*)(id, SEL, UIColor *))method_getImplementation(set))(glass, setter, tint);
        }
        return glass;
#endif
    }
    return nil;
}

static BOOL configureCapsuleCorners(UIVisualEffectView *view) {
    if (@available(iOS 26.0, *)) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
        if ([view respondsToSelector:@selector(setCornerConfiguration:)]) {
            view.cornerConfiguration = [UICornerConfiguration capsuleConfiguration];
            return YES;
        }
#else
        Class cls = NSClassFromString(@"UICornerConfiguration");
        SEL factory = NSSelectorFromString(@"capsuleConfiguration");
        Method create = cls ? LTMethod(object_getClass(cls), factory, "@16@0:8") : NULL;
        if (!create) return NO;
        id value = ((id (*)(id, SEL))method_getImplementation(create))(cls, factory);
        SEL setter = NSSelectorFromString(@"setCornerConfiguration:");
        Method set = LTMethod(object_getClass(view), setter, "v24@0:8@16");
        if (!value || !set) return NO;
        ((void (*)(id, SEL, id))method_getImplementation(set))(view, setter, value);
        return YES;
#endif
    }
    return NO;
}

@interface LTGlassState : NSObject
@property(nonatomic) BOOL native;
@property(nonatomic) BOOL capsuleCorners;
@property(nonatomic) CGFloat appliedTint;
@property(nonatomic, strong) UIVisualEffectView *fade;
@property(nonatomic) CGFloat fadeStrength;
@property(nonatomic, strong) UIVisualEffectView *surface;
@property(nonatomic, strong) UIView *highlight;
@property(nonatomic, strong) NSMapTable<UIView *, NSValue *> *frames;
@property(nonatomic, strong) NSMapTable<UIView *, NSValue *> *placed;
@property(nonatomic, strong) NSHashTable<UIView *> *hidden;
@property(nonatomic, strong) NSMapTable<UIView *, UIColor *> *backgrounds;
@property(nonatomic, strong) NSMapTable<UIView *, id> *layerColors;
@property(nonatomic) NSInteger selected;
@property(nonatomic) BOOL busy;
@property(nonatomic) BOOL floating;
@property(nonatomic, weak) UIWindow *layoutWindow;
@property(nonatomic) CGSize videoViewport;
@property(nonatomic) CGFloat reservedHeight;
@property(nonatomic) CGFloat safeBottom;
@property(nonatomic) NSUInteger transition;
@property(nonatomic, weak) UIButton *pending;
@property(nonatomic, weak) UIButton *active;
@property(nonatomic) BOOL scaling;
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
        if (!style.scale || UIAccessibilityIsReduceMotionEnabled() ||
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
        animations:^{
            self.scaling = YES;
            layoutGlass(bar);
            self.scaling = NO;
        } completion:nil];
}

- (instancetype)init {
    if ((self = [super init])) {
        _frames = [NSMapTable weakToStrongObjectsMapTable];
        _placed = [NSMapTable weakToStrongObjectsMapTable];
        _backgrounds = [NSMapTable weakToStrongObjectsMapTable];
        _layerColors = [NSMapTable weakToStrongObjectsMapTable];
        _hidden = [NSHashTable weakObjectsHashTable];
        _selected = -1;
        if (!style.enabled) return self;
        BOOL opaque = style.light || UIAccessibilityIsReduceTransparencyEnabled();
        UIVisualEffect *effect = opaque ? nil : nativeGlass();
        _native = effect != nil;
        LTRecord(opaque ? @"glass.reduced" : (_native ? @"glass.native" : @"glass.fallback"), 1);
        if (!effect && !opaque) effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
        _surface = [[UIVisualEffectView alloc] initWithEffect:effect];
        _surface.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        _surface.userInteractionEnabled = NO;
        _capsuleCorners = _native && configureCapsuleCorners(_surface);
        _surface.clipsToBounds = !_capsuleCorners;
        _highlight = [UIView new];
        _highlight.accessibilityIdentifier = @"LarpTok.GlassHighlight";
        _appliedTint = style.tint;
        [self updateColors];
        [_surface.contentView addSubview:_highlight];
    }
    return self;
}

- (void)updateColors {
    BOOL contrast = UIAccessibilityDarkerSystemColorsEnabled();
    BOOL opaque = style.light || UIAccessibilityIsReduceTransparencyEnabled();
    // Reassigning UIVisualEffect after installation can destabilize UIKit's
    // glass render view. Style changes restore and recreate the state instead.
    _appliedTint = style.tint;
    _surface.layer.borderWidth = contrast ? 1 : ((!_native && style.border) ? 0.8 : 0);
    _surface.layer.borderColor = [UIColor colorWithWhite:1 alpha:contrast ? 0.55 : (_native ? 0.08 : 0.23)].CGColor;
    _surface.contentView.backgroundColor = _native ? UIColor.clearColor :
        [UIColor colorWithWhite:0.08 alpha:opaque ? 1 : (contrast ? MAX(0.58, style.tint) : style.tint)];
    NSUInteger rgb = style.color;
    _highlight.backgroundColor = [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0
        green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0
        alpha:contrast ? MAX(0.3, style.highlight) : style.highlight];
}

- (void)layoutFade:(UITabBar *)bar {
    if (self.native || style.light || style.fade <= 0 || UIAccessibilityIsReduceTransparencyEnabled()) {
        [_fade removeFromSuperview];
        _fade = nil;
        return;
    }
    if (!_fade) {
        _fade = [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
        _fade.userInteractionEnabled = NO;
        _fade.accessibilityElementsHidden = YES;
    }
    if (!_fade.superview) [bar insertSubview:_fade belowSubview:_surface];
    // UIKit copies the mask into its internal backdrop. Reassign only after a resize or edit.
    if (_fade.maskView && _fadeStrength == style.fade && !needsFrame(_fade, bar.bounds)) return;
    _fade.frame = bar.bounds;
    _fadeStrength = style.fade;
    LTBarFadeMask *mask = [[LTBarFadeMask alloc] initWithFrame:_fade.bounds];
    mask.opaque = NO;
    CAGradientLayer *gradient = (CAGradientLayer *)mask.layer;
    gradient.colors = @[(id)UIColor.clearColor.CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:style.fade * 0.34].CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:style.fade].CGColor];
    gradient.locations = @[@0, @0.48, @1];
    _fade.maskView = mask;
}

- (void)conceal:(UIView *)view {
    if (![view isKindOfClass:UIView.class] || view.hidden) return;
    [self.hidden addObject:view];
    view.hidden = YES;
}

- (void)reveal:(UIView *)view {
    if (![self.hidden containsObject:view]) return;
    [self.hidden removeObject:view];
    if (view.hidden) view.hidden = NO;
}

- (void)place:(UIView *)view frame:(CGRect)frame {
    if (!needsFrame(view, frame)) return;
    NSValue *last = [self.placed objectForKey:view];
    if (!last || !CGRectEqualToRect(view.frame, last.CGRectValue)) {
        [self.frames setObject:[NSValue valueWithCGRect:view.frame] forKey:view];
    }
    if (self.floating && !self.scaling && [UIView inheritedAnimationDuration] > 0) {
        [UIView performWithoutAnimation:^{ view.frame = frame; }];
    } else {
        view.frame = frame;
    }
    [self.placed setObject:[NSValue valueWithCGRect:view.frame] forKey:view];
}

- (void)clearBackdrop:(UIView *)view {
    UIColor *color = view.backgroundColor;
    if (color && ![color isEqual:UIColor.clearColor] && CGColorGetAlpha(color.CGColor) > 0.001) {
        if (![self.backgrounds objectForKey:view]) {
            // Do not resurrect a colour the app originally had when we can keep the
            // opaque chrome invisible across repeated layout passes.
            [self.backgrounds setObject:color forKey:view];
        }
        view.backgroundColor = UIColor.clearColor;
    }
    CGColorRef layerColor = view.layer.backgroundColor;
    if (layerColor && CGColorGetAlpha(layerColor) > 0.001) {
        if (![self.layerColors objectForKey:view])
            [self.layerColors setObject:(__bridge id)layerColor forKey:view];
        view.layer.backgroundColor = UIColor.clearColor.CGColor;
    }
}

- (void)removeChrome:(UIView *)view buttons:(NSArray<UIButton *> *)buttons {
    if (![view isKindOfClass:UIView.class] || view == self.surface) return;
    for (UIButton *button in buttons) {
        if ([button isDescendantOfView:view]) {
            [self reveal:view];
            [self clearBackdrop:view];
            return;
        }
    }
    [self conceal:view];
}

- (BOOL)holdsVisibleButton:(UIView *)view {
    for (UIButton *button in self.visible) {
        if (button == view || [button isDescendantOfView:view]) return YES;
    }
    return NO;
}

- (void)stripBackdropTree:(UIView *)view {
    for (UIView *child in view.subviews.copy) {
        if (child == self.surface || child == self.fade || child == self.highlight) continue;
        if ([child isKindOfClass:UIControl.class] || [child isKindOfClass:UILabel.class] ||
            [child isKindOfClass:UIImageView.class]) continue;
        if ([self holdsVisibleButton:child]) {
            [self clearBackdrop:child];
            [self stripBackdropTree:child];
        } else {
            [self conceal:child];
        }
    }
}

- (void)clearChrome:(UITabBar *)bar {
    [self clearBackdrop:bar];
    for (NSString *key in @[@"backgroundView", @"bgView", @"separatorLine", @"liquidGlassSnapshotHostView"]) {
        UIView *back = LTObject(bar, key);
        if (![back isKindOfClass:UIView.class] || back == bar || ![back isDescendantOfView:bar]) continue;
        [self removeChrome:back buttons:self.visible];
        if ([back isKindOfClass:UIView.class] && back.superview == bar) [self stripBackdropTree:back];
    }
    // iOS 26 and TikTok's profile/inbox bars can wrap the floating capsule in
    // extra platter/background containers that are not one of the old keys.
    // Strip every non-button backdrop, not only a short list of class names.
    [self stripBackdropTree:bar];
    NSString *parentName = NSStringFromClass(bar.superview.class) ?: @"";
    if (bar.superview && [parentName containsString:@"TabBar"] &&
        ![bar.superview isKindOfClass:UIWindow.class]) [self clearBackdrop:bar.superview];
}

- (void)cancelPending {
    self.transition++;
    self.pending = nil;
    [self.highlight.layer removeAllAnimations];
}

- (void)restore:(UITabBar *)bar {
    self.busy = YES;
    [self cancelPending];
    [self.fade removeFromSuperview];
    [self.surface removeFromSuperview];
    for (UIView *view in self.hidden) if (view.hidden) view.hidden = NO;
    for (UIView *view in self.frames) {
        if (CGRectEqualToRect(view.frame, [self.placed objectForKey:view].CGRectValue))
            view.frame = [self.frames objectForKey:view].CGRectValue;
    }
    for (UIView *view in self.backgrounds) {
        if ([view.backgroundColor isEqual:UIColor.clearColor]) view.backgroundColor = [self.backgrounds objectForKey:view];
    }
    for (UIView *view in self.layerColors) {
        if (!view.layer.backgroundColor || CGColorGetAlpha(view.layer.backgroundColor) < 0.001)
            view.layer.backgroundColor = (__bridge CGColorRef)[self.layerColors objectForKey:view];
    }
    objc_setAssociatedObject(bar, &glassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

static void alignTabIcons(LTGlassState *state, UIButton *button, UIView *content);

static BOOL docked(UITabBar *bar) {
    UIWindow *window = bar.window;
    if (!window.isKeyWindow || bar.hidden || bar.alpha <= 0.01 ||
        bar.traitCollection.userInterfaceIdiom != UIUserInterfaceIdiomPhone) return NO;
    CGRect frame = [bar convertRect:bar.bounds toView:window];
    CGRect bounds = window.bounds;
    return LTBarDocked(CGRectGetMinX(frame) - CGRectGetMinX(bounds), CGRectGetMaxY(frame) - CGRectGetMinY(bounds),
                       frame.size.width, frame.size.height, bounds.size.width, bounds.size.height);
}

static void refreshViewport(UITabBar *bar, LTGlassState *state) {
    if (!state.floating) return;
    UIWindow *window = bar.window;
    CGSize viewport = docked(bar) ? window.bounds.size : CGSizeZero;
    CGFloat height = bar.bounds.size.height, safe = window.safeAreaInsets.bottom;
    if (state.layoutWindow == window && CGSizeEqualToSize(state.videoViewport, viewport) &&
        state.reservedHeight == height && state.safeBottom == safe) return;
    state.layoutWindow = window;
    state.videoViewport = viewport;
    state.reservedHeight = height;
    state.safeBottom = safe;
    UIView *video = LTActiveFeed().viewIfLoaded;
    if (window && video.window == window) [video setNeedsLayout];
}

static void layoutGlass(UITabBar *bar) {
    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
    if (state.busy || !bar.window) return;
    [bars addObject:bar];
    BOOL floating = style.enabled;
    if (state && state.floating != floating) {
        [state restore:bar];
        state = nil;
    }
    if (!floating && !style.hidden && !style.labels && !style.reordered) {
        [state restore:bar];
        return;
    }
    NSArray *allButtons = LTObject(bar, @"buttons");
    CGFloat width = CGRectGetWidth(bar.bounds), height = CGRectGetHeight(bar.bounds);
    if (!isfinite(width) || !isfinite(height) || width < 300 || height < 44 ||
        ![allButtons isKindOfClass:NSArray.class]) {
        [state restore:bar];
        return;
    }
    NSMutableArray *buttons = [NSMutableArray array], *excluded = [NSMutableArray array];
    NSMutableArray *restored = nil;
    for (UIButton *button in allButtons) {
        if (![button isKindOfClass:UIButton.class] || ![button isDescendantOfView:bar]) {
            [state restore:bar];
            return;
        }
        NSInteger type = style.hidden ? tabType(button) : -1;
        LTTabAction action = LTTabVisibility(style.hidden, type, button.hidden, [state.hidden containsObject:button]);
        if (action == LTTabSkip) continue;
        if (action == LTTabRestore) {
            if (!restored) restored = [NSMutableArray array];
            [restored addObject:button];
        }
        [(action == LTTabHide ? excluded : buttons) addObject:button];
    }
    if ((!buttons.count && !excluded.count) || buttons.count > 6 ||
        (!floating && !excluded.count && !style.labels && !style.reordered)) {
        [state restore:bar];
        return;
    }
    if (!state) {
        LTRecord(@"glass.attached", 1);
        LTRecord([NSString stringWithFormat:@"glass.buttons.%lu", (unsigned long)buttons.count], 1);
        state = [LTGlassState new];
        state.floating = floating;
        objc_setAssociatedObject(bar, &glassKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state.busy = YES;
    refreshViewport(bar, state);
    for (UIButton *button in restored) [state reveal:button];
    for (UIButton *button in excluded) [state conceal:button];
    if (!buttons.count) {
        if (state.pending) [state cancelPending];
        state.active = nil;
        state.visible = @[];
        state.selected = -1;
        [state.fade removeFromSuperview];
        [state.surface removeFromSuperview];
        if (floating) [state clearChrome:bar];
        state.busy = NO;
        return;
    }
    NSArray *nativeButtons = buttons;
    if (style.reordered && buttons.count > 1) {
        nativeButtons = buttons.copy;
        [buttons sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(UIButton *a, UIButton *b) {
            NSInteger left = positionRank(a), right = positionRank(b);
            return left < right ? NSOrderedAscending : (left > right ? NSOrderedDescending : NSOrderedSame);
        }];
    }
    if (!floating) {
        CGFloat slot = width / buttons.count;
        for (NSUInteger i = 0; i < buttons.count; i++) {
            UIButton *button = buttons[i];
            if (excluded.count || style.reordered) {
                CGRect rect = [button.superview convertRect:button.frame toView:bar];
                rect.origin.x = slot * LTBarPosition((int)i, (int)buttons.count,
                    bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft);
                rect.size.width = slot;
                [state place:button frame:[bar convertRect:rect toView:button.superview]];
            }
            if (style.labels) [state conceal:LTObject(LTObject(button, @"contentView"), @"textLabel")];
        }
        state.busy = NO;
        return;
    }
    if (![state.visible isEqualToArray:buttons]) state.visible = buttons;
    LTBarLayout g = LTBarStyledGeometry(width, height, bar.window.safeAreaInsets.bottom, (int)buttons.count,
        style.width, style.height, style.lift, style.compact);
    if (state.scrollPan && state.scrollPan.view.window == bar.window && bar.window) {
        g = LTScrollingBar(g, (int)buttons.count);
    }
    [state clearChrome:bar];
    if (!state.surface.superview) [bar insertSubview:state.surface atIndex:0];
    [state layoutFade:bar];
    CGRect capsule = CGRectMake(g.left, g.top, g.width, g.height);
    if (needsFrame(state.surface, capsule)) state.surface.frame = capsule;
    if (state.capsuleCorners) {
        if (state.surface.layer.cornerRadius != 0) state.surface.layer.cornerRadius = 0;
    } else if (state.surface.layer.cornerRadius != g.height / 2) {
        state.surface.layer.cornerRadius = g.height / 2;
    }
    BOOL rtl = bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    NSInteger selected = -1;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        UIButton *button = buttons[i];
        NSInteger position = LTBarPosition((int)i, (int)buttons.count, rtl);
        CGFloat x = g.left + LTBarSlotCenter(g, (int)position) - g.slot / 2;
        CGRect rect = [bar convertRect:CGRectMake(x, g.top, g.slot, g.height) toView:button.superview];
        [state place:button frame:rect];
        if (button.selected) selected = position;
        UIView *content = LTObject(button, @"contentView");
        if ([content isKindOfClass:UIView.class]) {
            alignTabIcons(state, button, content);
        }
    }
    // Custom TikTok buttons do not always mirror UITabBar.selectedItem.
    // Resolve the actual button first, never its position in a filtered list.
    id current = selected < 0 ? nativeSelection(bar) : nil;
    if (current) {
        NSUInteger index = [buttons indexOfObjectIdenticalTo:current];
        if (index < buttons.count) selected = LTBarPosition((int)index, (int)buttons.count, rtl);
    } else if (selected < 0 && bar.selectedItem && (bar.items.count == allButtons.count || bar.items.count == buttons.count)) {
        NSUInteger index = [bar.items indexOfObjectIdenticalTo:bar.selectedItem];
        if (bar.items.count == allButtons.count && index < allButtons.count)
            index = [buttons indexOfObjectIdenticalTo:allButtons[index]];
        else if (index < nativeButtons.count)
            index = [buttons indexOfObjectIdenticalTo:nativeButtons[index]];
        if (index < buttons.count) selected = LTBarPosition((int)index, (int)buttons.count, rtl);
    }
    NSInteger active = selected;
    UIButton *activeButton = active < 0 ? nil : buttons[LTBarPosition((int)active, (int)buttons.count, rtl)];
    if (state.pending) {
        NSUInteger pending = [buttons indexOfObjectIdenticalTo:state.pending];
        // Navigation by swipe or deep link supersedes an unfinished tap.
        if (pending >= buttons.count || !activeButton || activeButton != state.active) [state cancelPending];
        else selected = LTBarPosition((int)pending, (int)buttons.count, rtl);
    }
    state.active = activeButton;
    if (state.highlight.hidden != (selected < 0)) state.highlight.hidden = selected < 0;
    if (selected >= 0) {
        CGFloat highlightWidth = MIN(g.slot, 60);
        CGRect next = CGRectMake(LTBarHighlightLeft(g, (int)selected),
                                 g.inset, highlightWidth, g.height - 2*g.inset);
        if (state.highlight.layer.cornerRadius != next.size.height / 2)
            state.highlight.layer.cornerRadius = next.size.height / 2;
        BOOL move = needsFrame(state.highlight, next);
        if (move && !style.light && !state.pending && state.selected >= 0 && state.selected != selected && !UIAccessibilityIsReduceMotionEnabled()) {
            [UIView animateWithDuration:0.23 delay:0 options:UIViewAnimationOptionBeginFromCurrentState |
                UIViewAnimationOptionAllowUserInteraction animations:^{ state.highlight.frame = next; } completion:nil];
        } else if (move) {
            state.highlight.frame = next;
        }
    }
    BOOL switched = state.selected != active && state.scrollPan != nil;
    state.selected = active;
    state.busy = NO;
    if (switched) [state setScrollPan:nil forBar:bar];
}

static void pinGlyph(UIView *view) {
    if (!CGAffineTransformIsIdentity(view.transform)) view.transform = CGAffineTransformIdentity;
    // Keep badge, loading and cross-fade animations.
    for (NSString *key in view.layer.animationKeys) {
        CAAnimation *animation = [view.layer animationForKey:key];
        if (![animation isKindOfClass:CAPropertyAnimation.class]) continue;
        NSString *path = ((CAPropertyAnimation *)animation).keyPath;
        if ([path hasPrefix:@"transform"] || [path hasPrefix:@"position"] || [path hasPrefix:@"bounds"])
            [view.layer removeAnimationForKey:key];
    }
}

static void alignTabIcons(LTGlassState *state, UIButton *button, UIView *content) {
    if (style.labels) [state conceal:LTObject(content, @"textLabel")];
    if (!button || ![content isDescendantOfView:button] || CGRectIsEmpty(button.bounds)) return;
    NSInteger kind = state.floating ? tabType(button) : -1;
    if (LTNavigationTab(kind)) {
        pinGlyph(button);
        pinGlyph(content);
    }
    CGPoint mid = CGPointMake(CGRectGetMidX(button.bounds), CGRectGetMidY(button.bounds));
    CGPoint center = [button convertPoint:mid toView:content];
    if (!style.labels) {
        // Keep the native vertical space for the label in both selection states.
        UIView *normal = LTObject(content, @"imageView");
        if (!LTNavigationTab(kind) || ![normal isKindOfClass:UIView.class] ||
            normal.superview != content || CGRectIsEmpty(normal.bounds)) return;
        center.y = normal.center.y;
    }
    for (NSString *key in @[@"imageView", @"selectedImageView"]) {
        UIView *icon = LTObject(content, key);
        if (![icon isKindOfClass:UIView.class] || icon.superview != content || CGRectIsEmpty(icon.bounds)) continue;
        if (LTNavigationTab(kind)) pinGlyph(icon);
        else if (!CGAffineTransformIsIdentity(icon.transform)) continue;
        LTTabIcon box = LTTabIconBox(kind, center.x, center.y, icon.bounds.size.width, icon.bounds.size.height);
        CGRect frame = CGRectMake(box.x, box.y, box.width, box.height);
        if (!CGRectEqualToRect(icon.frame, frame)) {
            [UIView performWithoutAnimation:^{ [state place:icon frame:frame]; }];
        }
    }
}

static void centerIcons(UIView *content) {
    if (!style.labels && !style.enabled) return;
    UITabBar *bar = nil;
    UIButton *button = nil;
    for (UIView *v = content.superview; v; v = v.superview) {
        if (!button && [v isKindOfClass:UIButton.class]) button = (UIButton *)v;
        if ([v isKindOfClass:UITabBar.class]) { bar = (UITabBar *)v; break; }
    }
    LTGlassState *state = bar ? objc_getAssociatedObject(bar, &glassKey) : nil;
    if (!state || state.busy || objc_getAssociatedObject(bar, &layoutKey)) return;
    state.busy = YES;
    alignTabIcons(state, button, content);
    state.busy = NO;
}

static void stabilizeSelection(Class cls) {
    SEL sel = @selector(setSelected:);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    if (!method || ![cls isSubclassOfClass:UIButton.class]) return;
    void (*original)(UIButton *, SEL, BOOL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIButton *button, BOOL selected) {
        if (!style.enabled || button.selected == selected || !LTNavigationTab(tabType(button))) {
            original(button, sel, selected);
            return;
        }
        UIView *parent = button.superview;
        while (parent && ![parent isKindOfClass:UITabBar.class]) parent = parent.superview;
        LTGlassState *state = parent ? objc_getAssociatedObject(parent, &glassKey) : nil;
        if (!state.floating || state.busy || objc_getAssociatedObject(parent, &layoutKey) ||
            ![state.visible containsObject:button]) {
            original(button, sel, selected);
            return;
        }
        state.busy = YES;
        [UIView performWithoutAnimation:^{
            original(button, sel, selected);
            UIView *content = LTObject(button, @"contentView");
            if ([content isKindOfClass:UIView.class]) alignTabIcons(state, button, content);
        }];
        state.busy = NO;
        if (button.selected == selected && parent.window) [parent setNeedsLayout];
    }), method_getTypeEncoding(method));
}

static BOOL fixedTab(UIView *view) {
    if (!NSThread.isMainThread || !style.enabled) return NO;
    UIButton *button = nil;
    for (UIView *node = view; node; node = node.superview) {
        if (!button && [node isKindOfClass:UIButton.class]) button = (UIButton *)node;
        if ([node isKindOfClass:UITabBar.class]) {
            LTGlassState *state = objc_getAssociatedObject(node, &glassKey);
            return button && state.floating && LTNavigationTab(tabType(button)) && [state.visible containsObject:button];
        }
    }
    return NO;
}

static void staticStatus(Class cls, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "v28@0:8q16B24");
    if (!method || ![cls isSubclassOfClass:UIView.class]) return;
    void (*original)(UIView *, SEL, NSInteger, BOOL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIView *view, NSInteger status, BOOL animated) {
        if (!fixedTab(view)) { original(view, sel, status, animated); return; }
        [UIView performWithoutAnimation:^{
            original(view, sel, status, NO);
            UIView *content = [view isKindOfClass:UIButton.class] ? LTObject(view, @"contentView") : view;
            if ([content isKindOfClass:UIView.class]) centerIcons(content);
        }];
    }), method_getTypeEncoding(method));
}

static void suppressTabMotion(Class button) {
    Class content = NSClassFromString(@"TTKTabBarButtonDefaultContentView");
    staticStatus(button, @"updateWithStatus:animation:");
    staticStatus(content, @"tabbarStatusDidChanged:animated:");
    staticStatus(content, @"updateWithStatus:animation:");
    for (NSString *name in @[@"updateToNormalStatusWithAnimated:", @"updateToSelectedStatusWithAnimated:",
                             @"updateToRepeatSelectedStatusWithAnimated:"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = LTMethod(content, sel, "v20@0:8B16");
        if (!method) continue;
        void (*original)(UIView *, SEL, BOOL) = (void *)method_getImplementation(method);
        class_replaceMethod(content, sel, imp_implementationWithBlock(^(UIView *view, BOOL animated) {
            original(view, sel, animated && !fixedTab(view));
        }), method_getTypeEncoding(method));
    }
    SEL down = NSSelectorFromString(@"touchDownAction");
    Method touch = LTMethod(button, down, "v16@0:8");
    if (touch) {
        void (*press)(UIButton *, SEL) = (void *)method_getImplementation(touch);
        class_replaceMethod(button, down, imp_implementationWithBlock(^(UIButton *view) {
            if (!fixedTab(view)) { press(view, down); return; }
            [UIView performWithoutAnimation:^{
                press(view, down);
                UIView *glyphs = LTObject(view, @"contentView");
                if ([glyphs isKindOfClass:UIView.class]) centerIcons(glyphs);
            }];
        }), method_getTypeEncoding(touch));
    }
    SEL highlighted = @selector(setHighlighted:);
    Method method = LTMethod(button, highlighted, "v20@0:8B16");
    if (!method) return;
    void (*original)(UIButton *, SEL, BOOL) = (void *)method_getImplementation(method);
    class_replaceMethod(button, highlighted, imp_implementationWithBlock(^(UIButton *view, BOOL pressed) {
        if (!fixedTab(view)) { original(view, highlighted, pressed); return; }
        [UIView performWithoutAnimation:^{
            original(view, highlighted, pressed);
            UIView *contentView = LTObject(view, @"contentView");
            if ([contentView isKindOfClass:UIView.class]) centerIcons(contentView);
        }];
    }), method_getTypeEncoding(method));
}

static void installDeferredSwitch(void) {
    Class cls = NSClassFromString(@"TTKTabBarButton");
    stabilizeSelection(cls);
    suppressTabMotion(cls);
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
        if (!state.floating || !style.deferred) {
            original(button, event, sender);
            return;
        }
        NSUInteger index = [state.visible indexOfObjectIdenticalTo:button];
        NSUInteger count = state.visible.count;
        BOOL rtl = bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
        NSInteger next = index < count ? LTBarPosition((int)index, (int)count, rtl) : -1;
        BOOL interrupted = state.pending != nil;
        if (interrupted) {
            state.transition++;
            state.pending = nil;
            [bar setNeedsLayout];
        }
        NSInteger kind = tabType(button);
        if (!bar.window.isKeyWindow || state.highlight.hidden || !state.highlight.superview ||
            UIAccessibilityIsReduceMotionEnabled() || LTFlag(bar, @"isLiquidGlassTabBarChromeEnabled") ||
            !LTCanSlide((int)state.selected, (int)next, (int)count, (int)kind)) {
            if (interrupted) [state.highlight.layer removeAllAnimations];
            original(button, event, sender);
            return;
        }
        NSUInteger token = ++state.transition;
        state.pending = button;
        // Only slide the highlight. Relaying out the bar inside the animation
        // also interpolates TikTok's transient button frames and icon sizes.
        CGPoint target = [button convertPoint:CGPointMake(CGRectGetMidX(button.bounds), CGRectGetMidY(button.bounds))
                                       toView:state.highlight.superview];
        target.y = state.highlight.center.y;
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut |
            UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
            animations:^{ state.highlight.center = target; } completion:^(BOOL finished) {
                if (state.transition != token || state.pending != button) return;
                state.pending = nil;
                if (LTCompleteSlide(kind, tabType(button), finished) &&
                    bar.window.isKeyWindow && !bar.hidden && !button.hidden && button.enabled &&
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
    if (!NSThread.isMainThread || !style.enabled) return nil;
    for (UITabBar *bar in bars) {
        LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
        if (state.floating && docked(bar)) return bar;
    }
    return nil;
}

static void extendLegacyVideo(Class adaptor) {
    SEL extends = NSSelectorFromString(@"videoContainerExtendsUnderTabBar");
    Method flag = LTMethod(adaptor, extends, "B16@0:8");
    if (flag) {
        _Bool (*original)(id, SEL) = (void *)method_getImplementation(flag);
        class_replaceMethod(adaptor, extends, imp_implementationWithBlock(^_Bool(id owner) {
            return visibleBar() != nil || original(owner, extends);
        }), method_getTypeEncoding(flag));
    }

    // The non-dynamic strategy can reuse a frame computed before the tab
    // bar was attached. Correct only the selected video's exact reservation.
    SEL frame = NSSelectorFromString(@"getVideoContainerFrameNewStrategyWithModel:pageType:");
    Method sizing = LTMethod(adaptor, frame, "{CGRect={CGPoint=dd}{CGSize=dd}}32@0:8@16q24");
    if (sizing) {
        CGRect (*original)(id, SEL, id, NSInteger) = (void *)method_getImplementation(sizing);
        class_replaceMethod(adaptor, frame, imp_implementationWithBlock(^CGRect(id owner, id model, NSInteger page) {
            CGRect result = original(owner, frame, model, page);
            UITabBar *bar = visibleBar();
            if (!bar || !model) return result;
            UIViewController *feed = LTActiveFeed();
            if (feed.viewIfLoaded.window != bar.window || feed.presentedViewController ||
                LTObject(feed, @"currentAweme") != model || !LTFlag(feed, @"isCurrentFeedVCEqualsSelf")) return result;
            CGSize screen = bar.window.bounds.size;
            result.size.height += LTBarVideoExtension(result.origin.x, result.origin.y,
                result.size.width, result.size.height, screen.width, screen.height,
                bar.bounds.size.height, bar.window.safeAreaInsets.bottom);
            return result;
        }), method_getTypeEncoding(sizing));
    }

    Class container = NSClassFromString(@"TTKFeedInteractionPlayerContainerElement");
    SEL reserve = NSSelectorFromString(@"p_shouldReserveSmallDeviceBottomSpaceForViewportSize:");
    Method space = LTMethod(container, reserve, "B32@0:8{CGSize=dd}16");
    if (!space) return;
    _Bool (*original)(id, SEL, CGSize) = (void *)method_getImplementation(space);
    class_replaceMethod(container, reserve, imp_implementationWithBlock(^_Bool(id element, CGSize size) {
        if (!original(element, reserve, size)) return 0;
        UITabBar *bar = visibleBar();
        return !bar || !LTBarFullViewport(size.width, size.height, bar.bounds.size.width, bar.window.bounds.size.height);
    }), method_getTypeEncoding(space));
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
    extendLegacyVideo(cls);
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

static void refreshChrome(UITabBar *bar) {
    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
    if (!NSThread.isMainThread || !state.floating || state.busy || !state.visible ||
        objc_getAssociatedObject(bar, &layoutKey)) return;
    state.busy = YES;
    [state clearChrome:bar];
    state.busy = NO;
}

// A tab switch can restore the full-width background without a layout pass.
static void installChromeUpdates(Class cls) {
    SEL color = NSSelectorFromString(@"updateBackgroundColor:");
    Method paint = LTMethod(cls, color, "v24@0:8@16");
    if (paint) {
        void (*original)(id, SEL, id) = (void *)method_getImplementation(paint);
        class_replaceMethod(cls, color, imp_implementationWithBlock(^(UITabBar *bar, id value) {
            original(bar, color, value);
            refreshChrome(bar);
        }), method_getTypeEncoding(paint));
    }
    for (NSString *name in @[@"updateBackgroundAlpha:", @"updateCompactTabBarBackgroundAlpha:"]) {
        SEL alpha = NSSelectorFromString(name);
        Method m = LTMethod(cls, alpha, "v24@0:8d16");
        if (!m) continue;
        void (*original)(id, SEL, double) = (void *)method_getImplementation(m);
        class_replaceMethod(cls, alpha, imp_implementationWithBlock(^(UITabBar *bar, double value) {
            original(bar, alpha, value);
            refreshChrome(bar);
        }), method_getTypeEncoding(m));
    }
}

// These overloads forward to one another. Keep the outer request so changing
// the preference can restore a pending dot without modifying unread state.
static __weak UIButton *pendingDot;
static BOOL applyingDot;

static void presentUnread(UIButton *button, BOOL show, id count, void (^apply)(BOOL)) {
    if (!NSThread.isMainThread || applyingDot || tabType(button) != 3) {
        apply(show);
        return;
    }
    BOOL numbered = [count respondsToSelector:@selector(integerValue)] && [count integerValue] > 0;
    pendingDot = show && !numbered ? button : nil;
    BOOL visible = LTDisplayUnread(show, 3, numbered, LTEnabled(@"tabs.inboxDot"));
    applyingDot = YES;
    @try {
        apply(visible);
    } @finally {
        applyingDot = NO;
    }
}

void LTInstallInboxDot(void) {
    Class cls = NSClassFromString(@"TTKTabBarButton");
    NSArray *suffixes = @[@"", @"appearAnimationBlock:", @"maxShowCount:", @"maxShowCount:appearAnimationBlock:"];
    const char *types[] = {"v28@0:8B16@20", "v36@0:8B16@20@?28", "v36@0:8B16@20@28", "v44@0:8B16@20@28@?36"};
    BOOL installed = NO;
    for (NSUInteger i = 0; i < suffixes.count; ++i) {
        SEL sel = NSSelectorFromString([@"setShowsUnreadDot:withCount:" stringByAppendingString:suffixes[i]]);
        Method m = LTMethod(cls, sel, types[i]);
        if (!m) continue;
        IMP prior = method_getImplementation(m);
        IMP replacement;
        if (i == 0) {
            replacement = imp_implementationWithBlock(^(UIButton *b, BOOL show, id count) {
                presentUnread(b, show, count, ^(BOOL v) { ((void(*)(id,SEL,BOOL,id))prior)(b,sel,v,count); });
            });
        } else if (i == 3) {
            replacement = imp_implementationWithBlock(^(UIButton *b, BOOL show, id count, id max, id animation) {
                presentUnread(b, show, count, ^(BOOL v) {
                    ((void(*)(id,SEL,BOOL,id,id,id))prior)(b,sel,v,count,max,animation);
                });
            });
        } else {
            replacement = imp_implementationWithBlock(^(UIButton *b, BOOL show, id count, id extra) {
                presentUnread(b, show, count, ^(BOOL v) { ((void(*)(id,SEL,BOOL,id,id))prior)(b,sel,v,count,extra); });
            });
        }
        class_replaceMethod(cls, sel, replacement, method_getTypeEncoding(m));
        installed = YES;
    }
    LTRecord(@"tabs.inboxDot", installed ? 0 : -1);
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (![note.object isEqual:@"tabs.inboxDot"]) return;
            UIButton *button = pendingDot;
            SEL sel = NSSelectorFromString(@"setShowsUnreadDot:withCount:");
            Method m = LTMethod(button.class, sel, "v28@0:8B16@20");
            if (m && tabType(button) == 3)
                ((void(*)(id,SEL,BOOL,id))method_getImplementation(m))(button, sel, YES, nil);
        }];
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
        if (!style.enabled || !style.scale) return;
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
                (void)note;
                for (UITabBar *bar in bars.allObjects) {
                    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
                    if (state.pending) {
                        [state cancelPending];
                        [bar setNeedsLayout];
                    }
                    [state setScrollPan:nil forBar:bar];
                }
            }];
    }
}

static UITabBar *findBar(UIView *view, Class cls) {
    if ([view isKindOfClass:cls] && view.window) return (UITabBar *)view;
    for (UIView *child in view.subviews) {
        UITabBar *bar = findBar(child, cls);
        if (bar) return bar;
    }
    return nil;
}

// The glass chrome is installed after the native tab bar may have already done
// its first layout during launch. Relayout that existing bar once so it does
// not stay on the old appearance until the user switches tabs.
static void forceInitialLayout(Class cls) {
    void (^relayout)(void) = ^{
        id manager = LTObject(NSClassFromString(@"TTKTabBarManager"), @"sharedInstance");
        UITabBar *bar = LTObject(LTObject(manager, @"tabBarController"), @"visualTabBar");
        if (![bar isKindOfClass:cls] || !bar.window) bar = nil;
        if (!bar) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:UIWindowScene.class]) continue;
                for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                    bar = findBar(window, cls);
                    if (bar) break;
                }
                if (bar) break;
            }
        }
        if (bar.window) [bar setNeedsLayout];
    };
    relayout();
    dispatch_async(dispatch_get_main_queue(), relayout);
}

static void refreshBarTree(UIView *view, Class cls) {
    if ([view isKindOfClass:cls]) {
        [bars addObject:(UITabBar *)view];
        [view setNeedsLayout];
        [view layoutIfNeeded];
    }
    for (UIView *child in view.subviews) refreshBarTree(child, cls);
}

void LTInstallGlass(void) {
    Class cls = NSClassFromString(@"TTKTabBar");
    BOOL available = [cls isSubclassOfClass:UITabBar.class];
    LTRecord(@"glass.attached", available ? 0 : -1);
    if (!available) return;
    installBadges();
    installChromeUpdates(cls);
    bars = [NSHashTable weakObjectsHashTable];
    installScrollScale();
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        @"larptok.glass.enabled": @YES, @"larptok.tabs.labels": @YES, @"larptok.glass.compact": @YES,
        @"larptok.glass.width": @0.766, @"larptok.glass.height": @50, @"larptok.glass.border": @YES,
        @"larptok.glass.fade": @0.85, @"larptok.glass.tint": @0.18, @"larptok.glass.highlight": @0.24, @"larptok.glass.color": @0xffffff
    }];
    readStyle();
    extendVideo();
    installDeferredSwitch();
    Method layout = LTMethod(cls, @selector(layoutSubviews), "v16@0:8");
    if (layout) {
        void (*original)(UITabBar *, SEL) = (void *)method_getImplementation(layout);
        class_replaceMethod(cls, @selector(layoutSubviews), imp_implementationWithBlock(^(UITabBar *bar) {
            // TikTok can call setSelected: or updateBackgroundColor: during its
            // own layout, before we even have a glass state. The outer pass
            // handles the final selection, icons and chrome once.
            if (objc_getAssociatedObject(bar, &layoutKey)) return;
            objc_setAssociatedObject(bar, &layoutKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @try {
                if (style.enabled && [UIView inheritedAnimationDuration] > 0) {
                    [UIView performWithoutAnimation:^{ original(bar, @selector(layoutSubviews)); }];
                } else {
                    original(bar, @selector(layoutSubviews));
                }
                layoutGlass(bar);
            } @finally {
                objc_setAssociatedObject(bar, &layoutKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }), method_getTypeEncoding(layout));
    }
    [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeKeyNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (!style.enabled) return;
            for (UITabBar *bar in bars.allObjects) {
                if (bar.window != note.object) continue;
                LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
                // A video may have been sized while another window was key.
                state.layoutWindow = nil;
                refreshViewport(bar, state);
            }
        }];
    LTAfter(@"TTKTabBar", @"didMoveToWindow", ^(UITabBar *bar) {
        if (bar.window) [bar setNeedsLayout];
        else {
            LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
            [state restore:bar];
            [bars removeObject:bar];
        }
    });
    LTAfter(@"TTKTabBarButtonDefaultContentView", @"layoutSubviews", ^(id view) { centerIcons(view); });
    if (!layout) {
        LTAfter(@"TTKTabBarController", @"viewDidLayoutSubviews", ^(id controller) {
            UITabBar *bar = LTObject(controller, @"visualTabBar");
            if ([bar isKindOfClass:cls]) layoutGlass(bar);
        });
    }
    forceInitialLayout(cls);
    for (NSString *name in @[@"LarpTokGlassChanged", @"LarpTokGlassStyleChanged", @"LTOptionChanged",
                             NSProcessInfoThermalStateDidChangeNotification, NSProcessInfoPowerStateDidChangeNotification,
                             UIAccessibilityReduceTransparencyStatusDidChangeNotification,
                             UIAccessibilityDarkerSystemColorsStatusDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                if ([name isEqual:@"LTOptionChanged"] &&
                    !([note.object isKindOfClass:NSString.class] &&
                      ([note.object hasPrefix:@"glass."] || [note.object hasPrefix:@"tabs."]))) return;
                BOOL light = style.light;
                readStyle();
                if (light == style.light && ([name isEqual:NSProcessInfoThermalStateDidChangeNotification] ||
                    [name isEqual:NSProcessInfoPowerStateDidChangeNotification])) return;
                if ([name isEqual:@"LarpTokGlassChanged"] || ([note.object isEqual:@"tabs.scale"] && style.scale))
                    [LTActiveFeed().viewIfLoaded setNeedsLayout];
                for (UITabBar *bar in bars.allObjects) {
                    LTGlassState *state = objc_getAssociatedObject(bar, &glassKey);
                    if ([name isEqual:@"LarpTokGlassStyleChanged"] && light == style.light && style.enabled) {
                        [state updateColors];
                        [bar setNeedsLayout];
                        continue;
                    }
                    if ([note.object isEqual:@"tabs.scale"]) {
                        [state setScrollPan:nil forBar:bar];
                        continue;
                    }
                    [state restore:bar];
                    [bar setNeedsLayout];
                }
                for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                    if (![scene isKindOfClass:UIWindowScene.class]) continue;
                    for (UIWindow *window in ((UIWindowScene *)scene).windows)
                        refreshBarTree(window, cls);
                }
            }];
    }
}
