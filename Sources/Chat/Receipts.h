#pragma once
#import "../Privacy/ChatAccess.h"
#include <math.h>

typedef enum {
    LTReadDefault, LTReadDefer, LTReadOnReply
} LTReadPolicy;

static inline NSString *LTReadKey(NSString *account) {
    if (![account isKindOfClass:NSString.class] || !account.length || [account isEqual:@"0"]) return nil;
    return [@"larptok.chat.receipts." stringByAppendingString:account];
}

static inline LTReadPolicy LTReadMode(NSDictionary *settings, NSString *chat) {
    id rules = settings[@"rules"];
    id value = chat.length && [rules isKindOfClass:NSDictionary.class] ? rules[chat] : nil;
    if (!value) value = settings[@"default"];
    if (![value isKindOfClass:NSNumber.class]) return LTReadDefault;
    NSInteger mode = [value integerValue];
    return mode == LTReadDefer || mode == LTReadOnReply ? mode : LTReadDefault;
}

static inline BOOL LTRecentOutgoing(id message, NSString *chat, NSTimeInterval now) {
    if (!chat.length || ![chat isEqual:LTObject(message, @"conversationID")] ||
        !LTFlag(message, @"sendFromMe") ||
        LTFlag(message, @"recalled")) return NO;
    SEL time = NSSelectorFromString(@"createTimeInterval");
    Method getter = LTMethod(object_getClass(message), time, "d16@0:8");
    if (!getter) return NO;
    double sent = ((double (*)(id, SEL))method_getImplementation(getter))(message, time);
    if (sent > 1e12) sent /= 1000;
    return isfinite(now) && isfinite(sent) && sent > 0 && sent <= now + 2 && sent >= now - 30;
}

static inline BOOL LTSuccessfulReply(id message, NSString *chat, NSTimeInterval now) {
    return LTRecentOutgoing(message, chat, now) && LTFlag(message, @"isSentSuccessfully");
}
