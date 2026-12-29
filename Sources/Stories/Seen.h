#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

static inline BOOL LTStoryIdentifier(id value) {
    return [value isKindOfClass:NSString.class] && [value length] && [value length] <= 64 && ![value isEqual:@"0"];
}

typedef enum {
    LTStoryVisitHidden, LTStoryVisitCurrent, LTStoryVisitNew
} LTStoryVisit;

static inline LTStoryVisit LTStoryVisitForItem(NSString *account, NSString *item, NSString *lastAccount,
                                               NSString *lastItem, BOOL reattached, BOOL cleared) {
    if (!LTStoryIdentifier(account) || !LTStoryIdentifier(item)) return LTStoryVisitHidden;
    if (![item isEqual:lastItem]) return LTStoryVisitNew;
    // The old viewer may still be on screen during an account switch.
    if (![account isEqual:lastAccount]) return LTStoryVisitHidden;
    return reattached && !cleared ? LTStoryVisitNew : LTStoryVisitCurrent;
}

static inline NSTimeInterval LTStoryRemaining(id stamp, NSTimeInterval now) {
    if (![stamp isKindOfClass:NSNumber.class]) return 0;
    NSTimeInterval age = now - [stamp doubleValue];
    return age >= 0 && age < 86400 ? 86400 - age : 0;
}

static inline NSString *LTSeenKey(NSString *account) {
    return [@"larptok.story.seen." stringByAppendingString:account];
}

static inline BOOL LTResetStoryHistory(NSUserDefaults *prefs, NSString *account, NSString *current) {
    if (!LTStoryIdentifier(account) || ![account isEqual:current]) return NO;
    [prefs removeObjectForKey:LTSeenKey(account)];
    return YES;
}

static inline NSMutableDictionary *LTActiveStoryEntries(NSDictionary *saved, NSTimeInterval now) {
    NSMutableDictionary *entries = [NSMutableDictionary dictionary];
    for (NSString *identifier in saved) {
        if (LTStoryIdentifier(identifier) && LTStoryRemaining(saved[identifier], now))
            entries[identifier] = saved[identifier];
    }
    return entries;
}

static inline void LTPruneStoryHistory(NSUserDefaults *prefs, NSString *account, NSTimeInterval now) {
    if (!LTStoryIdentifier(account) || !isfinite(now)) return;
    NSString *key = LTSeenKey(account);
    NSDictionary *saved = [prefs dictionaryForKey:key];
    NSDictionary *entries = LTActiveStoryEntries(saved, now);
    if (entries.count == saved.count) return;
    if (entries.count) [prefs setObject:entries forKey:key];
    else [prefs removeObjectForKey:key];
}

static inline NSTimeInterval LTStoryRemainingForItem(NSUserDefaults *prefs, NSString *account, NSString *item, NSTimeInterval now) {
    if (!LTStoryIdentifier(account) || !LTStoryIdentifier(item)) return 0;
    return LTStoryRemaining([prefs dictionaryForKey:LTSeenKey(account)][item], now);
}

// Keep only identifiers, scoped to the current account and the lifetime of a story.
static inline BOOL LTRememberStory(NSUserDefaults *prefs, NSString *account, NSString *item, NSTimeInterval now) {
    if (!LTStoryIdentifier(account) || !LTStoryIdentifier(item) || !isfinite(now)) return NO;
    NSString *key = LTSeenKey(account);
    NSDictionary *saved = [prefs dictionaryForKey:key];
    NSMutableDictionary *entries = LTActiveStoryEntries(saved, now);
    BOOL replay = entries[item] != nil;
    if (!replay && entries.count == 512) {
        NSString *oldest = nil;
        for (NSString *key in entries)
            if (!oldest || [entries[key] compare:entries[oldest]] == NSOrderedAscending) oldest = key;
        [entries removeObjectForKey:oldest];
    } else if (entries.count > 512) {
        [entries removeObjectForKey:item];
        NSArray *order = [entries keysSortedByValueUsingSelector:@selector(compare:)];
        [entries removeObjectsForKeys:[order subarrayWithRange:NSMakeRange(0, entries.count - 511)]];
    }
    entries[item] = replay ? saved[item] : @(now);
    if (![entries isEqual:saved]) [prefs setObject:entries forKey:key];
    return replay;
}

static inline BOOL LTRecordStoryPreview(NSUserDefaults *prefs, NSString *account, NSString *current,
                                        NSString *item, NSTimeInterval now) {
    if (![prefs boolForKey:@"larptok.story.localSeen"] || !LTStoryIdentifier(account) ||
        ![account isEqual:current] || !LTStoryIdentifier(item) || !isfinite(now) ||
        LTStoryRemainingForItem(prefs, account, item, now) > 0) return NO;
    LTRememberStory(prefs, account, item, now);
    return YES;
}
