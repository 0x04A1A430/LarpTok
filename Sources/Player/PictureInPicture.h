#pragma once
#import "../ModelAccess.h"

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
    if (!LTFlag(component, @"isPrepared") &&
        (!LTFlag(component, @"isCurrentStateCanPreparePictureInPicture") || !LTFlag(component, @"pipPrepare"))) return NO;
    return LTPlayerAction(manager, @"prepareAutoStart");
}

static inline BOOL LTStartPip(id manager, id component, id post) {
    return LTPipAllowed(component, post) && LTObject(manager, @"dataServiceDelegate") == component &&
        LTPlayerFlagOff(manager, @"isTrulyInPictureinPicture") &&
        LTFlag(component, @"isCurrentStateCanStartPictureInPicture") &&
        LTPlayerAction(manager, @"startPictureInPicture");
}

static inline BOOL LTBackgroundPlay(id player, id post) {
    return LTPlaybackMatches(LTObject(player, @"model"), post) && LTFlag(player, @"isBackgroundPlayEnabled") &&
        LTPlayerAction(player, @"playInBackground");
}

static inline BOOL LTScreenOffAudio(id manager, id player, id post) {
    return LTFlag(manager, @"isScreenLocked") && LTPlayerFlagOff(manager, @"isInPictureInPicture") &&
        LTBackgroundPlay(player, post);
}
