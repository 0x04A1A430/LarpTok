#pragma once
#import "../ModelAccess.h"

static NSString *const LTChatKey = @"larptok.privacy.chatLock";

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

static inline BOOL LTChatGraceValid(NSNumber *left, NSTimeInterval now, NSInteger delay) {
    return left && (delay == 60 || delay == 300) && now >= left.doubleValue && now - left.doubleValue < delay;
}

static inline BOOL LTMaskChatPreview(Class cls, NSUserDefaults *prefs) {
    SEL sel = NSSelectorFromString(@"needShowContent");
    Method method = LTMethod(cls, sel, "B16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^_Bool(id notice) {
        NSDictionary *settings = [prefs dictionaryForKey:LTChatKey];
        if ([settings[@"enabled"] boolValue] && [settings[@"discreet"] boolValue] &&
            LTNeedsChatLock(settings, LTChatID(LTObject(notice, @"chatModel")))) return 0;
        return ((_Bool (*)(id,SEL))prior)(notice, sel);
    }), method_getTypeEncoding(method));
    return YES;
}
