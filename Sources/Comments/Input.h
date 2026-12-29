#pragma once
#import "../ModelAccess.h"
#import "../Runtime/Visibility.h"

// Keep the response and pagination cursor intact. These two getters return
// read-only arrays, unlike the mutable list used by the reply loader.
static inline BOOL LTFilterTakoReplies(Class owner, NSString *getter, Class model, Class helper,
                                       NSUserDefaults *prefs) {
    SEL read = NSSelectorFromString(getter);
    SEL check = NSSelectorFromString(@"isTakoGeneratedComment:");
    Method source = LTMethod(owner, read, "@16@0:8");
    Method predicate = LTMethod(object_getClass(helper), check, "B24@0:8@16");
    if (!source || !predicate || !model) return NO;
    id (*original)(id, SEL) = (void *)method_getImplementation(source);
    _Bool (*generated)(id, SEL, id) = (void *)method_getImplementation(predicate);
    class_replaceMethod(owner, read, imp_implementationWithBlock(^id(id object) {
        NSArray *items = original(object, read);
        if (![items isKindOfClass:NSArray.class] || !items.count || ![prefs boolForKey:@"larptok.comments.hideAI"])
            return items;
        NSMutableIndexSet *hidden = nil;
        NSUInteger index = 0;
        for (id item in items) {
            if ([item isKindOfClass:model] && generated(helper, check, item)) {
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

// Only affect the editor. Zero and sentinel values belong to the native configuration.
static inline BOOL LTLongCommentLimit(Class cls, NSString *getter, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "Q16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^NSUInteger(id owner) {
        NSUInteger limit = ((NSUInteger(*)(id,SEL))prior)(owner, sel);
        if (!limit || limit >= 2200 || ![prefs boolForKey:@"larptok.comments.longInput"]) return limit;
        return 2200;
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
