#import "../Sources/Post/Filenames.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert([LTPostName(nil, @23) isEqual:@"LarpTok"]);
        assert([LTPostName(@"../", @"🔥") isEqual:@"LarpTok"]);
        assert([LTPostName(@"@alex", @"Лето / 2026") isEqual:@"alex-Лето-2026"]);
        assert([LTPostName(@"作者", nil) isEqual:@"作者"]);
        NSString *longName = [@"x" stringByPaddingToLength:300 withString:@"x" startingAtIndex:0];
        assert(LTPostName(longName, nil).length == 56);
        assert([LTExportName(@"alex", 0, 1, @"mp4") isEqual:@"alex.mp4"]);
        assert([LTExportName(@"alex", 2, 4, @"jpg") isEqual:@"alex-003.jpg"]);
    }
}
