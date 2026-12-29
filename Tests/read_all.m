#import "../Sources/Chat/ReadAll.h"
#include <assert.h>

@interface CountFixture : NSObject
@property(nonatomic) double serverTime;
@end
@implementation CountFixture @end

int main(void) {
    @autoreleasepool {
        CountFixture *service = [CountFixture new];
        assert(!LTNoticeUpdated(LTNoticeTime(nil), 100));
        assert(!LTNoticeUpdated(LTNoticeTime([NSObject new]), 100));
        service.serverTime = 100;
        double before = LTNoticeTime(service);
        assert(!LTNoticeUpdated(before, 100));
        assert(!LTNoticeUpdated(before, 99));
        assert(!LTNoticeUpdated(before, INFINITY));
        service.serverTime = 101;
        assert(LTNoticeUpdated(before, LTNoticeTime(service)));
    }
}
