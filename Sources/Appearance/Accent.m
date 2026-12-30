#import "../Runtime.h"
#import "Accent.h"

extern void LTRefreshHearts(UIColor *color);
extern void LTCaptureHeart(UIView *view);

static UIColor *accent, *foreground;
static NSHashTable *targets;
static char colorsKey, titleKey;
static BOOL updatingTitle, mappingColor;

static BOOL LTExcluded(id view) {
    if (![view isKindOfClass:UIView.class]) return NO;
    if ([[(UIView *)view accessibilityIdentifier] isEqual:@"LarpTok.GlassHighlight"]) return YES;
    for (UIResponder *node = view; node; node = node.nextResponder) {
        if ([node isKindOfClass:UIAlertController.class] ||
            [node isKindOfClass:UIColorPickerViewController.class]) return YES;
        if ([node isKindOfClass:UIViewController.class]) break;
    }
    return NO;
}

static void LTButtonContrast(UIButton *button, UIColor *fill) {
    UIColor *saved = objc_getAssociatedObject(button, &titleKey);
    UIColor *title = [button titleColorForState:UIControlStateNormal];
    BOOL adjust = fill && foreground && CGColorGetAlpha(fill.CGColor) >= .95;
    if (!saved && adjust) {
        CGFloat w, a;
        if (![title getWhite:&w alpha:&a] || w < .95 || a < .95) return;
        saved = title;
    }
    if (!saved) return;
    objc_setAssociatedObject(button, &titleKey, adjust ? saved : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    updatingTitle = YES;
    [button setTitleColor:adjust ? foreground : saved forState:UIControlStateNormal];
    updatingTitle = NO;
}

// Save only original brand assignments. Reuse with a different color drops the
// saved value, even if the new color happens to match the user's chosen accent.
static UIColor *LTMapColor(id view, id key, UIColor *color) {
    NSMutableDictionary *saved = objc_getAssociatedObject(view, &colorsKey);
    CGFloat r, g, b, a;
    BOOL brand = [color getRed:&r green:&g blue:&b alpha:&a] && a > 0 &&
                 LTBrandRGB(r, g, b) && !LTExcluded(view);
    if (!brand && !saved[key]) return color;
    if (brand) {
        if (!saved) {
            saved = [NSMutableDictionary dictionary];
            objc_setAssociatedObject(view, &colorsKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [targets addObject:view];
        }
        saved[key] = color;
    } else {
        [saved removeObjectForKey:key];
        if (!saved.count) {
            [targets removeObject:view];
            objc_setAssociatedObject(view, &colorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    UIColor *mapped = brand && accent ? (a == 1 ? accent : [accent colorWithAlphaComponent:a]) : nil;
    if ([key isEqual:@"setBackgroundColor:"] && [view isKindOfClass:UIButton.class])
        LTButtonContrast((UIButton *)view, mapped);
    return mapped ?: color;
}

static UIColor *LTMap(id view, id key, UIColor *color) {
    if (mappingColor || (!accent && !objc_getAssociatedObject(view, &colorsKey))) return color;
    mappingColor = YES;
    @try {
        return LTMapColor(view, key, color);
    } @finally {
        mappingColor = NO;
    }
}

static void LTColorSetter(Class cls, SEL sel) {
    Method method = LTMethod(cls, sel, "v24@0:8@16");
    if (!method) return;
    NSString *key = NSStringFromSelector(sel);
    void (*prior)(id, SEL, UIColor *) = (void *)method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id view, UIColor *color) {
        prior(view, sel, NSThread.isMainThread ? LTMap(view, key, color) : color);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
}

static void LTTitleSetter(void) {
    SEL sel = @selector(setTitleColor:forState:);
    Method method = LTMethod(UIButton.class, sel, "v32@0:8@16Q24");
    if (!method) return;
    void (*prior)(UIButton *, SEL, UIColor *, UIControlState) = (void *)method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(UIButton *button, UIColor *color, UIControlState state) {
        if (!NSThread.isMainThread || updatingTitle) {
            prior(button, sel, color, state);
            return;
        }
        if (!state) objc_setAssociatedObject(button, &titleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        prior(button, sel, LTMap(button, @(state), color), state);
        if (!state && accent) {
            NSDictionary *saved = objc_getAssociatedObject(button, &colorsKey);
            if (saved[@"setBackgroundColor:"]) LTButtonContrast(button, button.backgroundColor);
        }
    });
    class_replaceMethod(UIButton.class, sel, hook, method_getTypeEncoding(method));
}

static BOOL isBrand(UIColor *color) {
    CGFloat r, g, b, a;
    return [color getRed:&r green:&g blue:&b alpha:&a] && a > 0 && LTBrandRGB(r, g, b);
}

// Existing views received their colors before lazy installation. Visit the visible
// host once on enable. Future palette edits only replay tracked assignments.
static void captureVisible(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            UIView *root = window.rootViewController.viewIfLoaded;
            if (!root || window.windowLevel != UIWindowLevelNormal || window.hidden) continue;
            NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
            while (stack.count) {
                UIView *view = stack.lastObject;
                [stack removeLastObject];
                if (view.hidden || view.alpha <= 0.01 || LTExcluded(view)) continue;
                [stack addObjectsFromArray:view.subviews];
                LTCaptureHeart(view);
                if (isBrand(view.backgroundColor)) [view setBackgroundColor:view.backgroundColor];
                if (view.tintColor != view.superview.tintColor && isBrand(view.tintColor))
                    [view setTintColor:view.tintColor];
                if ([view isKindOfClass:UILabel.class]) {
                    UILabel *label = (UILabel *)view;
                    if (isBrand(label.textColor)) [label setTextColor:label.textColor];
                } else if ([view isKindOfClass:UISwitch.class]) {
                    UISwitch *toggle = (UISwitch *)view;
                    if (isBrand(toggle.onTintColor)) [toggle setOnTintColor:toggle.onTintColor];
                } else if ([view isKindOfClass:UIButton.class]) {
                    UIButton *button = (UIButton *)view;
                    UIColor *color = [button titleColorForState:UIControlStateNormal];
                    if (isBrand(color)) [button setTitleColor:color forState:UIControlStateNormal];
                }
            }
        }
    }
}

static void LTReloadAccent(void) {
    NSString *key = [NSUserDefaults.standardUserDefaults stringForKey:@"larptok.accent"];
    Class palette = NSClassFromString(@"LTMenuColors");
    unsigned rgb;
    if (LTAccentHex(key.UTF8String, &rgb)) {
        accent = [UIColor colorWithRed:(rgb >> 16) / 255.0 green:((rgb >> 8) & 255) / 255.0
                                 blue:(rgb & 255) / 255.0 alpha:1];
    } else {
        accent = key.length && ![key isEqual:@"default"] ? LTObject(palette, @"accent") : nil;
    }
    LTRefreshHearts(accent);
    foreground = accent ? LTObject(palette, @"accentForeground") : nil;
    for (id view in targets.allObjects) {
        NSDictionary *items = [objc_getAssociatedObject(view, &colorsKey) copy];
        for (id name in items) {
            if ([name isKindOfClass:NSString.class]) {
                SEL sel = NSSelectorFromString(name);
                void (*setter)(id, SEL, id) = (void *)[view methodForSelector:sel];
                setter(view, sel, items[name]);
            } else {
                [(UIButton *)view setTitleColor:items[name] forState:[name unsignedIntegerValue]];
            }
        }
    }
}

static void installColorSetters(void) {
    if (targets || !accent) return;
    targets = [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality];
    LTColorSetter(UIView.class, @selector(setBackgroundColor:));
    LTColorSetter(UIView.class, @selector(setTintColor:));
    LTColorSetter(UILabel.class, @selector(setTextColor:));
    LTColorSetter(UISwitch.class, @selector(setOnTintColor:));
    LTColorSetter(UISlider.class, @selector(setMinimumTrackTintColor:));
    LTColorSetter(UIProgressView.class, @selector(setProgressTintColor:));
    LTColorSetter(UIPageControl.class, @selector(setCurrentPageIndicatorTintColor:));
    LTColorSetter(UITabBarItem.class, @selector(setBadgeColor:));
    LTColorSetter(UISegmentedControl.class, @selector(setSelectedSegmentTintColor:));
    LTColorSetter(UISlider.class, @selector(setThumbTintColor:));
    LTColorSetter(UIActivityIndicatorView.class, @selector(setColor:));
    LTColorSetter(NSClassFromString(@"TUXAlertBadge"), NSSelectorFromString(@"setFillColor:"));
    LTColorSetter(NSClassFromString(@"AWEIMUnreadDotView"), NSSelectorFromString(@"setLayerFillColor:"));
    LTTitleSetter();
}

void LTInstallAccent(void) {
    LTReloadAccent();
    installColorSetters();
    if (accent) captureVisible();
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTAppAccentChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            static NSUInteger revision;
            NSUInteger ticket = ++revision;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                if (ticket != revision) return;
                BOOL enabling = accent == nil;
                LTReloadAccent();
                installColorSetters();
                if (enabling && accent) captureVisible();
            });
        }];
}
