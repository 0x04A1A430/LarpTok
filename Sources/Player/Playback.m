#import "../Runtime.h"
#import "../Runtime/Visibility.h"
#import "SpeedPanel.h"
#import "End.h"
#import "PictureInPicture.h"
#import <AVFoundation/AVFoundation.h>
#import <stdatomic.h>
extern void LTInstallPictureInPicture(void);

static __weak UIViewController *feed;
static __weak id currentPlayer;
static BOOL pauseAtEnd;
static atomic_ulong displayVersion;

UIViewController *LTActiveFeed(void) { return feed; }
id LTActivePlayer(void) { return currentPlayer; }

static BOOL active(id player) {
    if (!player || !feed.viewIfLoaded.window || player != currentPlayer) return NO;
    id model = LTObject(player, @"model");
    id current = LTObject(feed, @"currentAweme");
    return LTPlaybackMatches(model, current);
}

static NSInteger endMode(void) {
    return [NSUserDefaults.standardUserDefaults integerForKey:@"larptok.player.end"];
}

static void refreshEndMode(void) {
    pauseAtEnd = endMode() == 1;
    LTSetSinglePlay(pauseAtEnd && active(currentPlayer) ? currentPlayer : nil);
}

static void applyActiveRate(id player, BOOL reset) {
    BOOL enabled = LTEnabled(@"player.enabled");
    if (!enabled && !reset) return;
    double rate = enabled ? [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.player.rate"] : 1;
    if (!(rate >= 0.5 && rate <= 3)) rate = 1;
    LTChangeSpeed(player, rate);
}

// Some TikTok 48.3.0 players leave the AVPlayer muted after a transition or
// PiP handoff. Walk the small player graph and restore audible playback.
static void recoverAudio(id root) {
    if (!root || [root isKindOfClass:NSNull.class]) return;
    NSMutableArray *pending = [NSMutableArray arrayWithObject:root];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSUInteger head = 0; head < pending.count && head < 80; head++) {
        id object = pending[head];
        if (!object || [object isKindOfClass:NSNull.class] || [object isKindOfClass:NSString.class] ||
            [object isKindOfClass:NSNumber.class]) continue;
        NSNumber *ident = @((uintptr_t)(__bridge void *)object);
        if ([seen containsObject:ident]) continue;
        [seen addObject:ident];
        if ([object isKindOfClass:AVPlayer.class]) {
            AVPlayer *player = (AVPlayer *)object;
            if (player.isMuted) player.muted = NO;
            if (player.volume < 0.999) player.volume = 1.0;
            continue;
        }
        for (NSString *key in @[@"player", @"avPlayer", @"videoPlayer", @"playerView", @"contentView",
                                @"playLayer", @"mediaPlayer", @"avPlayerLayer", @"activePlayer"]) {
            id child = LTObject(object, key);
            if (child && ![child isKindOfClass:NSNull.class]) [pending addObject:child];
        }
        Class cls = object_getClass(object);
        if (!cls) continue;
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(cls, &count);
        for (unsigned int i = 0; i < count && pending.count < 80; i++) {
            const char *encoding = ivar_getTypeEncoding(ivars[i]);
            if (!encoding || encoding[0] != '@') continue;
            id child = object_getIvar(object, ivars[i]);
            if (child && child != object) [pending addObject:child];
        }
        free(ivars);
    }
}

static void installPlayer(Class cls) {
    BOOL singlePlay = LTInstallSinglePlay(cls);
    SEL leave = NSSelectorFromString(@"containerDidEndDisplaying");
    Method endDisplay = LTMethod(cls, leave, "v16@0:8");
    if (endDisplay) {
        IMP original = method_getImplementation(endDisplay);
        class_replaceMethod(cls, leave, imp_implementationWithBlock(^(id player) {
            if (player == currentPlayer) {
                atomic_fetch_add(&displayVersion, 1);
                currentPlayer = nil;
                LTSetSinglePlay(nil);
            }
            ((void(*)(id,SEL))original)(player, leave);
        }), method_getTypeEncoding(endDisplay));
    }
    SEL display = NSSelectorFromString(@"containerDidFullyDisplayWithReason:");
    Method m = LTMethod(cls, display, "v24@0:8q16");
    LTRecord(@"player.display", m ? 0 : -1);
    if (m) {
        IMP show = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^(id player, NSInteger reason) {
            ((void(*)(id, SEL, NSInteger))show)(player, display, reason);
            recoverAudio(player);
            unsigned long version = atomic_fetch_add(&displayVersion, 1) + 1;
            currentPlayer = player;
            LTPlaybackDisplayChanged(player);
            if (version != atomic_load(&displayVersion)) return;
            refreshEndMode();
            dispatch_async(dispatch_get_main_queue(), ^{
                if (version != atomic_load(&displayVersion) || !active(player)) return;
                recoverAudio(player);
                if (pauseAtEnd) LTSetSinglePlay(player);
                LTRecord(@"player.display", 1);
                applyActiveRate(player, NO);
            });
        });
        class_replaceMethod(cls, display, replacement, method_getTypeEncoding(m));
    }
    SEL speed = NSSelectorFromString(@"changeToSpeed:");
    m = LTMethod(cls, speed, "v24@0:8d16");
    LTRecord(@"player.speed", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^(id player, double rate) {
            ((void(*)(id, SEL, double))prior)(player, speed, rate);
            if (!NSThread.isMainThread || !active(player)) return;
            LTRecord(@"player.speed", 1);
            if (rate >= 0.5 && rate <= 3 && LTEnabled(@"player.enabled") && LTEnabled(@"player.remember")) {
                NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
                if ([prefs doubleForKey:@"larptok.player.rate"] != rate)
                    [prefs setDouble:rate forKey:@"larptok.player.rate"];
            }
        });
        class_replaceMethod(cls, speed, replacement, method_getTypeEncoding(m));
    }
    SEL willLoop = NSSelectorFromString(@"playerWillLoopPlaying:");
    m = LTMethod(cls, willLoop, "v24@0:8@16");
    SEL pause = NSSelectorFromString(@"pause");
    Method pauseMethod = LTMethod(cls, pause, "B16@0:8");
    if (m && pauseMethod) {
        IMP prior = method_getImplementation(m);
        class_replaceMethod(cls, willLoop, imp_implementationWithBlock(^(id player, id event) {
            if (NSThread.isMainThread && endMode() == 1 && active(player)) {
                if (((BOOL(*)(id, SEL))method_getImplementation(pauseMethod))(player, pause))
                    LTRecord(@"player.end", 1);
            }
            ((void(*)(id, SEL, id))prior)(player, willLoop, event);
        }), method_getTypeEncoding(m));
    }
    SEL loop = NSSelectorFromString(@"playerDidLoopPlaying:");
    m = LTMethod(cls, loop, "v24@0:8@16");
    LTRecord(@"player.end", m || singlePlay ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^(id player, id event) {
            // TikTok can synchronously recycle this controller in its loop callback.
            unsigned long version = atomic_load(&displayVersion);
            id post = endMode() == 2 ? LTObject(player, @"model") : nil;
            ((void(*)(id, SEL, id))prior)(player, loop, event);
            dispatch_async(dispatch_get_main_queue(), ^{ recoverAudio(player); });
            if (!post) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIViewController *owner = feed;
                if (version != atomic_load(&displayVersion) || !active(player) ||
                    !LTPlaybackMatches(LTObject(player, @"model"), post) || owner.presentedViewController ||
                    UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
                    !LTFlag(owner, @"isCurrentFeedVCEqualsSelf") || endMode() != 2) return;
                SEL action = NSSelectorFromString(@"scrollToNextVideo");
                Method handler = LTMethod(owner.class, action, "v16@0:8");
                if (!handler) return;
                atomic_fetch_add(&displayVersion, 1);
                ((void(*)(id, SEL))method_getImplementation(handler))(owner, action);
                LTRecord(@"player.end", 1);
            });
        });
        class_replaceMethod(cls, loop, replacement, method_getTypeEncoding(m));
    }
}

static NSMutableSet<NSString *> *slideHooks;

// -1 left, +1 right, 0 unknown. Direction comes from the physical gesture so
// it does not depend on TikTok's private slide-direction enum mapping.
static NSInteger horizontalSwipeDirection(id gesture) {
    if ([gesture isKindOfClass:UISwipeGestureRecognizer.class]) {
        UISwipeGestureRecognizerDirection direction = ((UISwipeGestureRecognizer *)gesture).direction;
        if (direction == UISwipeGestureRecognizerDirectionRight) return 1;
        if (direction == UISwipeGestureRecognizerDirectionLeft) return -1;
        return 0;
    }
    if (![gesture isKindOfClass:UIPanGestureRecognizer.class]) return 0;
    UIPanGestureRecognizer *pan = gesture;
    CGPoint motion = [pan velocityInView:pan.view];
    if (CGPointEqualToPoint(motion, CGPointZero)) motion = [pan translationInView:pan.view];
    if (!LTHorizontalMotion(motion.x, motion.y) || motion.x == 0) return 0;
    return motion.x > 0 ? 1 : -1;
}

static BOOL ownsMethod(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL found = NO;
    for (unsigned int i = 0; i < count; i++) {
        if (sel_isEqual(method_getName(methods[i]), sel)) {
            found = YES;
            break;
        }
    }
    free(methods);
    return found;
}

static BOOL claimSlideHook(Class cls, SEL sel) {
    if (!cls || class_isMetaClass(cls) || !ownsMethod(cls, sel)) return NO;
    NSString *key = [NSString stringWithFormat:@"%s|%@", class_getName(cls), NSStringFromSelector(sel)];
    if ([slideHooks containsObject:key]) return NO;
    [slideHooks addObject:key];
    return YES;
}

static BOOL hookSlideTransition(Class cls, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "B32@0:8Q16@24") ?: LTMethod(cls, sel, "B32@0:8q16@24");
    if (!method || !claimSlideHook(cls, sel)) return method != NULL;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id owner, NSUInteger direction, id gesture) {
        NSInteger swipe = horizontalSwipeDirection(gesture);
        // Right swipe is the profile gesture and stays available even when
        // feed swipes are disabled. Left feed/tab slides are always blocked.
        if (swipe < 0 || (LTEnabled(@"player.swipe") && swipe == 0)) {
            LTRecord(@"player.horizontalSwipe", 1);
            return NO;
        }
        return ((BOOL(*)(id, SEL, NSUInteger, id))prior)(owner, sel, direction, gesture);
    }), method_getTypeEncoding(method));
    return YES;
}

static BOOL hookTabSlide(Class cls) {
    SEL sel = NSSelectorFromString(@"isTabSlideEnable");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method || !claimSlideHook(cls, sel)) return method != NULL;
    IMP native = method_getImplementation(method);
    (void)native;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id owner) {
        // Feed tabs must never slide horizontally; profile swipe is handled separately.
        (void)owner;
        return NO;
    }), method_getTypeEncoding(method));
    return YES;
}

static BOOL hookProfileSlide(Class cls) {
    SEL sel = NSSelectorFromString(@"p_shouldSlideToUserProfileWithGesture:direction:model:");
    Method method = LTMethod(cls, sel, "B40@0:8@16Q24@32") ?: LTMethod(cls, sel, "B40@0:8@16q24@32");
    if (!method || !claimSlideHook(cls, sel)) return method != NULL;
    IMP prior = method_getImplementation(method);
    (void)prior;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id object, id gesture, NSUInteger direction, id model) {
        (void)object;
        (void)direction;
        NSInteger swipe = horizontalSwipeDirection(gesture);
        if (swipe < 0) return NO;
        LTRecord(@"player.swipe", 1);
        return model != nil;
    }), method_getTypeEncoding(method));
    return YES;
}

// Hook only known feed controllers. Scanning every loaded class is unsafe:
// unrelated TikTok classes can share selector names with different ABI details.
static void scanSlideHooks(void) {
    for (NSString *name in @[@"AWEFeedContainerViewController", @"AWENewFeedTableViewController",
                             @"TTKFeedTransitionService", @"TTKFeedTransitionManager",
                             @"TTKFeedTransitionController"]) {
        Class cls = NSClassFromString(name);
        hookSlideTransition(cls, @"transition_shouldStartInteractiveTranstionForSlideDirection:gestureRecognizer:");
        hookSlideTransition(cls, @"transition_customActionShouldBeginForSlideDirection:gestureRecognizer:");
        hookTabSlide(cls);
        hookProfileSlide(cls);
    }
}

static void installGestures(void) {
    slideHooks = [NSMutableSet set];
    for (NSString *name in @[@"AWEFeedContainerViewController", @"AWENewFeedTableViewController"]) {
        Class controller = NSClassFromString(name);
        for (NSString *sel in @[@"transition_shouldStartInteractiveTranstionForSlideDirection:gestureRecognizer:",
                                @"transition_customActionShouldBeginForSlideDirection:gestureRecognizer:"])
            hookSlideTransition(controller, sel);
    }
    BOOL tab = hookTabSlide(NSClassFromString(@"AWEFeedContainerViewController"));
    LTRecord(@"player.horizontalSwipe", tab ? 0 : -1);
    BOOL profile = hookProfileSlide(NSClassFromString(@"TTKFeedTransitionService"));
    LTRecord(@"player.swipe", profile ? 0 : -1);
    scanSlideHooks();
    Class cls = NSClassFromString(@"TTKFeedInteractionPlayerContainerElement");
    SEL tap = NSSelectorFromString(@"p_shouldDisableDoubleTapLike");
    Method m = LTMethod(cls, tap, "B16@0:8");
    LTRecord(@"player.doubleTap", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^BOOL(id object) {
            LTRecord(@"player.doubleTap", 1);
            return LTEnabled(@"player.doubleTap") || ((BOOL(*)(id, SEL))prior)(object, tap);
        });
        class_replaceMethod(cls, tap, replacement, method_getTypeEncoding(m));
    }
}

void LTInstallPlayer(void) {
    Class targets[] = {object_getClass(NSClassFromString(@"TTKABTest")), NSClassFromString(@"ABTestCodeGen")};
    for (NSUInteger i = 0; i < sizeof(targets) / sizeof(*targets); i++) {
        LTOverrideFlag(targets[i], @"fypAutoScroll", @"player.nativeScroll", YES, NSUserDefaults.standardUserDefaults);
        LTOverrideFlag(targets[i], @"shouldEnableRightContainerAutoscroll", @"player.nativeScroll", YES, NSUserDefaults.standardUserDefaults);
    }
    LTInstallPictureInPicture();
    LTAfter(@"AWENewFeedTableViewController", @"viewDidLayoutSubviews", ^(id owner) {
        UIViewController *controller = owner;
        if (!controller.viewIfLoaded.window || (feed != controller && feed.viewIfLoaded.window &&
            !LTFlag(controller, @"isCurrentFeedVCEqualsSelf"))) return;
        feed = controller;
        // The feed may attach after the player. Only pause mode needs this retry.
        if (pauseAtEnd) LTSetSinglePlay(active(currentPlayer) ? currentPlayer : nil);
    });
    installPlayer(NSClassFromString(@"TTKMediaVideoPlayerController"));
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTPlayerEndChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            refreshEndMode();
        }];
    LTInstallSpeedPanel();
    installGestures();
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTPlayerChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            id player = currentPlayer;
            if (active(player)) applyActiveRate(player, YES);
        }];
}
