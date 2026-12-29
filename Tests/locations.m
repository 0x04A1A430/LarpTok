#import "../Sources/Feed/Locations.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        LTRegisterFeedLocations(prefs);
        assert(!LTFilterLocation(prefs, @"feed.forYou"));
        [prefs setBool:YES forKey:@"larptok.feed.enabled"];
        assert(LTFilterLocation(prefs, @"feed.forYou"));
        assert(LTFilterLocation(prefs, @"feed.following"));
        assert(LTFilterLocation(prefs, @"feed.friends"));
        assert(LTRepostLocation(@"feed.following") && LTRepostLocation(@"feed.friends"));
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
