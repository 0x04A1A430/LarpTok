#pragma once
#import <Foundation/Foundation.h>
#import "Rules.h"

static inline void LTCountReason(void *context, const char *reason) {
    NSMutableDictionary *counts = (__bridge NSMutableDictionary *)context;
    NSString *key = [NSString stringWithUTF8String:reason];
    counts[key] = @([counts[key] longLongValue] + 1);
}

static inline BOOL LTCountRemoved(NSMutableDictionary *counts, LTFeedRules rules, LTFeedPost post) {
    if (!LTFeedMatches(rules, post, LTCountReason, (__bridge void *)counts)) return NO;
    LTCountReason((__bridge void *)counts, "total");
    return YES;
}

static inline void LTStoreRemoved(NSUserDefaults *prefs, NSDictionary *counts) {
    if (!counts.count) return;
    // Merge once per page. Different feeds can complete on different threads.
    @synchronized (prefs) {
        NSString *key = @"larptok.feed.removed";
        NSDictionary *previous = [prefs dictionaryForKey:key];
        NSMutableDictionary *next = [previous mutableCopy] ?: [NSMutableDictionary dictionary];
        for (NSString *reason in counts) {
            NSNumber *saved = previous[reason];
            long long prior = [saved isKindOfClass:NSNumber.class] ? saved.longLongValue : 0;
            next[reason] = @(prior + [counts[reason] longLongValue]);
        }
        [prefs setObject:next forKey:key];
    }
}
