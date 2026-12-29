#pragma once
#import "../ModelAccess.h"

static inline BOOL LTNeedsTranslateButton(id cell) {
    id model = LTObject(cell, @"commentModel");
    if (!model || !LTFlag(model, @"isTranslatable") || LTFlag(model, @"isTranslateDNTMatched")) return NO;
    // Keep the native new-line layout and in-flight translation state intact.
    if (!LTFlag(cell, @"commentTextTranslatable") || LTFlag(cell, @"isAnyPartTranslating")) return NO;
    return !LTFlag(cell, @"shouldShowTranslateNewLineButton");
}

static inline BOOL LTInstallCommentTranslation(Class cls, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(@"shouldShowTranslateButton");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method || !LTMethod(cls, NSSelectorFromString(@"didTapTranslateButton"), "v16@0:8")) return NO;
    IMP prior = method_getImplementation(method);
    static char checking;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id cell) {
        if (((_Bool(*)(id,SEL))prior)(cell, sel)) return 1;
        if (![prefs boolForKey:@"larptok.comments.translate"] || objc_getAssociatedObject(cell, &checking)) return 0;
        // The secondary layout can ask whether the primary button is visible.
        objc_setAssociatedObject(cell, &checking, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        BOOL show = LTNeedsTranslateButton(cell);
        objc_setAssociatedObject(cell, &checking, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return show;
    }), method_getTypeEncoding(method));
    return YES;
}
