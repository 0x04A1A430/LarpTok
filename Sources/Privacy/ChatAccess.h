#pragma once
#import "../ModelAccess.h"

static NSString *const LTChatKey = @"larptok.privacy.chatLock";

static inline NSString *LTChatAccount(void) {
    id user = LTObject(NSClassFromString(@"AWEUser"), @"currentUser");
    id uid = LTObject(user, @"userID");
    return [uid isKindOfClass:NSString.class] && [uid length] && ![uid isEqual:@"0"] ? [uid copy] : nil;
}

static inline NSArray *LTChatSessionKey(NSString *account, NSString *chat) {
    return account.length && chat.length ? @[account, chat] : nil;
}

static inline BOOL LTChatSessionMatches(NSString *account, NSString *chat, NSString *current, NSString *visible) {
    return account.length && chat.length && [account isEqual:current] && [chat isEqual:visible];
}

static inline NSString *LTChatID(id model) {
    id value = LTObject(LTObject(model, @"conversation"), @"conversationID");
    return [value isKindOfClass:NSString.class] && [value length] && [value length] <= 256 ? [value copy] : nil;
}

static inline NSArray *LTSelectedChats(NSDictionary *settings) {
    id list = settings[@"entries"];
    return [list isKindOfClass:NSArray.class] ? list : @[];
}

static inline BOOL LTNeedsChatLock(NSDictionary *settings, NSString *chat) {
    if (![settings[@"enabled"] boolValue]) return NO;
    // Until the controller resolves its identity, never expose a protected chat.
    if (!chat.length || ![settings[@"selected"] boolValue]) return YES;
    return [LTSelectedChats(settings) containsObject:chat];
}

static inline NSInteger LTChatDelay(NSDictionary *settings) {
    NSInteger delay = [settings[@"delay"] integerValue];
    return delay == 60 || delay == 300 ? delay : 0;
}

// Local schedules can identify the conversation directly or in a nested payload.
// A thread name alone is not proof of a chat (TikTok groups other alerts too).
static inline BOOL LTMaskLocalChat(NSDictionary *settings, NSDictionary *info, NSString *thread) {
    if (![settings[@"enabled"] boolValue] || ![settings[@"discreet"] boolValue]) return NO;
    if ([settings[@"selected"] boolValue] && thread.length && LTNeedsChatLock(settings, thread)) return YES;
    if (![info isKindOfClass:NSDictionary.class]) return NO;
    for (id part in @[info, info[@"data"] ?: NSNull.null, info[@"extra"] ?: NSNull.null]) {
        if (![part isKindOfClass:NSDictionary.class]) continue;
        for (NSString *key in @[@"conversation_id", @"conversationID", @"conversationId"]) {
            id value = part[key];
            if (!value) continue;
            if ([value isKindOfClass:NSNumber.class]) value = [value stringValue];
            if (![value isKindOfClass:NSString.class] || LTNeedsChatLock(settings, value)) return YES;
        }
    }
    return NO;
}

static inline BOOL LTChatGraceValid(NSNumber *left, NSTimeInterval now, NSInteger delay) {
    return left && (delay == 60 || delay == 300) && now >= left.doubleValue && now - left.doubleValue < delay;
}

static inline BOOL LTMaskChatNotice(NSDictionary *settings, id notice) {
    if (![settings[@"enabled"] boolValue] || ![settings[@"discreet"] boolValue]) return NO;
    if (LTNeedsChatLock(settings, LTChatID(LTObject(notice, @"chatModel")))) return YES;
    // A grouped banner may include a protected chat other than the first one.
    for (NSString *name in @[@"polymericCids", @"reshowCids"]) {
        id ids = LTObject(notice, name);
        if (!ids) continue;
        if (![ids isKindOfClass:NSSet.class]) return YES;
        for (id chat in ids)
            if (![chat isKindOfClass:NSString.class] || LTNeedsChatLock(settings, chat)) return YES;
    }
    return NO;
}

static inline BOOL LTMaskChatText(Class cls, NSUserDefaults *prefs) {
    BOOL installed = NO;
    for (NSString *name in @[@"displayText", @"displayTextWithEmojiIDToken",
                             @"innerAppPushDisplayText", @"innerAppPushDisplayTextWithEmojiIDToken",
                             @"innerPushDistinguishPreviewText"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = LTMethod(cls, sel, "@16@0:8");
        if (!method) continue;
        id (*original)(id, SEL) = (void *)method_getImplementation(method);
        BOOL custom = [name isEqual:@"innerPushDistinguishPreviewText"];
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^id(id model) {
            NSDictionary *settings = [prefs dictionaryForKey:LTChatKey];
            if ([settings[@"discreet"] boolValue] && LTNeedsChatLock(settings, LTChatID(model))) {
                // Custom previews have no guaranteed string type. Suppress the
                // optional payload instead of returning a mismatched object.
                if (custom) return nil;
                return [[prefs stringForKey:@"larptok.selected_language"] isEqual:@"en"] ? @"New message" : @"Новое сообщение";
            }
            return original(model, sel);
        }), method_getTypeEncoding(method));
        installed = YES;
    }
    SEL custom = NSSelectorFromString(@"shouldShowCustomPushPreviewText");
    Method flag = LTMethod(cls, custom, "B16@0:8");
    if (flag) {
        _Bool (*original)(id, SEL) = (void *)method_getImplementation(flag);
        class_replaceMethod(cls, custom, imp_implementationWithBlock(^_Bool(id model) {
            NSDictionary *settings = [prefs dictionaryForKey:LTChatKey];
            if ([settings[@"discreet"] boolValue] && LTNeedsChatLock(settings, LTChatID(model))) return 0;
            return original(model, custom);
        }), method_getTypeEncoding(flag));
    }
    return installed;
}

static inline BOOL LTMaskChatPreview(Class cls, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(@"needShowContent");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id notice) {
        NSDictionary *settings = [prefs dictionaryForKey:LTChatKey];
        if (LTMaskChatNotice(settings, notice)) return 0;
        return ((_Bool (*)(id,SEL))prior)(notice, sel);
    }), method_getTypeEncoding(method));
    return YES;
}
