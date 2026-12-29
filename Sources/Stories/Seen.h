#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

static inline BOOL LTStoryIdentifier(id value) {
    return [value isKindOfClass:NSString.class] && [value length] && [value length] <= 64 && ![value isEqual:@"0"];
}

static inline NSTimeInterval LTStoryRemaining(id stamp, NSTimeInterval now) {
    if (![stamp isKindOfClass:NSNumber.class]) return 0;
    NSTimeInterval age = now - [stamp doubleValue];
    return age >= 0 && age < 86400 ? 86400 - age : 0;
}

static inline NSString *LTSeenKey(NSString *account) {
    return [@"larptok.story.seen." stringByAppendingString:account];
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
    NSMutableDictionary *entries = [NSMutableDictionary dictionary];
    for (NSString *identifier in saved) {
        NSNumber *stamp = saved[identifier];
        if (LTStoryIdentifier(identifier) && LTStoryRemaining(stamp, now)) entries[identifier] = stamp;
    }
    BOOL replay = entries[item] != nil;
    if (entries.count >= 512) {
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
