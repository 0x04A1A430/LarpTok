#pragma once
#import "../ModelAccess.h"
#import "../Privacy/ChatAccess.h"
#import "../Runtime/Visibility.h"
#include <math.h>

static inline NSString *LTStreakAccount(void) {
    return LTChatAccount();
}

static inline BOOL LTEnableStreakUI(Class config, NSUserDefaults *prefs) {
    // Keep enableStreakFromServer untouched. Only existing conversations
    // with an actual streak model are considered for local reminders.
    BOOL enabled = LTOverrideFlag(config, @"enableStreak", @"chat.showStreak", YES, prefs);
    for (NSString *flag in @[@"enableStreakInlineMessage", @"enableStreakUnlockAnimation"])
        LTOverrideFlag(config, flag, @"chat.showStreak", YES, prefs);
    return enabled;
}

static inline NSString *LTStreakText(NSString *text) {
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static inline NSArray *LTStreakRows(NSDictionary *entries, NSDictionary *locks, NSTimeInterval now,
                                    NSTimeInterval limit, NSArray *previous, BOOL includeUpcoming) {
    NSSet *hidden = nil;
    if ([locks[@"enabled"] boolValue]) {
        if (![locks[@"selected"] boolValue]) return @[];
        hidden = [NSSet setWithArray:LTSelectedChats(locks)];
    }
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *chat in entries) {
        NSDictionary *entry = entries[chat];
        NSTimeInterval left = [entry[@"end"] doubleValue] - now;
        if (left > 0 && left <= limit && (includeUpcoming || [entry[@"start"] doubleValue] <= now) &&
            chat.length && ![hidden containsObject:chat]) [result addObject:entry];
    }
    if (previous && result.count == previous.count) {
        BOOL same = YES;
        for (NSDictionary *row in previous) {
            NSString *chat = row[@"chat"];
            NSTimeInterval left = [row[@"end"] doubleValue] - now;
            if (!chat.length || entries[chat] != row || !(left > 0 && left <= limit) ||
                (!includeUpcoming && [row[@"start"] doubleValue] > now) || [hidden containsObject:chat]) {
                same = NO;
                break;
            }
        }
        if (same) return previous;
    }
    return [result sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"end" ascending:YES],
        [NSSortDescriptor sortDescriptorWithKey:@"chat" ascending:YES]]];
}

static inline NSArray *LTRefreshStreaks(NSDictionary *entries, NSDictionary *locks, NSTimeInterval now,
                                        NSTimeInterval limit, NSArray *previous) {
    return LTStreakRows(entries, locks, now, limit, previous, NO);
}

static inline NSArray *LTActiveStreaks(NSDictionary *entries, NSDictionary *locks, NSTimeInterval now, NSTimeInterval limit) {
    return LTRefreshStreaks(entries, locks, now, limit, nil);
}

static inline NSArray *LTCurrentStreakRows(NSArray *requested, NSArray *current) {
    NSMutableDictionary *byChat = [NSMutableDictionary dictionaryWithCapacity:current.count];
    for (NSDictionary *row in current) if (row[@"chat"]) byChat[row[@"chat"]] = row;
    NSMutableArray *live = [NSMutableArray array];
    for (NSDictionary *row in requested)
        if (row[@"chat"] && [byChat[row[@"chat"]] isEqual:row]) [live addObject:row];
    return live;
}

static inline NSTimeInterval LTStreakTime(id model, NSString *field) {
    SEL sel = NSSelectorFromString(field);
    Method method = LTMethod(object_getClass(model), sel, "q16@0:8");
    if (!method) return 0;
    NSInteger raw = ((NSInteger (*)(id, SEL))method_getImplementation(method))(model, sel);
    double seconds = raw >= 1000000000000LL ? raw / 1000.0 : (double)raw;
    return seconds >= 1e9 && seconds < 4102444800.0 ? seconds : 0;
}

// Only the app's own reminder interval is eligible. Ignore stale or inconsistent models.
static inline NSTimeInterval LTStreakDeadline(id model, NSTimeInterval now, NSTimeInterval *scheduled) {
    if (scheduled) *scheduled = 0;
    NSTimeInterval reminder = LTStreakTime(model, @"remindAtTime");
    NSTimeInterval end = LTStreakTime(model, @"endAtTime");
    if (!isfinite(now) || !reminder || reminder >= end || end <= now || end - reminder > 86400 ||
        LTFlag(model, @"isFakeModel") || LTFlag(model, @"isEmptyModel")) return 0;
    NSTimeInterval mine = LTStreakTime(model, @"selfTimestamp");
    if (mine >= reminder) return 0;
    if (reminder <= now) return end;
    if (scheduled && reminder <= now + 86400) *scheduled = reminder;
    return 0;
}

static inline NSMutableDictionary *LTStreakLedger(NSUserDefaults *prefs, NSString *key, NSTimeInterval now) {
    NSDictionary *prior = [prefs dictionaryForKey:key];
    NSMutableDictionary *live = [NSMutableDictionary dictionary];
    for (NSString *identifier in prior) {
        NSNumber *deadline = prior[identifier];
        if ([deadline isKindOfClass:NSNumber.class] && deadline.doubleValue > now && deadline.doubleValue <= now + 86400)
            live[identifier] = deadline;
    }
    return live;
}

static inline NSString *LTStreakMuteKey(NSString *account) {
    return [@"larptok.streak.mute." stringByAppendingString:account];
}

static inline NSString *LTStreakEntriesKey(NSString *account) {
    return [@"larptok.streak.entries." stringByAppendingString:account];
}

// Titles and deadlines survive app restarts so the hub does not collapse to zero
// until every chat is opened again. Locked and expired rows never persist.
static inline NSMutableDictionary *LTLoadStreakEntries(NSUserDefaults *prefs, NSString *account, NSTimeInterval now) {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    if (![account isKindOfClass:NSString.class] || !account.length || [account isEqual:@"0"] || !isfinite(now)) return result;
    NSDictionary *stored = [prefs dictionaryForKey:LTStreakEntriesKey(account)];
    if (![stored isKindOfClass:NSDictionary.class]) return result;
    NSDictionary *locks = [prefs dictionaryForKey:LTChatKey];
    for (NSString *chat in stored) {
        NSDictionary *row = stored[chat];
        if (![chat isKindOfClass:NSString.class] || !chat.length || chat.length > 256 ||
            ![row isKindOfClass:NSDictionary.class]) continue;
        NSString *title = row[@"title"];
        NSString *peer = row[@"peer"];
        NSTimeInterval start = [row[@"start"] doubleValue], end = [row[@"end"] doubleValue];
        if (![title isKindOfClass:NSString.class] || !title.length || ![peer isKindOfClass:NSString.class] ||
            !isfinite(start) || !isfinite(end) || start <= 0 || start >= end ||
            end <= now || end - start > 86400 ||
            LTNeedsChatLock(locks, chat)) continue;
        result[chat] = @{@"title": title.copy, @"chat": chat.copy, @"end": @(end),
                         @"peer": peer.copy, @"start": @(start)};
    }
    return result;
}

static inline void LTSaveStreakEntries(NSUserDefaults *prefs, NSString *account, NSDictionary *entries) {
    if (![account isKindOfClass:NSString.class] || !account.length || [account isEqual:@"0"]) return;
    NSString *key = LTStreakEntriesKey(account);
    if (entries.count) [prefs setObject:entries.copy forKey:key];
    else [prefs removeObjectForKey:key];
}

static inline void LTStreakMute(NSUserDefaults *prefs, NSString *account, NSArray *rows, BOOL mute, NSTimeInterval now) {
    if (!account.length || [account isEqual:@"0"] || !isfinite(now)) return;
    NSString *key = LTStreakMuteKey(account);
    NSMutableDictionary *live = LTStreakLedger(prefs, key, now);
    NSString *seenKey = [@"larptok.streak.reminders." stringByAppendingString:account];
    NSMutableDictionary *seen = mute ? nil : LTStreakLedger(prefs, seenKey, now);
    for (NSDictionary *row in rows) {
        NSString *chat = row[@"chat"];
        NSTimeInterval end = [row[@"end"] doubleValue];
        if (!chat.length || !(end > now && end <= now + 86400)) continue;
        if (mute) live[chat] = @(end);
        else if (live[chat]) {
            [live removeObjectForKey:chat];
            // Explicit unmute re-arms just this reminder, even if it already appeared.
            [seen removeObjectForKey:chat];
        }
    }
    [prefs setObject:live forKey:key];
    if (seen) [prefs setObject:seen forKey:seenKey];
}

// Claim a simultaneous group once, without rewriting the ledger for every chat.
static inline NSArray *LTClaimStreakRows(NSUserDefaults *prefs, NSString *account, NSArray *rows, NSTimeInterval now) {
    if (![account isKindOfClass:NSString.class] || !account.length || [account isEqual:@"0"] ||
        !rows.count || !isfinite(now)) return @[];
    NSDictionary *muted = LTStreakLedger(prefs, LTStreakMuteKey(account), now);
    NSString *key = [@"larptok.streak.reminders." stringByAppendingString:account];
    NSMutableDictionary *live = LTStreakLedger(prefs, key, now);
    NSMutableArray *claimed = [NSMutableArray array];
    for (NSDictionary *row in rows) {
        NSString *chat = row[@"chat"];
        NSTimeInterval end = [row[@"end"] doubleValue];
        if (![chat isKindOfClass:NSString.class] || !chat.length || !isfinite(end) ||
            end <= now || end > now + 86400 || [row[@"start"] doubleValue] > now || live[chat] || muted[chat]) continue;
        live[chat] = @(end);
        [claimed addObject:row];
    }
    if (claimed.count) [prefs setObject:live forKey:key];
    return claimed;
}

static inline BOOL LTClaimStreakReminder(NSUserDefaults *prefs, NSString *account, NSString *chat,
                                         NSTimeInterval now, NSTimeInterval end) {
    return chat && LTClaimStreakRows(prefs, account, @[@{@"chat": chat, @"end": @(end)}], now).count > 0;
}

// Keep only windows observed in this session. A protected chat must not
// reappear simply because the lock was later turned off.
static inline NSTimeInterval LTPruneStreaks(NSMutableDictionary *entries, NSDictionary *locks, NSTimeInterval now) {
    NSTimeInterval next = 0;
    BOOL locked = [locks[@"enabled"] boolValue], all = locked && ![locks[@"selected"] boolValue];
    NSSet *hidden = locked && !all ? [NSSet setWithArray:LTSelectedChats(locks)] : nil;
    for (NSString *chat in entries.allKeys) {
        NSDictionary *row = entries[chat];
        NSTimeInterval start = [row[@"start"] doubleValue], end = [row[@"end"] doubleValue];
        if (all || [hidden containsObject:chat] || !chat.length || !isfinite(now) || !isfinite(start) ||
            !isfinite(end) || end <= now || end <= start || end - start > 86400 || start > now + 86400) {
            [entries removeObjectForKey:chat];
        } else if (start > now && (!next || start < next)) next = start;
    }
    return next;
}
