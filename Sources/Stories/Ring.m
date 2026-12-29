#import "Ring.h"
#import "../Runtime.h"

static NSMapTable<UIView *, id> *storyAdapters;
static NSHashTable<UIView *> *avatars;
static char ringOverlayKey;
static NSTimer *nextExpiration;

static NSString *viewerAccount(void) {
    return LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
}

static void resetHistory(void) {
    UIViewController *top = LTTopController(nil);
    if (!top.viewIfLoaded.window.isKeyWindow || [top isKindOfClass:UIAlertController.class]) return;
    NSString *account = viewerAccount();
    BOOL valid = LTStoryIdentifier(account);
    NSString *message = valid ?
        LTTitle(@"Удалить отметки только для текущего аккаунта на этом устройстве? История просмотров TikTok останется без изменений.",
                @"Clear marks for the current account on this device? TikTok’s viewing history will remain unchanged.") :
        LTTitle(@"Войдите в аккаунт TikTok.", @"Sign in to TikTok.");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Локальные отметки историй", @"Local story marks")
        message:message preferredStyle:UIAlertControllerStyleAlert];
    if (valid) [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Сбросить", @"Reset")
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            if (!LTResetStoryHistory(NSUserDefaults.standardUserDefaults, account, viewerAccount())) return;
            [NSNotificationCenter.defaultCenter postNotificationName:@"LTStoryHistoryReset" object:nil];
            [NSNotificationCenter.defaultCenter postNotificationName:@"LTStorySeenChanged" object:nil];
        }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

static id storyOwner(UIView *view) {
    return [view isKindOfClass:NSClassFromString(@"TTKStoryAvatarView")] ? view : [storyAdapters objectForKey:view];
}

static CGFloat ringWidth(id source) {
    SEL sel = NSSelectorFromString(@"borderWidth");
    Method getter = LTMethod(object_getClass(source), sel, "d16@0:8");
    return getter ? ((double(*)(id,SEL))method_getImplementation(getter))(source, sel) : 0;
}

static void updateRing(UIView *view) {
    UIView *overlay = objc_getAssociatedObject(view, &ringOverlayKey);
    unsigned rgb = [NSUserDefaults.standardUserDefaults integerForKey:@"larptok.story.ringRGB"] & 0xFFFFFF;
    UIView *border = nil;
    CGFloat width = 0;
    BOOL custom = LTEnabled(@"story.customRing");
    BOOL local = LTEnabled(@"story.localSeen");
    NSTimeInterval remaining = 0;
    if ((custom || local) && view.window) {
        BOOL legacy = [view isKindOfClass:NSClassFromString(@"TTKStoryAvatarView")];
        id owner = storyOwner(view);
        if (local && owner) {
            remaining = LTLocalRingRemaining(owner, NSUserDefaults.standardUserDefaults, viewerAccount(), NSDate.date.timeIntervalSince1970);
        }
        if (remaining > 0 || (custom && LTUnseenStory(owner))) {
            id source = legacy ? LTObject(view, @"border") : LTObject(view, @"backgroundColorBorder");
            border = legacy ? LTObject(source, @"gradientColorBorder") : source;
            width = ringWidth(source);
        }
    }
    if (![border isKindOfClass:UIView.class] || ![border isDescendantOfView:view] ||
        CGRectIsEmpty(border.bounds) || !(width > 0 && width < CGRectGetWidth(border.bounds) / 2)) {
        [overlay removeFromSuperview];
        return;
    }
    // Draw only over the existing gradient. TikTok retains control of hiding and masking it.
    if (!overlay) {
        overlay = [UIView new];
        overlay.userInteractionEnabled = NO;
        overlay.accessibilityElementsHidden = YES;
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(view, &ringOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (overlay.superview != border) {
        [border addSubview:overlay];
        LTRecord(@"story.ring", 1);
    }
    overlay.frame = border.bounds;
    overlay.layer.cornerRadius = MIN(CGRectGetWidth(border.bounds), CGRectGetHeight(border.bounds)) / 2;
    overlay.layer.borderWidth = width;
    if (remaining && (!nextExpiration || nextExpiration.fireDate.timeIntervalSinceNow > remaining + 0.1)) {
        [nextExpiration invalidate];
        nextExpiration = [NSTimer scheduledTimerWithTimeInterval:remaining repeats:NO block:^(NSTimer *timer) {
            nextExpiration = nil;
            LTPruneStoryHistory(NSUserDefaults.standardUserDefaults, viewerAccount(), NSDate.date.timeIntervalSince1970);
            for (UIView *avatar in avatars.allObjects) updateRing(avatar);
        }];
    }
    overlay.layer.borderColor = remaining ? UIColor.systemGray3Color.CGColor :
        [UIColor colorWithRed:(rgb >> 16) / 255.0 green:((rgb >> 8) & 255) / 255.0
        blue:(rgb & 255) / 255.0 alpha:1].CGColor;
}

void LTInstallRing(void) {
    LTRegisterRing(NSUserDefaults.standardUserDefaults);
    storyAdapters = [NSMapTable weakToWeakObjectsMapTable];
    avatars = [NSHashTable weakObjectsHashTable];
    Class ring = NSClassFromString(@"TTKAvatarRingView");
    Class adapter = NSClassFromString(@"TTKAvatarStoryAdapter");
    SEL configure = NSSelectorFromString(@"configWithNode:");
    Method method = LTMethod(ring, configure, "v24@0:8@16");
    if (method && adapter && [ring isSubclassOfClass:UIView.class]) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(ring, configure, imp_implementationWithBlock(^(UIView *view, id node) {
            [storyAdapters removeObjectForKey:view];
            ((void(*)(id,SEL,id))prior)(view, configure, node);
            id avatar = LTObject(LTObject(view, @"context"), @"avatar");
            id owner = LTStoryAdapter(node, avatar, adapter);
            if (owner) {
                [storyAdapters setObject:owner forKey:view];
                [avatars addObject:view];
            }
            updateRing(view);
        }), method_getTypeEncoding(method));
    }
    for (NSString *name in @[@"TTKStoryAvatarView", @"TTKAvatarRingView"]) {
        if (![NSClassFromString(name) isSubclassOfClass:UIView.class]) continue;
        LTAfter(name, @"layoutSubviews", ^(id view) {
            [avatars addObject:view];
            updateRing(view);
        });
        LTAfter(name, @"p_refreshUIForStateChange", ^(id view) { updateRing(view); });
    }
    Class model = NSClassFromString(@"TTKUserStateAvatarStoryViewModel");
    SEL count = NSSelectorFromString(@"setUnviewedStoryCount:");
    Method setter = LTMethod(model, count, "v24@0:8Q16");
    if (setter) {
        IMP prior = method_getImplementation(setter);
        class_replaceMethod(model, count, imp_implementationWithBlock(^(id owner, NSUInteger value) {
            ((void(*)(id,SEL,NSUInteger))prior)(owner, count, value);
            if (!LTEnabled(@"story.customRing") && !LTEnabled(@"story.localSeen")) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                for (UIView *view in avatars.allObjects) {
                    if (LTObject(storyOwner(view), @"avatarViewModel") == owner) updateRing(view);
                }
            });
        }), method_getTypeEncoding(setter));
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (![note.object isEqual:@"story.ringRGB"] && ![note.object isEqual:@"story.customRing"] &&
                ![note.object isEqual:@"story.localSeen"]) return;
            if (!LTEnabled(@"story.localSeen")) {
                [nextExpiration invalidate];
                nextExpiration = nil;
            }
            for (UIView *view in avatars.allObjects) updateRing(view);
        }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTResetStorySeen" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { resetHistory(); }];
    for (NSString *name in @[@"LTStorySeenChanged", UIApplicationDidBecomeActiveNotification, UIApplicationSignificantTimeChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [nextExpiration invalidate];
                nextExpiration = nil;
                if (![note.name isEqual:@"LTStorySeenChanged"])
                    LTPruneStoryHistory(NSUserDefaults.standardUserDefaults, viewerAccount(), NSDate.date.timeIntervalSince1970);
                for (UIView *view in avatars.allObjects) updateRing(view);
            }];
    }
}
