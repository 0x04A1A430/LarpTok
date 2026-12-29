#pragma once
#import "../ModelAccess.h"
#import "../Feed/UploadDate.h"

static inline id LTActivityLabel(id model, id original, NSUserDefaults *prefs) {
    if (![prefs boolForKey:@"larptok.chat.fullLastSeen"] || [prefs boolForKey:@"larptok.chat.status"] ||
        ![original isKindOfClass:NSString.class] || ![original length] || !LTFlag(model, @"hasStatus") ||
        !LTMethod(object_getClass(model), NSSelectorFromString(@"isOnline"), "B16@0:8") ||
        LTFlag(model, @"isOnline")) return original;
    NSDate *time = LTObject(model, @"activeTime");
    if (![time isKindOfClass:NSDate.class] || !(time.timeIntervalSince1970 >= 1e9 && time.timeIntervalSinceNow <= 0))
        return original;
    return LTUploadLabel(time, NO) ?: original;
}

static inline BOOL LTInstallActivityLabelsForClass(Class cls, NSUserDefaults *prefs) {
    SEL plain = NSSelectorFromString(@"activeTimeString");
    SEL timed = NSSelectorFromString(@"activeTimeStringForChatWithLastestMessageTimestamp:");
    Method base = LTMethod(cls, plain, "@16@0:8");
    Method chat = LTMethod(cls, timed, "@24@0:8d16");
    if (base) {
        IMP previous = method_getImplementation(base);
        class_replaceMethod(cls, plain, imp_implementationWithBlock(^id(id model) {
            id original = ((id (*)(id, SEL))previous)(model, plain);
            return LTActivityLabel(model, original, prefs);
        }), method_getTypeEncoding(base));
    }
    if (chat) {
        IMP previous = method_getImplementation(chat);
        class_replaceMethod(cls, timed, imp_implementationWithBlock(^id(id model, double timestamp) {
            id original = ((id (*)(id, SEL, double))previous)(model, timed, timestamp);
            return LTActivityLabel(model, original, prefs);
        }), method_getTypeEncoding(chat));
    }
    return base || chat;
}
