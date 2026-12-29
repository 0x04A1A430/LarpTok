#import "../Runtime.h"
extern void LTInstallPictureInPicture(void);

static __weak UIViewController *feed;
static __weak id currentPlayer;

UIViewController *LTActiveFeed(void) { return feed; }
id LTActivePlayer(void) { return currentPlayer; }

static BOOL active(id player) {
    if (!player || !feed.viewIfLoaded.window || player != currentPlayer) return NO;
    id model = LTObject(player, @"model");
    id current = LTObject(feed, @"currentAweme");
    return model && (model == current || [LTObject(model, @"itemID") isEqual:LTObject(current, @"itemID")]);
}

static void applyRate(id player, BOOL reset) {
    if (!active(player)) return;
    BOOL enabled = LTEnabled(@"player.enabled");
    if (!enabled && !reset) return;
    double rate = enabled ? [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.player.rate"] : 1;
    if (!(rate >= 0.5 && rate <= 3)) rate = 1;
    SEL action = NSSelectorFromString(@"changeToSpeed:");
    Method m = LTMethod(object_getClass(player), action, "v24@0:8d16");
    if (m) ((void (*)(id, SEL, double))method_getImplementation(m))(player, action, rate);
}

static void installPlayer(Class cls) {
    SEL display = NSSelectorFromString(@"containerDidFullyDisplayWithReason:");
    Method m = LTMethod(cls, display, "v24@0:8q16");
    LTRecord(@"player.display", m ? 0 : -1);
    if (m) {
        IMP show = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^(id player, NSInteger reason) {
            ((void(*)(id, SEL, NSInteger))show)(player, display, reason);
            currentPlayer = player;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!active(player)) return;
                LTRecord(@"player.display", 1);
                applyRate(player, NO);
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
                [NSUserDefaults.standardUserDefaults setDouble:rate forKey:@"larptok.player.rate"];
            }
        });
        class_replaceMethod(cls, speed, replacement, method_getTypeEncoding(m));
    }
    SEL loop = NSSelectorFromString(@"playerDidLoopPlaying:");
    m = LTMethod(cls, loop, "v24@0:8@16");
    LTRecord(@"player.end", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^(id player, id event) {
            ((void(*)(id, SEL, id))prior)(player, loop, event);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!active(player) || feed.presentedViewController) return;
                LTRecord(@"player.end", 1);
                NSInteger mode = [NSUserDefaults.standardUserDefaults integerForKey:@"larptok.player.end"];
                if (mode != 1 && mode != 2) return;
                SEL action = NSSelectorFromString(mode == 1 ? @"pause" : @"scrollToNextVideo");
                Method handler = LTMethod(feed.class, action, "v16@0:8");
                if (handler) ((void(*)(id, SEL))method_getImplementation(handler))(feed, action);
            });
        });
        class_replaceMethod(cls, loop, replacement, method_getTypeEncoding(m));
    }
}

static void installGestures(void) {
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
    cls = NSClassFromString(@"TTKFeedTransitionService");
    SEL swipe = NSSelectorFromString(@"p_shouldSlideToUserProfileWithGesture:direction:model:");
    m = LTMethod(cls, swipe, "B40@0:8@16Q24@32");
    LTRecord(@"player.swipe", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        IMP replacement = imp_implementationWithBlock(^BOOL(id object, id gesture, NSUInteger direction, id model) {
            LTRecord(@"player.swipe", 1);
            return !LTEnabled(@"player.swipe") &&
                ((BOOL(*)(id, SEL, id, NSUInteger, id))prior)(object, swipe, gesture, direction, model);
        });
        class_replaceMethod(cls, swipe, replacement, method_getTypeEncoding(m));
    }
}

void LTInstallPlayer(void) {
    LTInstallPictureInPicture();
    LTAfter(@"AWENewFeedTableViewController", @"viewDidLayoutSubviews", ^(id owner) {
        UIViewController *controller = owner;
        if (controller.viewIfLoaded.window) feed = controller;
    });
    installPlayer(NSClassFromString(@"TTKMediaVideoPlayerController"));
    installGestures();
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTPlayerChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            applyRate(currentPlayer, YES);
        }];
}
