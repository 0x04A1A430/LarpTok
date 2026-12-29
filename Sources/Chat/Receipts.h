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

static inline NSString *LTReplyIdentifier(id value) {
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 256 ||
        [value isEqual:@"0"]) return nil;
    return [value copy];
}

// Only retain the outgoing identifiers. A send acknowledgement may replace
// the provisional object or move it into a row containing multiple messages.
static inline id LTReplyInList(id list, NSString *identifier, NSString *client, NSString *chat) {
    SEL row = NSSelectorFromString(@"rowMessageRepresentingMessageID:");
    Method getter = LTMethod(object_getClass(list), row, "@24@0:8@16");
    if (!getter || !chat.length) return nil;
    for (NSString *key in @[identifier ?: @"", client ?: @""]) {
        if (!key.length) continue;
        id item = ((id (*)(id, SEL, id))method_getImplementation(getter))(list, row, key);
        SEL represented = NSSelectorFromString(@"representedMessageWithID:");
        Method child = LTMethod(object_getClass(item), represented, "@24@0:8@16");
        if (child) item = ((id (*)(id, SEL, id))method_getImplementation(child))(item, represented, key) ?: item;
        if (![chat isEqual:LTObject(item, @"conversationID")]) continue;
        NSString *currentClient = LTReplyIdentifier(LTObject(item, @"queryClientMessageID"));
        if (currentClient && client) {
            if ([client isEqual:currentClient]) return item;
        } else if ([identifier isEqual:LTReplyIdentifier(LTObject(item, @"messageID"))]) return item;
    }
    return nil;
}
