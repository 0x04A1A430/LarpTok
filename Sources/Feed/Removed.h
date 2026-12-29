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

static inline void LTMergeRemoved(NSMutableDictionary *dest, NSDictionary *counts) {
    for (NSString *reason in counts) {
        NSNumber *saved = dest[reason];
        NSInteger prior = [saved isKindOfClass:NSNumber.class] ? MAX(0, saved.integerValue) : 0;
        dest[reason] = @(prior + MIN(NSIntegerMax - prior, [counts[reason] integerValue]));
    }
}

// Only the main queue commits batches. Observers may synchronously trigger another page.
static inline void LTStoreRemoved(NSUserDefaults *prefs, NSDictionary *counts) {
    if (!counts.count) return;
    NSString *key = @"larptok.feed.removed";
    NSMutableDictionary *next = [[prefs dictionaryForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
    LTMergeRemoved(next, counts);
    [prefs setObject:next forKey:key];
}
