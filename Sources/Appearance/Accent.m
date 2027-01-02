#import "../Runtime.h"
#import "Accent.h"

extern void LTRefreshHearts(UIColor *color);
extern void LTCaptureHeart(UIView *view);

static UIColor *accent, *foreground;
static NSHashTable *targets;
static char colorsKey, titleKey, attributedColorsKey, layerColorsKey;
static NSHashTable *layerTargets;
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
    @try {
        updatingTitle = YES;
        [button setTitleColor:adjust ? foreground : saved forState:UIControlStateNormal];
    } @finally {
        updatingTitle = NO;
    }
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
            objc_setAssociatedObject(view, &colorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (![objc_getAssociatedObject(view, &attributedColorsKey) count]) [targets removeObject:view];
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

static NSMutableSet<NSString *> *installedSetters;

static BOOL claimSetter(Class cls, SEL sel) {
    if (!installedSetters) installedSetters = [NSMutableSet set];
    NSString *key = [NSString stringWithFormat:@"%@|%@", NSStringFromClass(cls), NSStringFromSelector(sel)];
    if ([installedSetters containsObject:key]) return NO;
    [installedSetters addObject:key];
    return YES;
}

static void LTColorSetter(Class cls, SEL sel) {
    Method method = LTMethod(cls, sel, "v24@0:8@16");
    if (!method || !claimSetter(cls, sel)) return;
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
    if (!method || !claimSetter(UIButton.class, sel)) return;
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

static BOOL LTAttributedHasBrand(NSAttributedString *source) {
    if (![source isKindOfClass:NSAttributedString.class] || !source.length) return NO;
    __block BOOL found = NO;
    [source enumerateAttributesInRange:NSMakeRange(0, source.length) options:0
        usingBlock:^(NSDictionary<NSAttributedStringKey, id> *attrs, NSRange range, BOOL *stop) {
            (void)range;
            for (NSString *key in @[NSForegroundColorAttributeName, NSBackgroundColorAttributeName,
                                    NSUnderlineColorAttributeName, NSStrokeColorAttributeName]) {
                id value = attrs[key];
                if ([value isKindOfClass:UIColor.class] && isBrand(value)) { found = YES; *stop = YES; return; }
            }
        }];
    return found;
}

static NSAttributedString *LTMapAttributed(NSAttributedString *source) {
    if (!accent || ![source isKindOfClass:NSAttributedString.class] || !source.length) return source;
    __block NSMutableAttributedString *result = nil;
    [source enumerateAttributesInRange:NSMakeRange(0, source.length) options:0
        usingBlock:^(NSDictionary<NSAttributedStringKey, id> *attrs, NSRange range, BOOL *stop) {
            (void)stop;
            NSMutableDictionary *changed = nil;
            for (NSString *key in @[NSForegroundColorAttributeName, NSBackgroundColorAttributeName,
                                    NSUnderlineColorAttributeName, NSStrokeColorAttributeName]) {
                id value = attrs[key];
                if (![value isKindOfClass:UIColor.class]) continue;
                CGFloat r, g, b, a;
                if (![value getRed:&r green:&g blue:&b alpha:&a] || a <= 0 || !LTBrandRGB(r, g, b)) continue;
                if (!changed) changed = [NSMutableDictionary dictionaryWithDictionary:attrs];
                changed[key] = a == 1 ? accent : [accent colorWithAlphaComponent:a];
            }
            if (changed) {
                if (!result) result = [source mutableCopy];
                [result setAttributes:changed range:range];
            }
        }];
    return result ?: source;
}

static void LTAttributedSetter(Class cls, SEL sel, BOOL stateful) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return;
    const char *types = method_getTypeEncoding(method);
    NSString *selectorName = NSStringFromSelector(sel);
    if (stateful) {
        if (strcmp(types, "v32@0:8@16Q24") || !claimSetter(cls, sel)) return;
        void (*prior)(id, SEL, NSAttributedString *, UIControlState) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id view, NSAttributedString *text, UIControlState state) {
            if (!NSThread.isMainThread || mappingColor || LTExcluded(view)) {
                prior(view, sel, text, state);
                return;
            }
            mappingColor = YES;
            @try {
                NSString *key = [NSString stringWithFormat:@"%@|%lu", selectorName, (unsigned long)state];
                NSMutableDictionary *saved = objc_getAssociatedObject(view, &attributedColorsKey);
                BOOL brand = LTAttributedHasBrand(text);
                if (brand) {
                    if (!saved) {
                        saved = [NSMutableDictionary dictionary];
                        objc_setAssociatedObject(view, &attributedColorsKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        [targets addObject:view];
                    }
                    saved[key] = text.copy;
                } else {
                    [saved removeObjectForKey:key];
                    if (!saved.count) {
                        objc_setAssociatedObject(view, &attributedColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        if (![objc_getAssociatedObject(view, &colorsKey) count]) [targets removeObject:view];
                    }
                }
                prior(view, sel, LTMapAttributed(text), state);
            } @finally {
                mappingColor = NO;
            }
        }), types);
    } else {
        if (strcmp(types, "v24@0:8@16") || !claimSetter(cls, sel)) return;
        void (*prior)(id, SEL, NSAttributedString *) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id view, NSAttributedString *text) {
            if (!NSThread.isMainThread || mappingColor || LTExcluded(view)) {
                prior(view, sel, text);
                return;
            }
            mappingColor = YES;
            @try {
                NSMutableDictionary *saved = objc_getAssociatedObject(view, &attributedColorsKey);
                BOOL brand = LTAttributedHasBrand(text);
                if (brand) {
                    if (!saved) {
                        saved = [NSMutableDictionary dictionary];
                        objc_setAssociatedObject(view, &attributedColorsKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        [targets addObject:view];
                    }
                    saved[selectorName] = text.copy;
                } else {
                    [saved removeObjectForKey:selectorName];
                    if (!saved.count) {
                        objc_setAssociatedObject(view, &attributedColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        if (![objc_getAssociatedObject(view, &colorsKey) count]) [targets removeObject:view];
                    }
                }
                prior(view, sel, LTMapAttributed(text));
            } @finally {
                mappingColor = NO;
            }
        }), types);
    }
}

static void LTColorLayerSetter(Class cls, SEL sel) {
    Method method = LTMethod(cls, sel, "v20@0:8^v16");
    if (!method || !claimSetter(cls, sel)) return;
    const char *types = method_getTypeEncoding(method);
    NSString *key = NSStringFromSelector(sel);
    void (*prior)(id, SEL, CGColorRef) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id layer, CGColorRef color) {
        if (!NSThread.isMainThread || mappingColor || !color) {
            prior(layer, sel, color);
            return;
        }
        id delegate = [layer isKindOfClass:CALayer.class] ? ((CALayer *)layer).delegate : nil;
        if ([delegate isKindOfClass:UIView.class] && LTExcluded(delegate)) {
            prior(layer, sel, color);
            return;
        }
        mappingColor = YES;
        @try {
            UIColor *original = [UIColor colorWithCGColor:color];
            BOOL brand = original && isBrand(original);
            NSMutableDictionary *saved = objc_getAssociatedObject(layer, &layerColorsKey);
            if (!brand && !saved[key]) {
                prior(layer, sel, color);
                return;
            }
            if (brand) {
                if (!saved) {
                    saved = [NSMutableDictionary dictionary];
                    objc_setAssociatedObject(layer, &layerColorsKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [layerTargets addObject:layer];
                }
                saved[key] = original;
            } else {
                [saved removeObjectForKey:key];
                if (!saved.count) {
                    [layerTargets removeObject:layer];
                    objc_setAssociatedObject(layer, &layerColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
            if (brand && accent) {
                CGFloat r, g, b, a;
                [original getRed:&r green:&g blue:&b alpha:&a];
                UIColor *mapped = a == 1 ? accent : [accent colorWithAlphaComponent:a];
                prior(layer, sel, mapped.CGColor);
            } else {
                prior(layer, sel, color);
            }
        } @finally {
            mappingColor = NO;
        }
    }), types);
}

static void captureLayer(CALayer *layer, unsigned depth) {
    if (!layer || depth > 6) return;
    if ([layer.delegate isKindOfClass:UIView.class] && LTExcluded(layer.delegate)) return;
    if (isBrand(layer.backgroundColor ? [UIColor colorWithCGColor:layer.backgroundColor] : nil))
        layer.backgroundColor = layer.backgroundColor;
    if (isBrand(layer.borderColor ? [UIColor colorWithCGColor:layer.borderColor] : nil))
        layer.borderColor = layer.borderColor;
    if (isBrand(layer.shadowColor ? [UIColor colorWithCGColor:layer.shadowColor] : nil))
        layer.shadowColor = layer.shadowColor;
    if ([layer isKindOfClass:CAShapeLayer.class]) {
        CAShapeLayer *shape = (CAShapeLayer *)layer;
        if (isBrand(shape.strokeColor ? [UIColor colorWithCGColor:shape.strokeColor] : nil))
            shape.strokeColor = shape.strokeColor;
        if (isBrand(shape.fillColor ? [UIColor colorWithCGColor:shape.fillColor] : nil))
            shape.fillColor = shape.fillColor;
    }
    for (CALayer *child in layer.sublayers) captureLayer(child, depth + 1);
}

static void replayLayers(void) {
    for (id layer in layerTargets.allObjects) {
        NSDictionary *items = [objc_getAssociatedObject(layer, &layerColorsKey) copy];
        for (NSString *name in items) {
            UIColor *original = items[name];
            SEL sel = NSSelectorFromString(name);
            if (![layer respondsToSelector:sel]) continue;
            void (*setter)(id, SEL, CGColorRef) = (void *)[layer methodForSelector:sel];
            setter(layer, sel, original.CGColor);
        }
    }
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
                captureLayer(view.layer, 0);
                if (isBrand(view.backgroundColor)) [view setBackgroundColor:view.backgroundColor];
                if (view.tintColor != view.superview.tintColor && isBrand(view.tintColor))
                    [view setTintColor:view.tintColor];
                if ([view isKindOfClass:UILabel.class]) {
                    UILabel *label = (UILabel *)view;
                    if (isBrand(label.textColor)) [label setTextColor:label.textColor];
                    if (LTAttributedHasBrand(label.attributedText)) [label setAttributedText:label.attributedText];
                } else if ([view isKindOfClass:UISwitch.class]) {
                    UISwitch *toggle = (UISwitch *)view;
                    if (isBrand(toggle.onTintColor)) [toggle setOnTintColor:toggle.onTintColor];
                } else if ([view isKindOfClass:UIButton.class]) {
                    UIButton *button = (UIButton *)view;
                    UIColor *color = [button titleColorForState:UIControlStateNormal];
                    if (isBrand(color)) [button setTitleColor:color forState:UIControlStateNormal];
                    NSAttributedString *title = [button attributedTitleForState:UIControlStateNormal];
                    if (LTAttributedHasBrand(title)) [button setAttributedTitle:title forState:UIControlStateNormal];
                } else if ([view isKindOfClass:UITextView.class]) {
                    UITextView *text = (UITextView *)view;
                    if (isBrand(text.textColor)) [text setTextColor:text.textColor];
                    if (LTAttributedHasBrand(text.attributedText)) [text setAttributedText:text.attributedText];
                } else if ([view isKindOfClass:UITextField.class]) {
                    UITextField *field = (UITextField *)view;
                    if (isBrand(field.textColor)) [field setTextColor:field.textColor];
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
                if (![view respondsToSelector:sel]) continue;
                void (*setter)(id, SEL, id) = (void *)[view methodForSelector:sel];
                setter(view, sel, items[name]);
            } else {
                [(UIButton *)view setTitleColor:items[name] forState:[name unsignedIntegerValue]];
            }
        }
        NSDictionary *attributed = [objc_getAssociatedObject(view, &attributedColorsKey) copy];
        for (NSString *record in attributed) {
            NSArray<NSString *> *parts = [record componentsSeparatedByString:@"|"];
            SEL sel = NSSelectorFromString(parts.firstObject);
            id value = attributed[record];
            if (![view respondsToSelector:sel]) continue;
            if (parts.count > 1) {
                UIControlState state = (UIControlState)parts[1].integerValue;
                void (*setter)(id, SEL, id, UIControlState) = (void *)[view methodForSelector:sel];
                setter(view, sel, value, state);
            } else {
                void (*setter)(id, SEL, id) = (void *)[view methodForSelector:sel];
                setter(view, sel, value);
            }
        }
    }
    replayLayers();
}

static void installColorSetters(void) {
    if (!accent) return;
    if (!targets) targets = [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality];
    if (!layerTargets) layerTargets = [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality];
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
    LTColorSetter(UITextView.class, @selector(setTextColor:));
    LTColorSetter(UITextField.class, @selector(setTextColor:));
    LTColorSetter(UISwitch.class, @selector(setThumbTintColor:));
    LTColorSetter(UIPageControl.class, @selector(setPageIndicatorTintColor:));
    LTColorSetter(UITabBar.class, @selector(setUnselectedItemTintColor:));
    LTColorSetter(UIBarButtonItem.class, @selector(setTintColor:));
    LTColorSetter(NSClassFromString(@"TUXAlertBadge"), NSSelectorFromString(@"setFillColor:"));
    LTColorSetter(NSClassFromString(@"AWEIMUnreadDotView"), NSSelectorFromString(@"setLayerFillColor:"));
    LTTitleSetter();
    LTAttributedSetter(UILabel.class, @selector(setAttributedText:), NO);
    LTAttributedSetter(UITextView.class, @selector(setAttributedText:), NO);
    LTAttributedSetter(UIButton.class, @selector(setAttributedTitle:forState:), YES);
    if ([CALayer class]) {
        LTColorLayerSetter(CALayer.class, @selector(setBackgroundColor:));
        LTColorLayerSetter(CALayer.class, @selector(setBorderColor:));
        LTColorLayerSetter(CALayer.class, @selector(setShadowColor:));
        Class shape = NSClassFromString(@"CAShapeLayer");
        if (shape) {
            LTColorLayerSetter(shape, @selector(setStrokeColor:));
            LTColorLayerSetter(shape, @selector(setFillColor:));
        }
    }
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
