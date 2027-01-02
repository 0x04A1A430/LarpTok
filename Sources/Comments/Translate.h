#pragma once
#import "../ModelAccess.h"
#import <TargetConditionals.h>

#include <math.h>

// TikTok's native comment translation control stays untouched. The probe only
// reports whether the class exposes the native visibility selectors.
static inline BOOL LTInstallCommentTranslation(Class cls, NSUserDefaults *prefs) {
    (void)prefs;
    if (!cls) return NO;
    if (!LTMethod(cls, NSSelectorFromString(@"didTapTranslateButton"), "v16@0:8")) return NO;
    return LTMethod(cls, NSSelectorFromString(@"shouldShowTranslateButton"), "B16@0:8") != NULL ||
           LTMethod(cls, NSSelectorFromString(@"shouldShowAudioTranslateButton"), "B16@0:8") != NULL ||
           LTMethod(cls, NSSelectorFromString(@"shouldShowTranslateNewLineButton"), "B16@0:8") != NULL;
}
