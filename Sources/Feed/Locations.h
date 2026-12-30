#pragma once
#import <Foundation/Foundation.h>

static inline void LTRegisterFeedLocations(NSUserDefaults *prefs) {
    [prefs registerDefaults:@{@"larptok.feed.forYou": @YES, @"larptok.feed.following": @YES,
                              @"larptok.feed.friends": @YES, @"larptok.feed.profiles": @YES,
                              @"larptok.feed.ads": @YES}];
}

static inline BOOL LTRepostLocation(NSString *location) {
    return [location isEqual:@"feed.following"] || [location isEqual:@"feed.friends"];
}

enum {
    LTFilterReposts = 1, LTFilterCommission = 2, LTFilterMovieAds = 4,
    LTFilterContent = 8, LTFilterAds = 16, LTFilterShopAds = 32, LTFilterShopVideos = 64,
    LTFilterRewards = 128, LTFilterPOI = 256, LTFilterApps = 512, LTFilterSuggestions = 1024
};

static inline NSUInteger LTDisclosureFilters(NSString *location, BOOL reposts, BOOL commission, BOOL movies) {
    NSUInteger mask = 0;
    if (LTRepostLocation(location) && reposts) mask |= LTFilterReposts;
    if (commission) mask |= LTFilterCommission;
    if (movies) mask |= LTFilterMovieAds;
    return mask;
}

// The same mask is the cache key and the set of enabled rules for a page.
static inline NSUInteger LTFilterLocation(NSUserDefaults *prefs, NSString *location) {
    if (![prefs boolForKey:[@"larptok." stringByAppendingString:location]]) return 0;
    if ([location isEqual:@"feed.chat"] && [prefs boolForKey:@"larptok.display.keepFriends"]) return 0;
    BOOL content = [prefs boolForKey:@"larptok.feed.enabled"];
    NSUInteger mask = LTDisclosureFilters(location, content && [prefs boolForKey:@"larptok.feed.reposts"],
        [prefs boolForKey:@"larptok.display.commission"], [prefs boolForKey:@"larptok.display.movieAds"]);
    if (content) mask |= LTFilterContent;
    if ([prefs boolForKey:@"larptok.feed.ads"]) mask |= LTFilterAds;
    if ([prefs boolForKey:@"larptok.display.shopAds"]) mask |= LTFilterShopAds;
    if ([prefs boolForKey:@"larptok.display.shopVideos"]) mask |= LTFilterShopVideos;
    if ([prefs boolForKey:@"larptok.display.rewards"]) mask |= LTFilterRewards;
    if ([prefs boolForKey:@"larptok.display.poi"]) mask |= LTFilterPOI;
    if ([prefs boolForKey:@"larptok.display.tcm"]) mask |= LTFilterApps;
    if ([prefs boolForKey:@"larptok.display.recommendations"] ||
        ((LTRepostLocation(location) || [location isEqual:@"feed.forYou"]) &&
         [prefs boolForKey:@"larptok.hide.userSuggestions"])) mask |= LTFilterSuggestions;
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
