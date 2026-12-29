#pragma once
#import "../ModelAccess.h"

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
