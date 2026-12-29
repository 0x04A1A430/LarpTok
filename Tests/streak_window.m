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
        NSTimeInterval scheduled = 42;
        assert(!LTStreakDeadline(model, now, &scheduled) && !scheduled);
        model.remindAtTime = now;
        model.endAtTime = (now + 3600) * 1000;
        assert(!LTStreakDeadline(model, now - 1, &scheduled) && scheduled == now);
        assert(LTStreakDeadline(model, now, &scheduled) == now + 3600 && !scheduled);
        assert(!LTStreakDeadline(model, now + 3600, &scheduled) && !scheduled);
        assert(!LTStreakDeadline(model, now - 86401, &scheduled) && !scheduled);
        assert(!LTStreakDeadline(model, NAN, &scheduled) && !scheduled);
        assert(!LTStreakText(@" \t\n").length);
        assert([LTStreakText(@"  Hello!\n") isEqual:@"Hello!"]);
        model.isFakeModel = 1;
        assert(!LTStreakDeadline(model, now - 1, &scheduled) && !scheduled);
        model.isFakeModel = 0;
        model.selfTimestamp = now;
        assert(!LTStreakDeadline(model, now, &scheduled) && !scheduled);
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        NSArray *rows = @[@{@"chat": @"one", @"end": @(now + 30)}, @{@"chat": @"two", @"end": @(now + 60)}];
        LTStreakMute(prefs, @"a", rows, YES, now);
        assert(!LTClaimStreakReminder(prefs, @"a", @"one", now, now + 30));
        assert(LTClaimStreakReminder(prefs, @"b", @"one", now, now + 30));
        assert(LTStreakLedger(prefs, LTStreakMuteKey(@"a"), now + 30).count == 1);
        LTStreakMute(prefs, @"a", @[rows[0]], NO, now);
        assert(LTClaimStreakReminder(prefs, @"a", @"one", now, now + 30));
        LTStreakMute(prefs, @"a", @[rows[0]], YES, now);
        LTStreakMute(prefs, @"a", @[rows[0]], NO, now);
        assert(LTClaimStreakReminder(prefs, @"a", @"one", now + 1, now + 30));
        assert(!LTClaimStreakReminder(prefs, @"a", @"one", now + 2, now + 30));
        assert(!LTClaimStreakReminder(prefs, @"a", @"two", now, now + 60));
        assert(LTClaimStreakReminder(prefs, @"a", @"two", now + 60, now + 120));
        assert(!LTClaimStreakReminder(prefs, @"a", @"test", NAN, now + 120));
        assert(!LTClaimStreakReminder(prefs, @"a", @"test", now, INFINITY));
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
        NSDictionary *a = @{@"chat": @"a", @"end": @(now + 10)};
        NSDictionary *b = @{@"chat": @"b", @"end": @(now + 12)};
        NSDictionary *later = @{@"chat": @"b", @"end": @(now + 100)};
        NSDictionary *pool = @{@"a": a, @"b": b};
        NSArray *snapshot = LTActiveStreaks(pool, nil, now, 60);
        assert(LTRefreshStreaks(pool, nil, now + 1, 60, snapshot) == snapshot);
        assert(LTRefreshStreaks(pool, nil, now + 10, 60, snapshot).count == 1);
        NSArray *updated = LTRefreshStreaks(@{@"a": a, @"b": later}, nil, now, 120, snapshot);
        assert(updated != snapshot && updated.lastObject == later);
        assert([LTCurrentStreakRows(snapshot, updated) isEqual:@[a]]);
        assert(!LTCurrentStreakRows(snapshot, @[]).count);
    }
}
