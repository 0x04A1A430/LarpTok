#pragma once
#import <Foundation/Foundation.h>

static inline void LTRegisterFeedLocations(NSUserDefaults *prefs) {
    [prefs registerDefaults:@{@"larptok.feed.forYou": @YES, @"larptok.feed.following": @YES,
                              @"larptok.feed.friends": @YES}];
}

static inline BOOL LTFilterLocation(NSUserDefaults *prefs, NSString *location) {
    if (![prefs boolForKey:@"larptok.feed.enabled"]) return NO;
    if ([location isEqual:@"feed.chat"] && [prefs boolForKey:@"larptok.display.keepFriends"]) return NO;
    return [prefs boolForKey:[@"larptok." stringByAppendingString:location]];
}

static inline BOOL LTRepostLocation(NSString *location) {
    return [location isEqual:@"feed.following"] || [location isEqual:@"feed.friends"];
}

enum {
    LTFilterReposts = 1, LTFilterCommission = 2, LTFilterMovieAds = 4
};

static inline NSUInteger LTDisclosureFilters(NSString *location, BOOL reposts, BOOL commission, BOOL movies) {
    NSUInteger mask = 0;
    if (LTRepostLocation(location) && reposts) mask |= LTFilterReposts;
    if (commission) mask |= LTFilterCommission;
    if (movies) mask |= LTFilterMovieAds;
    return mask;
}

static inline BOOL LTRepostByOther(id author, id sharer) {
    if ([author isKindOfClass:NSNumber.class]) author = [author stringValue];
    if ([sharer isKindOfClass:NSNumber.class]) sharer = [sharer stringValue];
    if (![author isKindOfClass:NSString.class] || ![sharer isKindOfClass:NSString.class]) return NO;
    return [author length] && [sharer length] && ![author isEqual:@"0"] && ![sharer isEqual:@"0"] && ![author isEqual:sharer];
}

// Keep the tapped message selected even when earlier videos are filtered out.
static inline NSInteger LTShiftSelection(NSInteger index, NSIndexSet *hidden) {
    if (index <= 0) return index;
    return index - (NSInteger)[hidden countOfIndexesInRange:NSMakeRange(0, (NSUInteger)index)];
}
