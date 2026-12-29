#import "../Runtime.h"
#import "PictureInPicture.h"

extern UIViewController *LTActiveFeed(void);
extern id LTActivePlayer(void);
static __weak id pendingPost;
static __weak id pendingComponent;
static __weak id pendingPlayer;

static void clearPending(void) {
    pendingPost = nil;
    pendingComponent = nil;
    pendingPlayer = nil;
}

static void prepareForExit(void) {
    clearPending();
    if (LTEnabled(@"privacy.appLock")) return;
    UIViewController *feed = LTActiveFeed();
    id player = LTActivePlayer();
    BOOL pip = LTEnabled(@"player.autoPip");
    BOOL audio = LTEnabled(@"player.background") || LTEnabled(@"player.audioOnly");
    if ((!pip && !audio) || !feed.viewIfLoaded.window || feed.presentedViewController ||
        !LTFlag(feed, @"isCurrentFeedVCEqualsSelf") || !LTFlag(feed, @"isPlaying")) return;
    id post = LTObject(feed, @"currentAweme");
    if (!post) return;
    Class managerClass = NSClassFromString(@"TTKFeedPictureInPictureManager");
    if (!LTPlayerFlagOff(managerClass, @"isInPictureInPicture")) return;
    pendingPost = post;
    if (audio && LTObject(player, @"model") == post && LTFlag(player, @"isPlaying")) pendingPlayer = player;
    if (!pip || !LTFlag(managerClass, @"isPipSystemVersionSupported") || !LTPlayerFlagOff(managerClass, @"isScreenLocked")) return;
    id manager = LTObject(managerClass, @"sharedInstance");
    id component = LTObject(manager, @"dataServiceDelegate");
    if (![component isKindOfClass:NSClassFromString(@"TTKFeedPictureInPictureComponent")]) return;
    if (LTPreparePip(manager, component, post)) {
        pendingComponent = component;
        LTRecord(@"player.pipPrepared", 1);
    }
}

static void enterBackground(void) {
    id post = pendingPost, component = pendingComponent, audio = pendingPlayer;
    clearPending();
    if (LTEnabled(@"privacy.appLock")) return;
    UIViewController *feed = LTActiveFeed();
    if (!post || LTObject(feed, @"currentAweme") != post || feed.presentedViewController) return;
    Class cls = NSClassFromString(@"TTKFeedPictureInPictureManager");
    if (!LTPlayerFlagOff(cls, @"isInPictureInPicture")) return;
    if (component && LTEnabled(@"player.autoPip") && LTPlayerFlagOff(cls, @"isScreenLocked") &&
        LTStartPip(LTObject(cls, @"sharedInstance"), component, post)) {
        LTRecord(@"player.pipRequested", 1);
        return;
    }
    if (!audio || LTActivePlayer() != audio) return;
    if (LTEnabled(@"player.background")) {
        if (LTBackgroundPlay(audio, post)) LTRecord(@"player.backgroundRequested", 1);
        return;
    }
    if (!LTEnabled(@"player.audioOnly")) return;
    // Let TikTok's own background observers update the lock state before checking it.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground ||
            LTEnabled(@"privacy.appLock") || !LTEnabled(@"player.audioOnly") ||
            LTActiveFeed() != feed || feed.presentedViewController || LTActivePlayer() != audio ||
            LTObject(feed, @"currentAweme") != post) return;
        if (LTScreenOffAudio(cls, audio, post)) LTRecord(@"player.audioOnlyRequested", 1);
    });
}

void LTInstallPictureInPicture(void) {
    Class component = NSClassFromString(@"TTKFeedPictureInPictureComponent");
    SEL reset = NSSelectorFromString(@"p_shouldApplyLegacySingleOpenReset");
    Method method = LTMethod(component, reset, "B16@0:8");
    LTRecord(@"player.alwaysPip", method ? 0 : -1);
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(component, reset, imp_implementationWithBlock(^BOOL(id owner) {
            if (!LTEnabled(@"privacy.appLock") && LTEnabled(@"player.alwaysPip")) {
                LTRecord(@"player.alwaysPip", 1);
                return NO;
            }
            return ((BOOL(*)(id,SEL))prior)(owner, reset);
        }), method_getTypeEncoding(method));
    }
    // Resigning active also occurs for Control Center. Never start playback until background entry.
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { prepareForExit(); }];
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { enterBackground(); }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { clearPending(); }];
}
