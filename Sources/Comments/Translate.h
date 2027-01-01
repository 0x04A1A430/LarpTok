#pragma once
#import "../ModelAccess.h"
#import <TargetConditionals.h>

#include <math.h>

enum { LTTranslationWidth = 18, LTTranslationHeight = 18, LTTranslationGap = 4 };

// Never shift to a different line or squeeze into the Reply hit target.
static inline double LTTranslationOrigin(double replyLeft, double replyRight, double left, double right, BOOL rtl) {
    if (!isfinite(replyLeft) || !isfinite(replyRight) || !isfinite(left) || !isfinite(right) ||
        replyRight <= replyLeft) return NAN;
    double x = rtl ? replyLeft - LTTranslationWidth - LTTranslationGap : replyRight + LTTranslationGap;
    return x >= left && x + LTTranslationWidth <= right ? x : NAN;
}

static inline BOOL LTNativeTranslationAvailable(id cell) {
    id model = LTObject(cell, @"commentModel");
    if (!model || LTFlag(model, @"isTranslateDNTMatched") || LTFlag(cell, @"isAnyPartTranslating") ||
        !LTMethod(object_getClass(cell), NSSelectorFromString(@"didTapTranslateButton"), "v16@0:8")) return NO;
    return LTFlag(cell, @"shouldShowTranslateButton") || LTFlag(cell, @"shouldShowAudioTranslateButton") ||
        LTFlag(cell, @"shouldShowTranslateNewLineButton");
}

// Other actions can have the same localized title. Only change our instance.
static inline NSArray *LTTranslationActions(NSArray *current, id action, BOOL enabled) {
    if (!action) return current;
    NSUInteger index = current ? [current indexOfObjectIdenticalTo:action] : NSNotFound;
    if (enabled) return index == NSNotFound ? [(current ?: @[]) arrayByAddingObject:action] : current;
    if (index == NSNotFound) return current;
    NSMutableArray *kept = current.mutableCopy;
    [kept removeObjectAtIndex:index];
    return kept.count ? kept.copy : nil;
}

static inline NSString *LTCommentTranslationSource(id cell) {
    id model = LTObject(cell, @"commentModel");
    if (!model || LTFlag(model, @"isTranslateDNTMatched") || LTFlag(cell, @"isAnyPartTranslating")) return nil;
    NSString *text = LTObject(model, @"content");
    if (![text isKindOfClass:NSString.class] || ![text stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet].length) {
        if (!LTFlag(cell, @"shouldShowAudioASRView") || LTFlag(cell, @"shouldShowASRLoadingView")) return nil;
        text = LTObject(LTObject(model, @"audioModel"), @"asrText");
    }
    if (![text isKindOfClass:NSString.class] ||
        [text rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound) return nil;
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static inline BOOL LTNeedsTranslateButton(id cell, BOOL audio) {
    id model = LTObject(cell, @"commentModel");
    if (!model || LTFlag(model, @"isTranslateDNTMatched") || LTFlag(cell, @"isAnyPartTranslating") ||
        LTFlag(cell, @"shouldShowTranslateNewLineButton")) return NO;
    BOOL text = LTFlag(model, @"isTranslatable") && LTFlag(cell, @"commentTextTranslatable");
    if (!audio) return text && !LTFlag(cell, @"shouldShowAudioTranslateButton");
    // TikTok 48.3.0 spells its transcript eligibility selector "Translatbale".
    if (text || !LTFlag(cell, @"commentASRTranslatbale") || !LTFlag(cell, @"shouldShowAudioASRView") ||
        LTFlag(cell, @"shouldShowASRLoadingView") || LTFlag(cell, @"shouldShowTranslateButton")) return NO;
    NSString *transcript = LTObject(LTObject(model, @"audioModel"), @"asrText");
    return [transcript isKindOfClass:NSString.class] &&
        [transcript stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
}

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
