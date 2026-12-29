#pragma once
#import "../ModelAccess.h"
#import <TargetConditionals.h>

typedef enum {
    LTTranslationHidden, LTTranslationBelowAvatar, LTTranslationAccessory, LTTranslationShortcut
} LTTranslationPlacement;

static inline LTTranslationPlacement LTTranslationPosition(BOOL eligible, BOOL editing,
                                                            BOOL belowAvatar, BOOL reserved) {
    if (!eligible || editing) return LTTranslationHidden;
    if (belowAvatar) return LTTranslationBelowAvatar;
    return reserved ? LTTranslationShortcut : LTTranslationAccessory;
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
    if (!model || LTFlag(model, @"isTranslateDNTMatched") || LTFlag(cell, @"isAnyPartTranslating") ||
        LTFlag(cell, @"shouldShowTranslateButton") || LTFlag(cell, @"shouldShowAudioTranslateButton") ||
        LTFlag(cell, @"shouldShowTranslateNewLineButton") || LTFlag(cell, @"shouldShowCommentTranslationLabel")) return nil;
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

static inline BOOL LTInstallTranslateButton(Class cls, NSUserDefaults *prefs, BOOL audio) {
    SEL sel = NSSelectorFromString(audio ? @"shouldShowAudioTranslateButton" : @"shouldShowTranslateButton");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method || !LTMethod(cls, NSSelectorFromString(@"didTapTranslateButton"), "v16@0:8")) return NO;
    IMP prior = method_getImplementation(method);
    static char checking;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id cell) {
        if (((_Bool(*)(id,SEL))prior)(cell, sel)) return 1;
        if (![prefs boolForKey:@"larptok.comments.translate"] || objc_getAssociatedObject(cell, &checking)) return 0;
        // All three layouts can ask about one another. Only consider native
        // visibility when checking the other buttons on this cell.
        objc_setAssociatedObject(cell, &checking, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { return LTNeedsTranslateButton(cell, audio); }
        @finally { objc_setAssociatedObject(cell, &checking, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }), method_getTypeEncoding(method));
    return YES;
}

#if TARGET_OS_IOS
extern BOOL LTInstallSystemCommentTranslation(Class cls);
#endif

static inline BOOL LTInstallCommentTranslation(Class cls, NSUserDefaults *prefs) {
    BOOL text = LTInstallTranslateButton(cls, prefs, NO);
    BOOL audio = LTInstallTranslateButton(cls, prefs, YES);
    BOOL system = NO;
#if TARGET_OS_IOS
    if (@available(iOS 17.4, *)) system = LTInstallSystemCommentTranslation(cls);
#endif
    return text || audio || system;
}
