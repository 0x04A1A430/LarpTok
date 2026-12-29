#pragma once
#import <Foundation/Foundation.h>

// Keep only identifiers, scoped to the current account and the lifetime of a story.
static inline BOOL LTRememberStory(NSUserDefaults *prefs, NSString *account, NSString *item, NSTimeInterval now) {
    for (id value in @[account ?: NSNull.null, item ?: NSNull.null]) {
        if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 64 || [value isEqual:@"0"]) return NO;
    }
    NSString *key = [@"larptok.story.seen." stringByAppendingString:account];
    NSDictionary *saved = [prefs dictionaryForKey:key];
    NSMutableDictionary *entries = [NSMutableDictionary dictionary];
    for (NSString *identifier in saved) {
        NSNumber *stamp = saved[identifier];
        if (![stamp isKindOfClass:NSNumber.class]) continue;
        NSTimeInterval age = now - stamp.doubleValue;
        if (age >= 0 && age < 86400) entries[identifier] = stamp;
    }
    BOOL replay = entries[item] != nil;
    if (!replay) entries[item] = @(now);
    if (entries.count > 512) {
        NSArray *order = [entries keysSortedByValueUsingSelector:@selector(compare:)];
        [entries removeObjectsForKeys:[order subarrayWithRange:NSMakeRange(0, entries.count - 512)]];
    }
    if (![entries isEqual:saved]) [prefs setObject:entries forKey:key];
    return replay;
}
