#pragma once
#import "StreakWindow.h"

static inline NSString *LTStreakMessage(id raw) {
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *text = LTStreakText(raw);
    if (!text.length || text.length > 120 || [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].length)
        return nil;
    return text;
}

static inline NSString *LTStreakRulesKey(NSString *account) {
    return [@"larptok.streak.auto." stringByAppendingString:account];
}

static inline NSDictionary *LTStreakRule(NSUserDefaults *prefs, NSString *account, NSString *chat, NSString *peer) {
    if (!account.length || !chat.length || !peer.length || [peer isEqual:account]) return nil;
    NSDictionary *rule = [prefs dictionaryForKey:LTStreakRulesKey(account)][chat];
    return [rule isKindOfClass:NSDictionary.class] && [peer isEqual:rule[@"peer"]] &&
           LTStreakMessage(rule[@"text"]) ? rule : nil;
}

static inline BOOL LTSetStreakRule(NSUserDefaults *prefs, NSString *account, NSString *chat, NSString *peer, NSString *text) {
    if (!account.length || !chat.length || !peer.length || [peer isEqual:account] ||
        LTNeedsChatLock([prefs dictionaryForKey:LTChatKey], chat)) return NO;
    NSString *key = LTStreakRulesKey(account);
    NSMutableDictionary *rules = [[prefs dictionaryForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (text) {
        NSString *message = LTStreakMessage(text);
        if (!message) return NO;
        rules[chat] = @{@"peer": peer, @"text": message};
    } else {
        [rules removeObjectForKey:chat];
    }
    [prefs setObject:rules forKey:key];
    return YES;
}

// A manual message sent earlier in the current day window already counts. Auto-renew
// starts as soon as the new window opens (end - interval), not when TikTok later shows
// its reminder banner, so a late reminder cannot miss the deadline.
static inline BOOL LTStreakNeedsMessage(id model, NSString *chat, NSTimeInterval now, NSTimeInterval end) {
    if (!chat.length || ![chat isEqual:LTObject(model, @"conversationID")] ||
        !LTFlag(model, @"validityPeriod") || !(end > now) ||
        LTStreakTime(model, @"endAtTime") != end) return NO;
    for (NSString *key in @[@"isEmptyModel", @"isFakeModel"])
        if (!LTMethod(object_getClass(model), NSSelectorFromString(key), "B16@0:8")) return NO;
    SEL interval = NSSelectorFromString(@"intervalSecondOfOneDay");
    Method getter = LTMethod(object_getClass(model), interval, "q16@0:8");
    if (!getter) return NO;
    NSInteger day = ((NSInteger (*)(id, SEL))method_getImplementation(getter))(model, interval);
    NSTimeInterval mine = LTStreakTime(model, @"selfTimestamp");
    return day >= 82800 && day <= 90000 && end - day <= now && mine > 0 && mine < end - day;
}

static inline NSString *LTStreakSendLedgerKey(NSString *account) {
    return [@"larptok.streak.attempts." stringByAppendingString:(account ?: @"")];
}

static inline BOOL LTStreakSendClaimed(NSUserDefaults *prefs, NSString *account, NSString *chat, NSTimeInterval end) {
    if (!prefs || !account.length || !chat.length || !(end > 0)) return NO;
    NSDictionary *record = [prefs dictionaryForKey:LTStreakSendLedgerKey(account)][chat];
    return [record isKindOfClass:NSDictionary.class] && [record[@"end"] doubleValue] == end;
}

// Main queue only. Claim before sending to survive synchronous callbacks and app
// restarts. A chat gets one send per streak end; re-entry and retries never resend.
static inline BOOL LTClaimStreakSend(NSUserDefaults *prefs, NSString *account, NSString *chat, NSString *peer,
                                    NSString *text, NSTimeInterval now, NSTimeInterval end) {
    if (![prefs boolForKey:@"larptok.chat.streakAuto"] || !(end > now && end <= now + 86400) ||
        LTNeedsChatLock([prefs dictionaryForKey:LTChatKey], chat) ||
        ![text isEqual:LTStreakRule(prefs, account, chat, peer)[@"text"]]) return NO;
    NSString *key = LTStreakSendLedgerKey(account);
    NSDictionary *prior = [prefs dictionaryForKey:key];
    NSMutableDictionary *live = [NSMutableDictionary dictionary];
    for (NSString *identifier in prior) {
        NSDictionary *record = prior[identifier];
        NSTimeInterval until = [record isKindOfClass:NSDictionary.class] ? [record[@"end"] doubleValue] : 0;
        if (identifier.length && until > now && until <= now + 86400) live[identifier] = record;
    }
    NSDictionary *record = [live[chat] isKindOfClass:NSDictionary.class] ? live[chat] : nil;
    if (record && [record[@"end"] doubleValue] == end) return NO;
    live[chat] = @{@"end": @(end), @"at": @(now)};
    [prefs setObject:live forKey:key];
    return YES;
}

// Undo a claim when the send itself failed, so the next foreground pass can retry.
static inline void LTReleaseStreakSendClaim(NSUserDefaults *prefs, NSString *account, NSString *chat, NSTimeInterval end) {
    if (!prefs || !account.length || !chat.length || !(end > 0)) return;
    NSString *key = LTStreakSendLedgerKey(account);
    NSDictionary *prior = [prefs dictionaryForKey:key];
    NSDictionary *record = prior[chat];
    if (![record isKindOfClass:NSDictionary.class] || [record[@"end"] doubleValue] != end) return;
    NSMutableDictionary *live = [prior mutableCopy];
    [live removeObjectForKey:chat];
    [prefs setObject:live forKey:key];
}
