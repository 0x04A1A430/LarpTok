#pragma once
#import "../ModelAccess.h"
#include <math.h>

typedef NS_OPTIONS(NSUInteger, LTTopTabs) {
    LTTopCommunity = 1 << 0,
    LTTopFollowing = 1 << 1,
    LTTopForYou = 1 << 2
};

// Tab order and localized titles can change independently. Never infer a
// category from its index or treat Friends/Discover as Community.
static inline LTTopTabs LTTopTabRole(id item, id following) {
    if (!item) return 0;
    if (item == following) return LTTopFollowing;
    static NSDictionary<NSString *, NSNumber *> *roles;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        roles = @{
            @"community": @(LTTopCommunity), @"community_tab": @(LTTopCommunity),
            @"homepage_community": @(LTTopCommunity), @"сообщество": @(LTTopCommunity),
            @"сообщества": @(LTTopCommunity), @"community feed": @(LTTopCommunity),
            @"follow": @(LTTopFollowing), @"following": @(LTTopFollowing),
            @"following_tab": @(LTTopFollowing), @"homepage_follow": @(LTTopFollowing),
            @"homepage_following": @(LTTopFollowing), @"подписки": @(LTTopFollowing),
            @"fyp": @(LTTopForYou), @"for you": @(LTTopForYou), @"foryou": @(LTTopForYou),
            @"for_you": @(LTTopForYou), @"for_you_feed": @(LTTopForYou), @"foryou_feed": @(LTTopForYou),
            @"feed_foryou": @(LTTopForYou), @"homepage_hot": @(LTTopForYou), @"fyp_tab": @(LTTopForYou),
            @"toptabs_foryou_spotlight": @(LTTopForYou), @"top_tabs_recomend": @(LTTopForYou),
            @"рекомендации": @(LTTopForYou), @"для вас": @(LTTopForYou)
        };
    });
    for (NSString *key in @[@"tabKey", @"trackName", @"starlingKey", @"title", @"accessibilityIdentifier"]) {
        NSString *value = LTObject(item, key);
        if (![value isKindOfClass:NSString.class] || !value.length) continue;
        NSString *token = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSNumber *match = roles[token.lowercaseString];
        if (match) return match.unsignedIntegerValue;
    }
    return 0;
}

// Only the home feed's own pager may be blocked. Child carousel pan gestures
// and vertical table scrolling have different recognizers and scroll views.
// +1 finger moved right, -1 left, 0 unknown/not horizontal. Pure so the
// pager lock and its tests share one direction rule across TikTok versions.
static inline NSInteger LTFeedHorizontalDirection(double x, double y) {
    if (!isfinite(x) || !isfinite(y) || fabs(x) < 1 || fabs(x) <= fabs(y)) return 0;
    return x > 0 ? 1 : -1;
}

static inline BOOL LTIsFeedPagerPan(id owner, id scroll, id gesture) {
    if (!owner || !scroll || !gesture || LTObject(scroll, @"panGestureRecognizer") != gesture) return NO;
    return LTObject(LTObject(owner, @"slidingViewController"), @"contentScrollView") == scroll;
}

static inline NSInteger LTSelectedTopTab(id control) {
    SEL sel = NSSelectorFromString(@"selectedIndex");
    Method getter = LTMethod(object_getClass(control), sel, "q16@0:8");
    return getter ? ((NSInteger (*)(id, SEL))method_getImplementation(getter))(control, sel) : NSNotFound;
}
