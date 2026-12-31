#import "../Sources/Comments/VideoPosition.h"
#include <assert.h>

@interface LTTransform : NSObject
@property(nonatomic) BOOL shrink;
@property(nonatomic) NSUInteger calls;
@end
@implementation LTTransform
- (_Bool)shouldShrinkInComment {
    self.calls++;
    return self.shrink;
}
@end
@interface LTChildTransform : LTTransform @end
@implementation LTChildTransform @end

@interface LTCommentMotion : NSObject
@property(nonatomic) double duration, from, to;
@property(nonatomic) NSUInteger calls;
@end
@implementation LTCommentMotion
- (_Bool)p_containerResizeRefitsVideoShrink { return 1; }
- (void)executeFullScreenVideoTransfromWithDuration:(double)duration orginTopOffset:(double)from finalTopOffset:(double)to {
    self.duration = duration;
    self.from = from;
    self.to = to;
    self.calls++;
}
@end

int main(void) {
    @autoreleasepool {
        __block BOOL enabled = NO;
        BOOL (^keep)(void) = ^BOOL{ return enabled; };
        assert(!LTInstallVideoPosition(Nil, keep));
        assert(!LTInstallVideoPosition(NSObject.class, keep));
        assert(LTInstallVideoPosition(LTChildTransform.class, keep));
        LTChildTransform *child = [LTChildTransform new];
        assert(![child shouldShrinkInComment]);
        child.shrink = YES;
        assert([child shouldShrinkInComment]);
        enabled = YES;
        assert(![child shouldShrinkInComment] && child.calls == 2);
        LTTransform *parent = [LTTransform new];
        parent.shrink = YES;
        assert([parent shouldShrinkInComment]);
        enabled = NO;
        assert([child shouldShrinkInComment] && child.calls == 3);
        assert(!LTInstallCommentMotion(NSObject.class, keep));
        assert(!LTInstallCommentMotion(LTCommentMotion.class, nil));
        assert(LTInstallCommentMotion(LTCommentMotion.class, keep));
        LTCommentMotion *motion = [LTCommentMotion new];
        [motion executeFullScreenVideoTransfromWithDuration:0.25 orginTopOffset:420 finalTopOffset:64];
        assert(motion.calls == 1 && motion.duration == 0.25 && motion.from == 420 && motion.to == 64);
        assert([motion p_containerResizeRefitsVideoShrink]);
        enabled = YES;
        [motion executeFullScreenVideoTransfromWithDuration:0.4 orginTopOffset:64 finalTopOffset:150];
        assert(motion.calls == 1 && motion.duration == 0.25 && motion.from == 420 && motion.to == 64);
        assert(![motion p_containerResizeRefitsVideoShrink]);
        enabled = NO;
        [motion executeFullScreenVideoTransfromWithDuration:0.5 orginTopOffset:64 finalTopOffset:420];
        assert(motion.calls == 2 && motion.duration == 0.5 && motion.from == 64 && motion.to == 420);
        assert([motion p_containerResizeRefitsVideoShrink]);
    }
}
