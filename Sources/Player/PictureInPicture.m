#import "../Runtime.h"
#import "PictureInPicture.h"
#import <AVFoundation/AVFoundation.h>

extern UIViewController *LTActiveFeed(void);
extern id LTActivePlayer(void);
@interface LTPlaybackExit : NSObject
@property(nonatomic, weak) UIViewController *feed;
@property(nonatomic, strong) id post;
@property(nonatomic, weak) id component, player;
@property(nonatomic) BOOL requestedPip, inBackground, locked;
@property(nonatomic) NSTimeInterval deadline;
@property(nonatomic, copy) AVAudioSessionCategory previous;
@property(nonatomic, copy) AVAudioSessionMode mode;
@property(nonatomic) AVAudioSessionCategoryOptions options;
@end
@implementation LTPlaybackExit
@end

static LTPlaybackExit *pending, *playing;
static UIBackgroundTaskIdentifier audioHandoff;

static void clearPending(void) {
    pending = nil;
    if (audioHandoff == UIBackgroundTaskInvalid) return;
    UIBackgroundTaskIdentifier task = audioHandoff;
    audioHandoff = UIBackgroundTaskInvalid;
    [UIApplication.sharedApplication endBackgroundTask:task];
}

static void restoreSession(LTPlaybackExit *intent) {
    if (!intent.previous) return;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    // A recorder, call or PiP may have taken ownership since the transition.
    if ([session.category isEqual:AVAudioSessionCategoryPlayback] &&
        [session.mode isEqual:AVAudioSessionModeDefault] && !session.categoryOptions &&
        ![session setCategory:intent.previous mode:intent.mode options:intent.options error:NULL])
        LTRecord(@"player.audioRestoreError", 1);
    intent.previous = nil;
}

static BOOL activateSession(LTPlaybackExit *intent) {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (![session.category isEqual:AVAudioSessionCategoryPlayback]) {
        if (![session.category isEqual:AVAudioSessionCategoryAmbient] &&
            ![session.category isEqual:AVAudioSessionCategorySoloAmbient]) return NO;
        if (session.otherAudioPlaying) return NO;
        intent.previous = session.category;
        intent.mode = session.mode;
        intent.options = session.categoryOptions;
        if (![session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:NULL]) {
            intent.previous = nil;
            return NO;
        }
    }
    return [session setActive:YES error:NULL];
}

static void finishAudio(BOOL stop) {
    LTPlaybackExit *intent = playing;
    if (!intent) return;
    playing = nil;
    id player = intent.player;
    if (player && player == LTActivePlayer() && LTPlaybackMatches(LTObject(player, @"model"), intent.post) &&
        LTPlayerFlagOff(NSClassFromString(@"TTKFeedPictureInPictureManager"), @"isInPictureInPicture")) {
        if (stop && LTFlag(player, @"isPlaying")) LTFlag(player, @"pause");
        if (!LTRestoreVideo(player, intent.post)) LTRecord(@"player.audioRestoreError", 1);
    }
    restoreSession(intent);
}

static void prepareForExit(void) {
    clearPending();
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
    if (audio && LTCanContinueAudio(player, post) && LTFlag(player, @"isPlaying"))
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
        NSProcessInfo.processInfo.systemUptime <= intent.deadline &&
        !feed.presentedViewController && !LTEnabled(@"privacy.appLock") &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateBackground &&
        LTPlaybackMatches(LTObject(feed, @"currentAweme"), intent.post);
}

static void startAudio(LTPlaybackExit *intent) {
    if (!currentExit(intent) || intent.requestedPip || playing) return;
    id player = intent.player;
    Class cls = NSClassFromString(@"TTKFeedPictureInPictureManager");
    if (!player || player != LTActivePlayer() || !LTCanContinueAudio(player, intent.post)) return;
    BOOL background = LTEnabled(@"player.background");
    BOOL locked = intent.locked || !UIApplication.sharedApplication.protectedDataAvailable || LTFlag(cls, @"isScreenLocked");
    if (!LTWantsBackgroundAudio(background, LTEnabled(@"player.audioOnly"), locked,
        !LTPipInactive(cls, LTObject(cls, @"sharedInstance")), LTEnabled(@"privacy.appLock"))) return;
    LTRecord(background ? @"player.backgroundRequested" : @"player.audioOnlyRequested", 1);
    if (!activateSession(intent) || !LTBackgroundPlay(player, intent.post)) {
        restoreSession(intent);
        if (intent == pending) clearPending();
        LTRecord(@"player.audioFailed", 1);
        return;
    }
    if (intent != pending) {
        LTRestoreVideo(player, intent.post);
        restoreSession(intent);
        return;
    }
    playing = intent;
    clearPending();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (playing != intent) return;
        if (player == LTActivePlayer() && LTPlaybackMatches(LTObject(player, @"model"), intent.post) &&
            LTFlag(player, @"isPlaying")) LTRecord(@"player.audioStarted", 1);
        else {
            LTRecord(@"player.audioFailed", 1);
            finishAudio(NO);
        }
    });
}

static void enterBackground(void) {
    LTPlaybackExit *intent = pending;
    if (!intent || intent.inBackground) return;
    intent.inBackground = YES;
    // Protected data can remain available for several seconds after lock.
    BOOL lockOnly = intent.player && LTEnabled(@"player.audioOnly") && !LTEnabled(@"player.background");
    NSTimeInterval timeout = lockOnly ? 15 : 2;
    intent.deadline = NSProcessInfo.processInfo.systemUptime + timeout;
    // Allow time for the protected-data notification during an active
    // playback transition. Backgrounding alone must never start lock-only audio.
    if ((lockOnly || (intent.component && intent.player)) && !intent.locked &&
        UIApplication.sharedApplication.protectedDataAvailable) {
        __weak LTPlaybackExit *weak = intent;
        audioHandoff = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"LarpTok.AudioHandoff"
            expirationHandler:^{
                if (weak && weak == pending) clearPending();
            }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (intent == pending) clearPending();
    });
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!currentExit(intent)) return;
        Class cls = NSClassFromString(@"TTKFeedPictureInPictureManager");
        if (!LTPlayerFlagOff(cls, @"isInPictureInPicture")) return;
        if (intent.component && (LTEnabled(@"player.autoPip") || LTEnabled(@"player.alwaysPip")) &&
            !intent.locked && UIApplication.sharedApplication.protectedDataAvailable && LTPlayerFlagOff(cls, @"isScreenLocked")) {
            intent.requestedPip = YES;
            if (LTStartPip(LTObject(cls, @"sharedInstance"), intent.component, intent.post)) {
                LTRecord(@"player.pipRequested", 1);
                // Some transitions never deliver either delegate callback.
                // Leave lock-only playback armed until the actual lock event.
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1250 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                    if (!intent.requestedPip || !currentExit(intent) || !intent.player ||
                        !LTPipIdleForAudio(cls, LTObject(cls, @"sharedInstance"), intent.component, intent.post)) return;
                    intent.requestedPip = NO;
                    startAudio(intent);
                });
                return;
            }
            intent.requestedPip = NO;
        }
        startAudio(intent);
    });
}

static void screenLocked(void) {
    // The static manager getter returns NO in the 48.3.0 binary. Observe the
    // component event and protected-data transition without querying private APIs.
    if (!pending || !LTEnabled(@"player.audioOnly")) return;
    pending.locked = YES;
    if (pending.inBackground) startAudio(pending);
}

static void observePipResult(Class component) {
    SEL started = NSSelectorFromString(@"pip_serviceDidStart:");
    Method success = LTMethod(component, started, "v24@0:8@16");
    if (success) {
        void (*original)(id, SEL, id) = (void *)method_getImplementation(success);
        class_replaceMethod(component, started, imp_implementationWithBlock(^(id owner, id service) {
            if (NSThread.isMainThread && pending.component == owner) {
                clearPending();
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
                if (!intent.requestedPip || !currentExit(intent)) return;
                intent.requestedPip = NO;
                LTRecord(@"player.pipFailed", 1);
                startAudio(intent);
            });
        }), method_getTypeEncoding(method));
    }
    LTAfter(NSStringFromClass(component), @"handleScreenLock", ^(id owner) {
        if (NSThread.isMainThread && LTPlaybackMatches(LTObject(owner, @"currentPlayingAweme"), pending.post))
            screenLocked();
    });
}

void LTInstallPictureInPicture(void) {
    audioHandoff = UIBackgroundTaskInvalid;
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
    for (NSString *name in @[UIApplicationWillEnterForegroundNotification, UIApplicationDidBecomeActiveNotification])
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) { clearPending(); finishAudio(NO); }];
    [center addObserverForName:UIApplicationProtectedDataWillBecomeUnavailable object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { screenLocked(); }];
    [center addObserverForName:UIApplicationProtectedDataDidBecomeAvailable object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            pending.locked = NO;
            LTPlaybackExit *intent = playing;
            if (!intent || LTEnabled(@"player.background")) return;
            // Unlock can precede foreground entry. Let the original player
            // reattach without pausing if the user goes straight back to it.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                if (intent == playing && !LTEnabled(@"player.background") &&
                    UIApplication.sharedApplication.protectedDataAvailable &&
                    UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) finishAudio(YES);
            });
        }];
    [center addObserverForName:AVAudioSessionInterruptionNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] != AVAudioSessionInterruptionTypeBegan) return;
            clearPending();
            finishAudio(YES);
        }];
    [center addObserverForName:AVAudioSessionRouteChangeNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue] != AVAudioSessionRouteChangeReasonOldDeviceUnavailable) return;
            clearPending();
            finishAudio(YES);
        }];
}
