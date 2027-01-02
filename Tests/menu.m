#import "../Sources/Post/Menu.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        [prefs setBool:NO forKey:LTMenuPreference(NO, @"sub.download")];
        [prefs setBool:NO forKey:LTMenuPreference(YES, @"sub.download")];
        assert(LTMenuSubmenu(NO, @"download"));
        assert(!LTMenuSubmenu(YES, @"download"));
        LTSetOrder(NO, @"groups", @[@"download", @"copy", @"bulk", @"other"]);
        NSArray *groups = LTMenuGroups(NO);
        assert(([groups isEqual:@[@"download", @"copy", @"other"]]));
        assert([LTArrowGroupTitle(groups[0]) isEqual:@"Download"]);
        assert([LTArrowGroupTitle(groups[1]) isEqual:@"Copy"]);
        assert([LTArrowGroupTitle(groups[2]) isEqual:@"Other"]);
        assert(!LTMenuItems(NO, @"bulk").count);
        assert([LTMenuItems(NO, @"download") containsObject:@"hidePhotos"]);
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
        NSArray *expected = @[@"hideSound", @"hideSave", @"hideHD", @"hidePick", @"hidePickAll", @"hidePhotos"];
        assert([LTMenuItems(NO, @"download") isEqual:expected]);
        NSDictionary *video = @{@"hideSave": @1, @"hideSound": @1};
        NSArray *visible = LTVisibleItems(NO, @"download", video);
        assert(visible.count == 2 && [visible.firstObject isEqual:@"hideSound"]);
        [prefs setBool:YES forKey:LTMenuPreference(NO, @"hideSound")];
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
