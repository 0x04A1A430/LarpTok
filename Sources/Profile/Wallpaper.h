#pragma once
#import "../ModelAccess.h"

// profileBgInAllowList is an experiment group. Leave its value and all
// publication decisions with TikTok and use the edit screen's own action.
static inline BOOL LTWallpaperEditorSupported(Class cls) {
    return LTMethod(cls, NSSelectorFromString(@"userID"), "@16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"profileBackgroundChangeButton"), "@16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"p_isProfileBackgroundChangeButtonSpinnerVisible"), "B16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"p_isSocialAvatarGenerationFailed"), "B16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"p_didTapProfileBackgroundChangeButton"), "v16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"p_runProfileBackgroundFlowWithBgInfo:sourceView:"), "v32@0:8@16@24");
}

static inline BOOL LTWallpaperOwner(id page, NSString *account, NSUserDefaults *prefs) {
    return [prefs boolForKey:@"larptok.profile.enableBackground"] &&
        [account isKindOfClass:NSString.class] && account.length && ![account isEqual:@"0"] &&
        [account isEqual:LTObject(page, @"userID")];
}

static inline BOOL LTStartWallpaperEditor(id page, NSString *account, NSUserDefaults *prefs) {
    if (!LTWallpaperOwner(page, account, prefs) || !LTWallpaperEditorSupported(object_getClass(page)) ||
        LTFlag(page, @"p_isProfileBackgroundChangeButtonSpinnerVisible") ||
        LTFlag(page, @"p_isSocialAvatarGenerationFailed")) return NO;
    SEL action = NSSelectorFromString(@"p_didTapProfileBackgroundChangeButton");
    Method handler = LTMethod(object_getClass(page), action, "v16@0:8");
    ((void (*)(id, SEL))method_getImplementation(handler))(page, action);
    return YES;
}
