#pragma once
#import "../ModelAccess.h"
#import "../Runtime/Visibility.h"

static inline BOOL LTGeneratedComment(id item, Class helper, Method predicate) {
    if (predicate && ((_Bool (*)(id, SEL, id))method_getImplementation(predicate))(
            helper, NSSelectorFromString(@"isTakoGeneratedComment:"), item)) return YES;
    // The gate can be unavailable before the comment plugin has loaded.
    // Never use replyToTako, which also marks people's replies.
    SEL flag = NSSelectorFromString(@"isTakoGenerated");
    Method getter = LTMethod(object_getClass(item), flag, "q16@0:8");
    return getter && ((NSInteger (*)(id, SEL))method_getImplementation(getter))(item, flag) == 1;
}

// Leave mutable pagination lists intact. Filter only read-only response snapshots.
static inline BOOL LTFilterTakoReplies(Class owner, NSString *getter, Class model, Class helper,
                                       NSUserDefaults *prefs) {
    SEL read = NSSelectorFromString(getter);
    SEL check = NSSelectorFromString(@"isTakoGeneratedComment:");
    Method source = LTMethod(owner, read, "@16@0:8");
    Method predicate = LTMethod(object_getClass(helper), check, "B24@0:8@16");
    if (!source || !model || (!predicate && !LTMethod(model, NSSelectorFromString(@"isTakoGenerated"), "q16@0:8"))) return NO;
    id (*original)(id, SEL) = (void *)method_getImplementation(source);
    class_replaceMethod(owner, read, imp_implementationWithBlock(^id(id object) {
        NSArray *items = original(object, read);
        if (![items isKindOfClass:NSArray.class] || !items.count || ![prefs boolForKey:@"larptok.comments.hideAI"])
            return items;
        NSMutableIndexSet *hidden = nil;
        NSUInteger index = 0;
        for (id item in items) {
            if ([item isKindOfClass:model] && LTGeneratedComment(item, helper, predicate)) {
                if (!hidden) hidden = [NSMutableIndexSet indexSet];
                [hidden addIndex:index];
            }
            ++index;
        }
        if (!hidden) return items;
        NSMutableArray *visible = items.mutableCopy;
        [visible removeObjectsAtIndexes:hidden];
        return visible.copy;
    }), method_getTypeEncoding(source));
    return YES;
}

static inline BOOL LTConfigureLongEditor(Class cls, NSUserDefaults *prefs) {
    BOOL hint = LTOverrideFlag(cls, @"shouldShowTextExceedLimitHint", @"comments.longInput", YES, prefs);
    BOOL lines = LTOverrideFlag(cls, @"showTwoLinesAsKeyBoardRaised", @"comments.longInput", YES, prefs);
    return hint && lines;
}

// The Swift input model uses Int. The two Objective-C configuration getters
// use NSUInteger. Preserve native zero, negative and unlimited values.
static inline NSInteger LTCommentCount(NSInteger limit, NSUserDefaults *prefs) {
    return limit > 0 && limit < 2200 && [prefs boolForKey:@"larptok.comments.longInput"] ? 2200 : limit;
}

static inline BOOL LTLongCommentLimit(Class cls, NSString *getter, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "q16@0:8");
    if (method) {
        NSInteger (*original)(id, SEL) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^NSInteger(id owner) {
            return LTCommentCount(original(owner, sel), prefs);
        }), method_getTypeEncoding(method));
        return YES;
    }
    method = LTMethod(cls, sel, "Q16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^NSUInteger(id owner) {
        NSUInteger limit = ((NSUInteger(*)(id,SEL))prior)(owner, sel);
        return limit >= 2200 ? limit : (NSUInteger)LTCommentCount((NSInteger)limit, prefs);
    }), method_getTypeEncoding(method));
    return YES;
}

static inline BOOL LTReplyButton(Class cls, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(@"hasCommentPanelBtn");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id owner) {
        return [prefs boolForKey:@"larptok.comments.replyPost"] ||
            [prefs boolForKey:@"larptok.comments.replyStory"] ||
            ((_Bool(*)(id,SEL))prior)(owner, sel);
    }), method_getTypeEncoding(method));
    return YES;
}
