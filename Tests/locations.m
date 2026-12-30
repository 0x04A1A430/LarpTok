#import "../Sources/Feed/Locations.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        LTRegisterFeedLocations(prefs);
        assert(LTFilterLocation(prefs, @"feed.forYou") == LTFilterAds);
        assert(LTFilterLocation(prefs, @"feed.profiles") == LTFilterAds);
        [prefs setBool:YES forKey:@"larptok.hide.userSuggestions"];
        assert(LTFilterLocation(prefs, @"feed.forYou") == (LTFilterAds | LTFilterSuggestions));
        assert(LTFilterLocation(prefs, @"feed.friends") == (LTFilterAds | LTFilterSuggestions));
        assert(LTFilterLocation(prefs, @"feed.profiles") == LTFilterAds);
        [prefs setBool:NO forKey:@"larptok.hide.userSuggestions"];
        [prefs setBool:NO forKey:@"larptok.feed.profiles"];
        [prefs setBool:NO forKey:@"larptok.feed.ads"];
        LTRegisterFeedLocations(prefs);
        assert(!LTFilterLocation(prefs, @"feed.forYou"));
        [prefs setBool:YES forKey:@"larptok.feed.ads"];
        assert(!LTFilterLocation(prefs, @"feed.profiles"));
        [prefs setBool:YES forKey:@"larptok.feed.reposts"];
        assert(LTFilterLocation(prefs, @"feed.forYou") == LTFilterAds);
        assert(LTFilterLocation(prefs, @"feed.friends") == LTFilterAds);
        assert(!LTFilterLocation(prefs, @"feed.chat"));
        [prefs setBool:YES forKey:@"larptok.display.shopAds"];
        assert(LTFilterLocation(prefs, @"feed.following") == (LTFilterAds | LTFilterShopAds));
        [prefs setBool:NO forKey:@"larptok.feed.ads"];
        assert(LTFilterLocation(prefs, @"feed.forYou") == LTFilterShopAds);
        [prefs setBool:NO forKey:@"larptok.display.shopAds"];
        [prefs setBool:YES forKey:@"larptok.feed.enabled"];
        assert(LTFilterLocation(prefs, @"feed.friends") == (LTFilterContent | LTFilterReposts));
        assert(LTFilterLocation(prefs, @"feed.forYou"));
        assert(LTFilterLocation(prefs, @"feed.following"));
        assert(LTFilterLocation(prefs, @"feed.friends"));
        assert(LTRepostLocation(@"feed.following") && LTRepostLocation(@"feed.friends"));
        assert(LTDisclosureFilters(@"feed.following", YES, NO, NO) == LTFilterReposts);
        assert(LTDisclosureFilters(@"feed.friends", YES, NO, NO) == LTFilterReposts);
        assert(!LTDisclosureFilters(@"feed.profiles", YES, NO, NO));
        assert(LTDisclosureFilters(@"feed.friends", YES, NO, YES) == (LTFilterReposts | LTFilterMovieAds));
        assert(LTDisclosureFilters(@"feed.friends", NO, NO, YES) == LTFilterMovieAds);
        assert(LTDisclosureFilters(@"feed.forYou", YES, YES, NO) == LTFilterCommission);
        assert(!LTRepostLocation(@"feed.profiles") && !LTRepostLocation(@"feed.forYou"));
        assert(LTRepostByOther(@"45", @46));
        assert(!LTRepostByOther(@45, @"45"));
        assert(!LTRepostByOther(@45, nil));
        assert(!LTRepostByOther(@0, @"123"));
        assert(!LTFilterLocation(prefs, @"feed.profiles"));
        assert(!LTFilterLocation(prefs, @"feed.chat"));
        [prefs setBool:NO forKey:@"larptok.feed.forYou"];
        [prefs setBool:YES forKey:@"larptok.feed.chat"];
        [prefs setBool:YES forKey:@"larptok.feed.profiles"];
        LTRegisterFeedLocations(prefs);
        assert(!LTFilterLocation(prefs, @"feed.forYou"));
        assert(LTFilterLocation(prefs, @"feed.following"));
        assert(LTFilterLocation(prefs, @"feed.profiles"));
        assert(LTFilterLocation(prefs, @"feed.chat"));
        [prefs setBool:YES forKey:@"larptok.display.keepFriends"];
        assert(!LTFilterLocation(prefs, @"feed.chat"));
        [prefs setBool:NO forKey:@"larptok.feed.enabled"];
        assert(!LTFilterLocation(prefs, @"feed.profiles"));
        NSIndexSet *hidden = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 2)];
        assert(LTShiftSelection(0, hidden) == 0);
        assert(LTShiftSelection(4, hidden) == 2);
        assert(LTShiftSelection(-1, hidden) == -1);
    }
}
