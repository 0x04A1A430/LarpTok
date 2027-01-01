#import "../Sources/Chat/StreakAuto.h"
#include <assert.h>

@interface StreakFixture : NSObject
@property(nonatomic) NSInteger remindAtTime, endAtTime, selfTimestamp;
@property(nonatomic) NSInteger intervalSecondOfOneDay;
@property(nonatomic) _Bool validityPeriod;
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic) _Bool isFakeModel, isEmptyModel;
@property(nonatomic) _Bool enableStreak, enableStreakInlineMessage, enableStreakUnlockAnimation, enableStreakFromServer;
@end
@implementation StreakFixture
@end

static void checkRenewal(void) {
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
    NSInteger now = 1700000000, end = now + 3600;
    StreakFixture *model = [StreakFixture new];
    model.remindAtTime = now;
    model.endAtTime = end;
    model.intervalSecondOfOneDay = 86400;
    model.conversationID = @"chat";
    model.validityPeriod = 1;
    assert(!LTStreakNeedsMessage(model, @"chat", now, end)); // selfTimestamp is zero
    model.selfTimestamp = now - 86400;
    assert(LTStreakNeedsMessage(model, @"chat", now, end));
    assert(!LTStreakNeedsMessage(model, @"other", now, end));
    // Auto-renew opens as soon as the next day window starts, even if TikTok's
    // reminder banner is scheduled later in the window.
    model.remindAtTime = end - 1000;
    assert(LTStreakNeedsMessage(model, @"chat", end - 86400, end));
    assert(!LTStreakNeedsMessage(model, @"chat", end - 86401, end));
    assert(!LTStreakNeedsMessage(model, @"chat", end, end));
    assert(!LTStreakNeedsMessage(model, @"chat", now, end + 1));
    model.selfTimestamp = now - 20;
    assert(!LTStreakNeedsMessage(model, @"chat", now, end));
    model.selfTimestamp = now - 86400;
    model.validityPeriod = 0;
    assert(!LTStreakNeedsMessage(model, @"chat", now, end));
    model.validityPeriod = 1;
    assert(!LTStreakMessage(@"    ") && !LTStreakMessage(@"a\nb"));
    assert(!LTStreakMessage([@"x" stringByPaddingToLength:121 withString:@"x" startingAtIndex:0]));
    assert(LTSetStreakRule(prefs, @"me", @"chat", @"peer", @"  🔥 "));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"🔥", now, end));
    [prefs setBool:YES forKey:@"larptok.chat.streakAuto"];
    assert(!LTClaimStreakSend(prefs, @"other", @"chat", @"peer", @"🔥", now, end));
    assert(!LTClaimStreakSend(prefs, @"me", @"other", @"peer", @"🔥", now, end));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"other", @"🔥", now, end));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"old", now, end));
    [prefs setObject:@{@"enabled": @YES} forKey:LTChatKey];
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"🔥", now, end));
    [prefs removeObjectForKey:LTChatKey];
    assert(LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"🔥", now, end));
    assert(LTStreakSendClaimed(prefs, @"me", @"chat", end));
    assert(!LTStreakSendClaimed(prefs, @"me", @"chat", end + 1));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"🔥", now, end));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"🔥", now + 30, end));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"🔥", now + 86399, end));
    assert(LTSetStreakRule(prefs, @"me", @"chat", @"peer", nil));
    assert(!LTStreakRule(prefs, @"me", @"chat", @"peer"));
    assert(LTSetStreakRule(prefs, @"me", @"chat", @"peer", @"hi"));
    assert(LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"hi", now + 86399, end + 86400));
    assert(LTStreakSendClaimed(prefs, @"me", @"chat", end + 86400));
    assert(!LTStreakSendClaimed(prefs, @"me", @"chat", end));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"hi", now + 86400, end + 86400));
    assert(!LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"hi", now + 86500, end + 86400));
    assert(LTClaimStreakSend(prefs, @"me", @"chat", @"peer", @"hi", now + 90000, end + 2 * 86400));

    // Re-entry after an accepted send and the old live model must not resend.
    NSUserDefaults *retry = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
    [retry setBool:YES forKey:@"larptok.chat.streakAuto"];
    assert(LTSetStreakRule(retry, @"me", @"chat", @"peer", @"hi"));
    assert(LTClaimStreakSend(retry, @"me", @"chat", @"peer", @"hi", now, end));
    assert(LTStreakSendClaimed(retry, @"me", @"chat", end));
    assert(!LTClaimStreakSend(retry, @"me", @"chat", @"peer", @"hi", now + 1, end));
    assert(!LTClaimStreakSend(retry, @"me", @"chat", @"peer", @"hi", now + 30, end));

    // Persisted entries survive restarts but skip expired and locked chats.
    NSUserDefaults *store = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
    NSDictionary *row = @{@"title": @"@peer", @"chat": @"chat", @"end": @(end), @"peer": @"peer", @"start": @(now)};
    LTSaveStreakEntries(store, @"me", @{@"chat": row});
    assert([LTLoadStreakEntries(store, @"me", now)[@"chat"] isEqual:row]);
    assert(!LTLoadStreakEntries(store, @"me", end).count);
    [store setObject:@{@"enabled": @YES, @"selected": @YES, @"entries": @[@"chat"]} forKey:LTChatKey];
    assert(!LTLoadStreakEntries(store, @"me", now).count);
    [store removeObjectForKey:LTChatKey];
    LTSaveStreakEntries(store, @"me", @{});
    assert(![store dictionaryForKey:LTStreakEntriesKey(@"me")]);
}

int main(void) {
    @autoreleasepool {
        checkRenewal();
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
        assert(LTEnableStreakUI(StreakFixture.class, prefs));
        assert(!model.enableStreak && !model.enableStreakInlineMessage);
        [prefs setBool:YES forKey:@"larptok.chat.showStreak"];
        assert(model.enableStreak && model.enableStreakInlineMessage && model.enableStreakUnlockAnimation);
        assert(!model.enableStreakFromServer);
        [prefs setBool:NO forKey:@"larptok.chat.showStreak"];
        assert(!model.enableStreak && !model.enableStreakInlineMessage && !model.enableStreakUnlockAnimation);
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
        NSDictionary *first = @{@"chat": @"x", @"start": @(now + 5), @"end": @(now + 30)};
        NSDictionary *group = @{@"chat": @"y", @"start": @(now + 15), @"end": @(now + 60)};
        NSMutableDictionary *queued = [@{@"x": first, @"y": group} mutableCopy];
        assert(LTPruneStreaks(queued, nil, now) == now + 5);
        assert(!LTActiveStreaks(queued, nil, now, 86400).count);
        assert(LTStreakRows(queued, nil, now, 86400, nil, YES).count == 2);
        assert(!LTClaimStreakRows(prefs, @"c", queued.allValues, now).count);
        assert(LTPruneStreaks(queued, nil, now + 5) == now + 15);
        assert(LTActiveStreaks(queued, nil, now + 5, 86400).firstObject == first);
        // Returning from background after both deadlines have entered the reminder window.
        assert(!LTPruneStreaks(queued, nil, now + 16));
        assert(LTClaimStreakRows(prefs, @"c", queued.allValues, now + 16).count == 2);
        assert(!LTClaimStreakRows(prefs, @"c", queued.allValues, now + 17).count);
        LTStreakMute(prefs, @"d", @[group], YES, now + 17);
        assert([LTClaimStreakRows(prefs, @"d", queued.allValues, now + 17) isEqual:@[first]]);
        NSDictionary *locked = @{@"enabled": @YES, @"selected": @YES, @"entries": @[@"y"]};
        assert(!LTPruneStreaks(queued, locked, now + 18) && !queued[@"y"]);
        assert(!LTPruneStreaks(queued, nil, now + 30) && !queued.count);
        queued[@"x"] = first;
        assert(!LTPruneStreaks(queued, @{@"enabled": @YES}, now) && !queued.count);
        queued[@"x"] = @{@"start": @(now + 20), @"end": @(now + 10)};
        assert(!LTPruneStreaks(queued, nil, now) && !queued.count);
    }
}
