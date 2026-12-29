#import "../Sources/Player/End.h"
#include <assert.h>

@interface ExamplePlayer : NSObject
@property(nonatomic) _Bool loop;
@end
@implementation ExamplePlayer
@end

int main(void) {
    @autoreleasepool {
        assert(!LTInstallSinglePlay(NSObject.class));
        assert(LTInstallSinglePlay(ExamplePlayer.class));
        ExamplePlayer *first = [ExamplePlayer new];
        ExamplePlayer *second = [ExamplePlayer new];
        first.loop = YES;
        LTSetSinglePlay(first);
        assert(!first.loop);
        first.loop = YES;
        assert(!first.loop);
        LTSetSinglePlay(first);
        LTSetSinglePlay(second);
        assert(first.loop && !second.loop);
        LTSetSinglePlay(nil);
        assert(!second.loop);
        LTSetSinglePlay(first);
        first.loop = NO;
        LTSetSinglePlay(nil);
        assert(!first.loop);
        first.loop = YES;
        assert(first.loop);
    }
    return 0;
}
