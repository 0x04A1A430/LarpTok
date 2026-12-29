#pragma once
#import "../ModelAccess.h"

// Unsupported selectors must not be interpreted as a negative restriction.
static inline BOOL LTPlayerFlagOff(id target, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method getter = LTMethod(object_getClass(target), sel, "B16@0:8");
    return getter && !((_Bool(*)(id,SEL))method_getImplementation(getter))(target, sel);
}

static inline BOOL LTPlayerAction(id target, NSString *name) {
    SEL action = NSSelectorFromString(name);
    Method method = LTMethod(object_getClass(target), action, "v16@0:8");
    if (!method) return NO;
    ((void(*)(id, SEL))method_getImplementation(method))(target, action);
    return YES;
}

static inline BOOL LTPipAllowed(id component, id post) {
    return post && LTObject(component, @"currentPlayingAweme") == post &&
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
    return post && LTObject(player, @"model") == post && LTFlag(player, @"isBackgroundPlayEnabled") &&
        LTPlayerAction(player, @"playInBackground");
}

static inline BOOL LTScreenOffAudio(id manager, id player, id post) {
    return LTFlag(manager, @"isScreenLocked") && LTPlayerFlagOff(manager, @"isInPictureInPicture") &&
        LTBackgroundPlay(player, post);
}
