#pragma once
#import "../ModelAccess.h"
#import "../Privacy/ChatAccess.h"
#include <math.h>

static inline NSString *LTStreakAccount(void) {
    return LTChatAccount();
}

static inline NSString *LTStreakText(NSString *text) {
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static inline NSArray *LTRefreshStreaks(NSDictionary *entries, NSDictionary *locks, NSTimeInterval now,
                                        NSTimeInterval limit, NSArray *previous) {
    NSSet *hidden = nil;
    if ([locks[@"enabled"] boolValue]) {
        if (![locks[@"selected"] boolValue]) return @[];
        hidden = [NSSet setWithArray:LTSelectedChats(locks)];
    }
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *chat in entries) {
        NSDictionary *entry = entries[chat];
        NSTimeInterval left = [entry[@"end"] doubleValue] - now;
        if (left > 0 && left <= limit && chat.length && ![hidden containsObject:chat]) [result addObject:entry];
    }
    if (previous && result.count == previous.count) {
        BOOL same = YES;
        for (NSDictionary *row in previous) {
            NSString *chat = row[@"chat"];
            NSTimeInterval left = [row[@"end"] doubleValue] - now;
            if (!chat.length || entries[chat] != row || !(left > 0 && left <= limit) || [hidden containsObject:chat]) {
                same = NO;
                break;
            }
        }
        if (same) return previous;
    }
    return [result sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"end" ascending:YES],
        [NSSortDescriptor sortDescriptorWithKey:@"chat" ascending:YES]]];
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

static inline BOOL LTClaimStreakReminder(NSUserDefaults *prefs, NSString *account, NSString *chat,
                                         NSTimeInterval now, NSTimeInterval end) {
    if (![account isKindOfClass:NSString.class] || !account.length || [account isEqual:@"0"] ||
        ![chat isKindOfClass:NSString.class] || !chat.length || !isfinite(end) || !isfinite(now) ||
        end <= now || end > now + 86400) return NO;
    if (LTStreakLedger(prefs, LTStreakMuteKey(account), now)[chat]) return NO;
    NSString *key = [@"larptok.streak.reminders." stringByAppendingString:account];
    NSMutableDictionary *live = LTStreakLedger(prefs, key, now);
    if (live[chat]) return NO;
    live[chat] = @(end);
    [prefs setObject:live forKey:key];
    return YES;
}
