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
    }
}
