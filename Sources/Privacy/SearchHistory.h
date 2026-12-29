#pragma once
#import "../ModelAccess.h"

static NSString *const LTHistorySetting = @"larptok.privacy.historyAccount";

static inline NSString *LTHistoryAccount(id manager) {
    if (!LTMethod(object_getClass(manager), NSSelectorFromString(@"clearHistoryForHistoryKey:"), "v24@0:8@16")) return nil;
    id key = LTObject(manager, @"searchHistoryKey");
    id guest = LTObject(manager, @"p_searchHistoryKey");
    // TikTok falls back to one shared key when no account is active.
    if (![key isKindOfClass:NSString.class] || ![key length] ||
        ![guest isKindOfClass:NSString.class] || ![guest length] || [key isEqual:guest]) return nil;
    return [key copy];
}

static inline BOOL LTClearLocalHistory(id manager, NSUserDefaults *prefs) {
    id target = [prefs objectForKey:LTHistorySetting];
    if (![target isKindOfClass:NSString.class] || ![target length]) return NO;
    NSString *key = LTHistoryAccount(manager);
    if (![key isEqual:target]) return NO;
    // deleteAllSearchWord also requests remote deletion. Use the local storage operation only.
    SEL sel = NSSelectorFromString(@"clearHistoryForHistoryKey:");
    Method method = LTMethod(object_getClass(manager), sel, "v24@0:8@16");
    if (!method) return NO;
    ((void (*)(id,SEL,id))method_getImplementation(method))(manager, sel, key);
    return YES;
}
