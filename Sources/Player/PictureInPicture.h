#pragma once
#import "../ModelAccess.h"

void LTPlaybackDisplayChanged(id player);

// Different feed services can hold separate models for the same post.
static inline BOOL LTPlaybackMatches(id candidate, id post) {
    if (!candidate || !post) return NO;
    if (candidate == post) return YES;
    id identifier = LTObject(post, @"itemID");
    return [identifier isKindOfClass:NSString.class] && [identifier length] &&
        ![identifier isEqual:@"0"] && [identifier isEqual:LTObject(candidate, @"itemID")];
}

// Unsupported selectors must not be interpreted as a negative restriction.
static inline BOOL LTPlayerFlagOff(id target, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method getter = LTMethod(object_getClass(target), sel, "B16@0:8");
    return getter && !((_Bool(*)(id,SEL))method_getImplementation(getter))(target, sel);
}

static inline BOOL LTShouldArmPip(id managerClass, id component, BOOL automatic, BOOL keep) {
    if (!component || !LTFlag(managerClass, @"isPipSystemVersionSupported") ||
        !LTPlayerFlagOff(managerClass, @"isScreenLocked")) return NO;
    return automatic || (keep && (LTFlag(component, @"p_isPipEffectivelyOpen") ||
        LTFlag(managerClass, @"ttkFeedPictureInPictureSettings")));
}

static inline BOOL LTPlayerAction(id target, NSString *name) {
    SEL action = NSSelectorFromString(name);
    Method method = LTMethod(object_getClass(target), action, "v16@0:8");
    if (!method) return NO;
    ((void(*)(id, SEL))method_getImplementation(method))(target, action);
    return YES;
}

static inline BOOL LTPipAllowed(id component, id post) {
    return LTPlaybackMatches(LTObject(component, @"currentPlayingAweme"), post) &&
        LTFlag(component, @"isPictureInPictureSupportedPage") &&
        LTFlag(component, @"isSupportPip") && LTPlayerFlagOff(component, @"isBanPictureinPictureInCases") &&
        LTPlayerFlagOff(component, @"isShortDramaPictureInPicturePage") && LTPlayerFlagOff(component, @"isInsideRecorder");
}

static inline BOOL LTPreparePip(id manager, id component, id post) {
    if (!LTPipAllowed(component, post) || LTObject(manager, @"dataServiceDelegate") != component) return NO;
    if (!LTFlag(component, @"isPrepared")) {
        if (!LTFlag(component, @"isCurrentStateCanPreparePictureInPicture") || !LTFlag(component, @"pipPrepare")) return NO;
        // pipPrepare can synchronously switch the current post or the delegate.
        if (!LTPipAllowed(component, post) || LTObject(manager, @"dataServiceDelegate") != component) return NO;
    }
    return LTPlayerAction(manager, @"prepareAutoStart");
}

static inline BOOL LTStartPip(id manager, id component, id post) {
    return LTPipAllowed(component, post) && LTObject(manager, @"dataServiceDelegate") == component &&
        LTPlayerFlagOff(manager, @"isTrulyInPictureinPicture") &&
        LTFlag(component, @"isCurrentStateCanStartPictureInPicture") &&
        LTPlayerAction(manager, @"startPictureInPicture");
}

static inline BOOL LTPipInactive(id managerClass, id manager) {
    // The class and instance can disagree while a PiP transition is in flight.
    return LTPlayerFlagOff(managerClass, @"isInPictureInPicture") &&
        LTPlayerFlagOff(manager, @"isTrulyInPictureinPicture");
}

static inline BOOL LTPipIdleForAudio(id managerClass, id manager, id component, id post) {
    return component && LTObject(manager, @"dataServiceDelegate") == component &&
        LTPlaybackMatches(LTObject(component, @"currentPlayingAweme"), post) &&
        LTPipInactive(managerClass, manager);
}

static inline BOOL LTWantsBackgroundAudio(BOOL background, BOOL locked, BOOL pip, BOOL appLock) {
    return background && !locked && !pip && !appLock;
}

static inline BOOL LTCanContinueAudio(id player, id post) {
    return LTPlaybackMatches(LTObject(player, @"model"), post) &&
        LTPlayerFlagOff(player, @"pauseBySingleClick") && LTPlayerFlagOff(player, @"pauseByEarPhone") &&
        LTMethod(object_getClass(player), NSSelectorFromString(@"playInForeground"), "v16@0:8") &&
        LTMethod(object_getClass(player), NSSelectorFromString(@"isPlaying"), "B16@0:8") &&
        LTMethod(object_getClass(player), NSSelectorFromString(@"pause"), "B16@0:8") &&
        LTMethod(object_getClass(player), NSSelectorFromString(@"play"), "B16@0:8");
}

static inline BOOL LTRestoreVideo(id player, id post) {
    return LTPlaybackMatches(LTObject(player, @"model"), post) && LTPlayerAction(player, @"playInForeground");
}

static inline BOOL LTEndBackgroundAudio(id player, id post, BOOL stop) {
    if (!LTPlaybackMatches(LTObject(player, @"model"), post)) return NO;
    BOOL paused = !stop || !LTFlag(player, @"isPlaying") || LTFlag(player, @"pause");
    // Pausing may synchronously advance the feed and recycle the player.
    return LTRestoreVideo(player, post) && paused;
}

static inline BOOL LTBackgroundPlay(id player, id post) {
    // In 48.3.0 playInBackground detaches the video layer. It does not resume
    // a player that TikTok paused while resigning active.
    if (!LTCanContinueAudio(player, post) || !LTPlayerAction(player, @"playInBackground")) return NO;
    if (LTCanContinueAudio(player, post) && (LTFlag(player, @"isPlaying") ||
        (LTFlag(player, @"play") && LTCanContinueAudio(player, post)))) return YES;
    LTRestoreVideo(player, post);
    return NO;
}
