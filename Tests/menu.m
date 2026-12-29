#import "../Sources/Post/Menu.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        [prefs setBool:YES forKey:LTMenuPreference(NO, @"sub.download")];
        [prefs setBool:NO forKey:LTMenuPreference(YES, @"sub.download")];
        assert(LTMenuSubmenu(NO, @"download"));
        assert(!LTMenuSubmenu(YES, @"download"));
        [prefs setObject:@"" forKey:LTMenuPreference(NO, @"quick")];
        assert(!LTQuickPreference());
        NSArray *groups = LTMenuGroups(NO);
        assert(groups.count == 4);
        NSMutableSet *known = [NSMutableSet set];
        for (NSString *group in groups) {
            assert(LTMenuItems(NO, group).count);
            for (NSString *key in LTMenuItems(NO, group)) {
                assert(![known containsObject:key]);
                assert(![LTMenuTitle(key) isEqual:key]);
                [known addObject:key];
            }
        }
        NSArray *reversed = groups.reverseObjectEnumerator.allObjects;
        LTSetOrder(NO, @"groups", reversed);
        assert([LTMenuGroups(NO) isEqual:reversed]);
        LTSetOrder(NO, @"download", @[@"obsolete", @"hideSound", @"hideSound", @"hideSave"]);
        NSArray *expected = @[@"hideSound", @"hideSave", @"hideHD", @"hidePick"];
        assert([LTMenuItems(NO, @"download") isEqual:expected]);
        NSDictionary *video = @{@"hideSave": @1, @"hideSound": @1};
        NSArray *visible = LTVisibleItems(NO, @"download", video);
        assert(visible.count == 2 && [visible.firstObject isEqual:@"hideSound"]);
        [prefs setObject:@"hideSound" forKey:LTMenuPreference(NO, @"quick")];
        assert([LTQuickItem(video) isEqual:@"hideSound"]);
        assert(!LTQuickItem(@{@"hidePick": @1}));
        [prefs setBool:YES forKey:LTMenuPreference(NO, @"hideSound")];
        assert(!LTQuickPreference());
        assert(!LTQuickItem(video));
        assert([LTVisibleItems(NO, @"download", video) isEqual:@[@"hideSave"]]);
        [prefs setBool:YES forKey:LTMenuPreference(NO, @"hideSave")];
        assert(!LTVisibleItems(NO, @"download", video).count);
        [prefs setBool:NO forKey:LTMenuPreference(NO, @"hideSound")];
        assert([LTVisibleItems(NO, @"download", video) isEqual:@[@"hideSound"]]);
        assert(LTMenuGroups(YES).count == 3);
        assert([LTMenuGroups(YES).firstObject isEqual:@"download"]);
        assert([LTVisibleItems(YES, @"download", video) count] == 2);
        [prefs setBool:YES forKey:LTMenuPreference(YES, @"hideSound")];
        assert([LTVisibleItems(YES, @"download", video) isEqual:@[@"hideSave"]]);
        assert([LTVisibleItems(NO, @"download", video) isEqual:@[@"hideSound"]]);
        LTSetOrder(YES, @"download", @[@"hidePhotos", @"hideSave"]);
        assert([LTMenuItems(YES, @"download").firstObject isEqual:@"hidePhotos"]);
        assert([LTMenuItems(NO, @"download").firstObject isEqual:@"hideSound"]);
        [prefs setObject:@123 forKey:LTMenuPreference(NO, @"order.download")];
        assert([LTMenuItems(NO, @"download").firstObject isEqual:@"hideSave"]);
    }
}
