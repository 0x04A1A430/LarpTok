#import "../Runtime.h"
#import "PictureInPicture.h"

extern UIViewController *LTActiveFeed(void);
extern id LTActivePlayer(void);
@interface LTPlaybackExit : NSObject
@property(nonatomic, weak) UIViewController *feed;
@property(nonatomic, strong) id post;
@property(nonatomic, weak) id component, player;
@property(nonatomic) BOOL requestedPip, inBackground;
@end
@implementation LTPlaybackExit
@end

static LTPlaybackExit *pending;

static void prepareForExit(void) {
    pending = nil;
    if (LTEnabled(@"privacy.appLock")) return;
    BOOL automatic = LTEnabled(@"player.autoPip"), keep = LTEnabled(@"player.alwaysPip");
    BOOL audio = LTEnabled(@"player.background") || LTEnabled(@"player.audioOnly");
    UIViewController *feed = LTActiveFeed();
    if ((!automatic && !keep && !audio) || !feed.viewIfLoaded.window || feed.presentedViewController ||
        !LTFlag(feed, @"isCurrentFeedVCEqualsSelf") || !LTFlag(feed, @"isPlaying")) return;
    id post = LTObject(feed, @"currentAweme");
    Class cls = NSClassFromString(@"TTKFeedPictureInPictureManager");
    if (!post || !LTPlayerFlagOff(cls, @"isInPictureInPicture")) return;
    LTPlaybackExit *intent = [LTPlaybackExit new];
    intent.feed = feed;
    intent.post = post;
    id player = LTActivePlayer();
    if (audio && LTPlaybackMatches(LTObject(player, @"model"), post) && LTFlag(player, @"isPlaying"))
        intent.player = player;

    if (automatic || keep) {
        id manager = LTObject(cls, @"sharedInstance");
        id component = LTObject(manager, @"dataServiceDelegate");
        if ([component isKindOfClass:NSClassFromString(@"TTKFeedPictureInPictureComponent")] &&
            LTShouldArmPip(cls, component, automatic, keep) && LTPreparePip(manager, component, post)) {
            intent.component = component;
            LTRecord(@"player.pipPrepared", 1);
        }
    }
    if (intent.component || intent.player) pending = intent;
}

static BOOL currentExit(LTPlaybackExit *intent) {
    UIViewController *feed = intent.feed;
    return intent && intent == pending && intent.inBackground && feed && feed == LTActiveFeed() &&
        !feed.presentedViewController && !LTEnabled(@"privacy.appLock") &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateBackground &&
        LTPlaybackMatches(LTObject(feed, @"currentAweme"), intent.post);
}

static void startAudio(LTPlaybackExit *intent) {
    if (!currentExit(intent) || intent.requestedPip) return;
    id player = intent.player;
    Class cls = NSClassFromString(@"TTKFeedPictureInPictureManager");
    if (!player || player != LTActivePlayer() || !LTPlayerFlagOff(cls, @"isInPictureInPicture")) return;
    BOOL background = LTEnabled(@"player.background");
    if (!background && (!LTEnabled(@"player.audioOnly") || !LTFlag(cls, @"isScreenLocked"))) return;
    pending = nil;
    BOOL played = background ? LTBackgroundPlay(player, intent.post) : LTScreenOffAudio(cls, player, intent.post);
    if (played) LTRecord(background ? @"player.backgroundRequested" : @"player.audioOnlyRequested", 1);
}

static void enterBackground(void) {
    LTPlaybackExit *intent = pending;
    if (!intent || intent.inBackground) return;
    intent.inBackground = YES;
    // Allow delayed screen-lock and PiP failure notifications only during this transition.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (intent == pending) pending = nil;
    });
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!currentExit(intent)) return;
        Class cls = NSClassFromString(@"TTKFeedPictureInPictureManager");
        if (!LTPlayerFlagOff(cls, @"isInPictureInPicture")) return;
        if (intent.component && (LTEnabled(@"player.autoPip") || LTEnabled(@"player.alwaysPip")) &&
            LTPlayerFlagOff(cls, @"isScreenLocked")) {
            intent.requestedPip = YES;
            if (LTStartPip(LTObject(cls, @"sharedInstance"), intent.component, intent.post)) {
                LTRecord(@"player.pipRequested", 1);
                return;
            }
            intent.requestedPip = NO;
        }
        startAudio(intent);
    });
}

static void observePipResult(Class component) {
    SEL started = NSSelectorFromString(@"pip_serviceDidStart:");
    Method success = LTMethod(component, started, "v24@0:8@16");
    if (success) {
        void (*original)(id, SEL, id) = (void *)method_getImplementation(success);
        class_replaceMethod(component, started, imp_implementationWithBlock(^(id owner, id service) {
            if (NSThread.isMainThread && pending.component == owner) {
                pending = nil;
                LTRecord(@"player.pipStarted", 1);
            }
            original(owner, started, service);
        }), method_getTypeEncoding(success));
    }
    SEL failed = NSSelectorFromString(@"pip_service:failedToStartWithError:");
    Method method = LTMethod(component, failed, "v32@0:8@16@24");
    if (method) {
        void (*original)(id, SEL, id, id) = (void *)method_getImplementation(method);
        class_replaceMethod(component, failed, imp_implementationWithBlock(^(id owner, id service, id error) {
            LTPlaybackExit *intent = NSThread.isMainThread ? pending : nil;
            original(owner, failed, service, error);
            if (!intent.requestedPip || intent.component != owner) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!currentExit(intent)) return;
                intent.requestedPip = NO;
                LTRecord(@"player.pipFailed", 1);
                startAudio(intent);
            });
        }), method_getTypeEncoding(method));
    }
    LTAfter(NSStringFromClass(component), @"handleScreenLock", ^(id owner) {
        if (NSThread.isMainThread && pending.inBackground && LTEnabled(@"player.audioOnly") &&
            LTFlag(NSClassFromString(@"TTKFeedPictureInPictureManager"), @"isScreenLocked"))
            startAudio(pending);
    });
}

void LTInstallPictureInPicture(void) {
    Class component = NSClassFromString(@"TTKFeedPictureInPictureComponent");
    if (component) observePipResult(component);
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
        usingBlock:^(NSNotification *note) { pending = nil; }];
}
