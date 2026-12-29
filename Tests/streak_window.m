#import "../Sources/Chat/StreakWindow.h"
#include <assert.h>

@interface StreakFixture : NSObject
@property(nonatomic) NSInteger remindAtTime, endAtTime, selfTimestamp;
@property(nonatomic) _Bool isFakeModel, isEmptyModel;
@end
@implementation StreakFixture
@end

int main(void) {
    @autoreleasepool {
        StreakFixture *model = [StreakFixture new];
        NSInteger now = 1700000000;
        assert(!LTStreakDeadline(model, now));
        model.remindAtTime = now;
        model.endAtTime = (now + 3600) * 1000;
        assert(!LTStreakDeadline(model, now - 1));
        assert(LTStreakDeadline(model, now) == now + 3600);
        assert(!LTStreakDeadline(model, now + 3600));
        model.isFakeModel = 1;
        assert(!LTStreakDeadline(model, now));
        model.isFakeModel = 0;
        model.selfTimestamp = now;
        assert(!LTStreakDeadline(model, now));
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        assert(LTClaimStreakReminder(prefs, @"a", @"1", now, now + 60));
        assert(!LTClaimStreakReminder(prefs, @"a", @"1", now + 1, now + 60));
        assert(LTClaimStreakReminder(prefs, @"b", @"1", now + 1, now + 60));
        assert(LTClaimStreakReminder(prefs, @"a", @"1", now + 60, now + 120));
        assert(!LTClaimStreakReminder(prefs, nil, @"1", now, now + 60));
        NSDictionary *active = @{@"one": @{@"end": @(now + 7200)}, @"two": @{@"end": @(now + 3600)},
                                 @"expired": @{@"end": @(now)}, @"future": @{@"end": @(now + 86401)}};
        NSArray *all = LTActiveStreaks(active, nil, now, 86400);
        assert(all.count == 2 && all.firstObject == active[@"two"]);
        assert(LTActiveStreaks(active, nil, now, 3600).count == 1);
        NSDictionary *selected = @{@"enabled": @YES, @"selected": @YES, @"entries": @[@"two"]};
        assert(LTActiveStreaks(active, selected, now, 86400).firstObject == active[@"one"]);
        assert(!LTActiveStreaks(active, @{@"enabled": @YES}, now, 86400).count);
    }
}
