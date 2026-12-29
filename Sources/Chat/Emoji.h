#pragma once
#import "../ModelAccess.h"

// Cached messages can be rendered without calling the trait setter again.
static inline BOOL LTInstallEmojiLayout(Class utility, Class ui, NSUserDefaults *prefs) {
    Class owner = object_getClass(ui);
    SEL font = NSSelectorFromString(@"textFontForBigEmoji:");
    SEL bubble = NSSelectorFromString(@"shouldShowBigEmojisWithoutBubbleForMessage:");
    Method choose = LTMethod(owner, font, "@20@0:8B16");
    Method hide = LTMethod(owner, bubble, "B24@0:8@16");
    if (choose) {
        id (*originalFont)(id, SEL, _Bool) = (void *)method_getImplementation(choose);
        class_replaceMethod(owner, font, imp_implementationWithBlock(^id(id cls, _Bool large) {
            return originalFont(cls, font, large && ![prefs boolForKey:@"larptok.chat.smallEmoji"]);
        }), method_getTypeEncoding(choose));
        SEL direct = NSSelectorFromString(@"bigEmojiFont");
        Method getter = LTMethod(owner, direct, "@16@0:8");
        if (getter) {
            id (*original)(id, SEL) = (void *)method_getImplementation(getter);
            class_replaceMethod(owner, direct, imp_implementationWithBlock(^id(id cls) {
                if (![prefs boolForKey:@"larptok.chat.smallEmoji"]) return original(cls, direct);
                NSMutableDictionary *thread = NSThread.currentThread.threadDictionary;
                NSString *key = @"larptok.chat.resolvingEmojiFont";
                if (thread[key]) return original(cls, direct);
                thread[key] = @YES;
                @try {
                    return originalFont(cls, font, NO) ?: original(cls, direct);
                } @finally {
                    [thread removeObjectForKey:key];
                }
            }), method_getTypeEncoding(getter));
        }
    }
    if (hide) {
        _Bool (*originalBubble)(id, SEL, id) = (void *)method_getImplementation(hide);
        class_replaceMethod(owner, bubble, imp_implementationWithBlock(^_Bool(id cls, id message) {
            return ![prefs boolForKey:@"larptok.chat.smallEmoji"] && originalBubble(cls, bubble, message);
        }), method_getTypeEncoding(hide));
    }
    SEL read = NSSelectorFromString(@"awe_isBigEmojiCandidate:");
    Method candidate = LTMethod(object_getClass(utility), read, "@24@0:8@16");
    if (candidate) {
        id (*original)(id, SEL, id) = (void *)method_getImplementation(candidate);
        class_replaceMethod(object_getClass(utility), read, imp_implementationWithBlock(^id(id cls, id message) {
            id value = original(cls, read, message);
            if ([value isKindOfClass:NSNumber.class] && [value boolValue] &&
                [prefs boolForKey:@"larptok.chat.smallEmoji"]) return @NO;
            return value;
        }), method_getTypeEncoding(candidate));
    }
    return choose || hide || candidate;
}

static inline BOOL LTInstallEmojiTraits(Class utility, NSUserDefaults *prefs) {
    Class cls = object_getClass(utility);
    SEL sel = NSSelectorFromString(@"awe_setEmojiTraits:isBigEmojiCandidate:isPureSameSystemEmoji:isPureSameOfficialEmoji:");
    Method method = LTMethod(cls, sel, "v36@0:8@16B24B28B32");
    if (!method) return NO;
    void (*original)(id, SEL, id, _Bool, _Bool, _Bool) = (void *)method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id owner, id message, _Bool big, _Bool system, _Bool official) {
        if (big && [prefs boolForKey:@"larptok.chat.smallEmoji"]) big = 0;
        original(owner, sel, message, big, system, official);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
    return YES;
}
