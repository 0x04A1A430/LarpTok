#import "../Sources/Glass/Areas.h"
#include <assert.h>

@interface AreaFixture : NSObject @end
@implementation AreaFixture
- (_Bool)useSheet { return 0; }
+ (_Bool)useButton { return 1; }
- (int)other { return 7; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        AreaFixture *view = [AreaFixture new];
        assert(!LTUsePollGlass(prefs));
        assert(!LTGlassAreaFlag(AreaFixture.class, @"unknown", @"glass.area.surfaces", prefs));
        assert(!LTGlassAreaFlag(AreaFixture.class, @"other", @"glass.area.controls", prefs));
        assert(LTGlassAreaFlag(AreaFixture.class, @"useSheet", @"glass.area.surfaces", prefs));
        assert(LTGlassAreaFlag(object_getClass(AreaFixture.class), @"useButton", @"glass.area.controls", prefs));
        assert(![view useSheet] && [AreaFixture useButton]);
        [prefs setBool:YES forKey:@"larptok.glass.overrideAreas"];
        assert(LTUsePollGlass(prefs));
        [prefs setBool:NO forKey:@"larptok.glass.area.extras"];
        assert(!LTUsePollGlass(prefs));
        [prefs setBool:YES forKey:@"larptok.glass.area.extras"];
        assert(LTUsePollGlass(prefs));
        assert([view useSheet] && [AreaFixture useButton]);
        [prefs setBool:NO forKey:@"larptok.glass.area.controls"];
        assert([view useSheet] && ![AreaFixture useButton]);
        [prefs setBool:NO forKey:@"larptok.glass.overrideAreas"];
        assert(!LTUsePollGlass(prefs));
        assert(![view useSheet] && [AreaFixture useButton] && [view other] == 7);
    }
}
