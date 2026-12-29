#import "../Sources/Post/Menu.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        NSArray *groups = LTMenuGroups();
        assert(groups.count == 4);
        NSMutableSet *known = [NSMutableSet set];
        for (NSString *group in groups) {
            assert(LTMenuItems(group).count);
            for (NSString *key in LTMenuItems(group)) {
                assert(![known containsObject:key]);
                assert(![LTMenuTitle(key) isEqual:key]);
                [known addObject:key];
            }
        }
        NSArray *reversed = groups.reverseObjectEnumerator.allObjects;
        LTSetOrder(@"groups", reversed);
        assert([LTMenuGroups() isEqual:reversed]);
        LTSetOrder(@"download", @[@"obsolete", @"hideSound", @"hideSound", @"hideSave"]);
        NSArray *expected = @[@"hideSound", @"hideSave", @"hidePick"];
        assert([LTMenuItems(@"download") isEqual:expected]);
        NSDictionary *video = @{@"hideSave": @1, @"hideSound": @1};
        NSArray *visible = LTVisibleItems(@"download", video);
        assert(visible.count == 2 && [visible.firstObject isEqual:@"hideSound"]);
        [prefs setObject:@"hideSound" forKey:LTMenuPreference(@"quick")];
        assert([LTQuickItem(video) isEqual:@"hideSound"]);
        assert(!LTQuickItem(@{@"hidePick": @1}));
        [prefs setBool:YES forKey:LTMenuPreference(@"hideSound")];
        assert(!LTQuickItem(video));
        assert([LTVisibleItems(@"download", video) isEqual:@[@"hideSave"]]);
        [prefs setBool:YES forKey:LTMenuPreference(@"hideSave")];
        assert(!LTVisibleItems(@"download", video).count);
        [prefs setBool:NO forKey:LTMenuPreference(@"hideSound")];
        assert([LTVisibleItems(@"download", video) isEqual:@[@"hideSound"]]);
        [prefs setObject:@123 forKey:LTMenuPreference(@"order.download")];
        assert([LTMenuItems(@"download").firstObject isEqual:@"hideSave"]);
    }
}
