#import "../Sources/Player/SpeedPanel.h"
#include <assert.h>

@interface LTSpeedFixture : NSObject
@property(nonatomic) double rate;
@end
@implementation LTSpeedFixture
- (void)changeToSpeed:(double)rate { self.rate = rate; }
@end

int main(void) {
    @autoreleasepool {
        assert(!LTNeedsTripleSpeed(nil));
        assert(!LTNeedsTripleSpeed(@[]));
        assert(!LTNeedsTripleSpeed((@[@1, NSNull.null])));
        assert(!LTNeedsTripleSpeed((@[@0.5, @1, @3])));
        assert(!LTNeedsTripleSpeed((@[@"1", @"2", @"3,0×"])));
        assert(LTNeedsTripleSpeed((@[@0.5, @1, @1.5, @2])));
        assert(LTNeedsTripleSpeed((@[@"1,0×", @"1,5×", @"2,0×"])));
        assert(LTHorizontalMotion(-90, 12) && LTHorizontalMotion(90, -12));
        assert(!LTHorizontalMotion(0, 0) && !LTHorizontalMotion(1, 120));
        assert(!LTHorizontalMotion(NAN, 1));
        LTSpeedFixture *player = [LTSpeedFixture new];
        assert(!LTChangeSpeed([NSObject new], 3.0));
        assert(!LTChangeSpeed(player, NAN) && !LTChangeSpeed(player, 4));
        assert(LTChangeSpeed(player, 3.0) && player.rate == 3.0);
        assert(LTChangeSpeed(player, 1.0) && player.rate == 1.0);
    }
}
