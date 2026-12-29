#import "../Sources/API/EventBuffer.h"
#include <assert.h>
#import "../Sources/Runtime/Launch.h"

static void testLaunch(void) {
    LTLaunch state = {0};
    LTRequest(&state, 40, true);
    LTRequest(&state, 1, true);
    assert(!LTArm(&state, false));
    assert(LTArm(&state, true));
    assert(!LTArm(&state, true));
    assert(LTNext(&state, false) == -1);
    assert(LTArm(&state, true));
    assert(LTNext(&state, true) == 1);
    assert(LTClaim(&state, 1));
    assert(!LTClaim(&state, 1));
    LTRequest(&state, 1, true);
    assert(LTArm(&state, true));
    LTRequest(&state, 40, false);
    assert(LTNext(&state, true) == -1);
    assert(!LTArm(&state, true));
    LTRequest(&state, 40, true);
    assert(LTClaim(&state, 40));
    assert(!LTArm(&state, true));
}

static void testBuffer(void) {
    LTEventBuffer buffer = {0};
    NSMutableDictionary *keys = [NSMutableDictionary dictionary];
    assert(!LTAccumulate(&buffer, keys, @"media.failed", 0, 0));
    assert(LTAccumulate(&buffer, keys, @"chat.lock", -1, 0));
    for (int i = 0; i < 10000; i++) {
        assert(LTAccumulate(&buffer, keys, @"chat.lock", 1, 0));
        assert(!LTAccumulate(&buffer, keys, @"internal.testError", 1, 0));
    }
    NSDictionary *stats = LTBufferSnapshot(&buffer, keys, NO);
    assert([stats[@"counts"][@"[error] media.failed"] isEqual:@0]);
    assert([stats[@"counts"][@"[error] internal.testError"] isEqual:@10000]);
    assert([stats[@"missing"] isEqual:@[@"[call] chat.lock"]]);
    assert([stats[@"recent"] count] == 2);
    NSDictionary *api = LTBufferSnapshot(&buffer, keys, YES);
    assert([api isEqual:@{@"chat.lock": @10000}]);
    for (NSUInteger i = 0; i < 20; i++)
        LTAccumulate(&buffer, keys, [NSString stringWithFormat:@"test.%lu", (unsigned long)i], 1, 0);
    LTAccumulate(&buffer, keys, @"startup.ready", 1, 0);
    assert(buffer.length == LTTraceRate + 1);
    assert([[LTBufferSnapshot(&buffer, keys, NO)[@"recent"] lastObject] isEqual:@"+0s [call] startup.ready"]);
    for (NSUInteger i = 1; i <= 100; i++) LTAccumulate(&buffer, keys, @"chat.lock", 1, i);
    NSArray *recent = LTBufferSnapshot(&buffer, keys, NO)[@"recent"];
    assert(recent.count == 64 && [recent.firstObject isEqual:@"+37s [call] chat.lock"]);
    assert([recent.lastObject isEqual:@"+100s [call] chat.lock"]);
    LTAccumulate(&buffer, keys, @"chat.lock", NSIntegerMax, 100);
    assert([LTBufferSnapshot(&buffer, keys, YES)[@"chat.lock"] integerValue] == NSIntegerMax);
    for (NSUInteger i = keys.count; i <= LTKeyLimit; i++)
        LTAccumulate(&buffer, keys, [NSString stringWithFormat:@"more.%lu", (unsigned long)i], 1, 101);
    assert(keys.count == LTKeyLimit && buffer.dropped == 1);
    assert(LTAccumulate(&buffer, keys, @"chat.lock", -1, 102));
    assert([LTBufferSnapshot(&buffer, keys, YES)[@"chat.lock"] integerValue] == -1);
}

int main(void) {
    @autoreleasepool {
        testLaunch();
        testBuffer();
        NSDictionary *counts = @{@"player.pipStarted": @1, @"media.failed": @2, @"media.photos": @0,
            @"chat.lock": @(-1), @"media.filesCancelled": @1, @"private.text": @5};
        assert(!LTEventPayload(counts, @"invalid", @"18", @"48", @"1"));
        assert(!LTEventPayload(@{@"private": @1}, @"abc01234", @"18", @"48", @"1"));
        NSData *bytes = LTEventPayload(counts, @"abc01234", @"18.1", @"48.3.0", @"0.1.0");
        assert(bytes.length && bytes.length < 4000);
        NSDictionary *payload = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL];
        NSArray *expected = @[@[@"chat.lock", @"missing", @1], @[@"media.failed", @"error", @2],
                              @[@"media.filesCancelled", @"cancel", @1], @[@"player.pipStarted", @"ok", @1]];
        assert([payload[@"events"] isEqual:expected]);
        assert([LTLogVersion(@"18.1\nsecret") isEqual:@"0"]);
        assert([LTEventKind(@"menu.accountTap") isEqual:@"call"]);
        assert([LTEventKind(@"chat.readNowRequested") isEqual:@"call"]);
        assert([LTEventKind(@"chat.readAll.refreshed") isEqual:@"ok"]);
        assert([LTEventKind(@"chat.readAll.unverified") isEqual:@"error"]);
        assert([LTEventKind(@"player.audioStarted") isEqual:@"ok"]);
        assert([LTEventKind(@"player.audioRestoreError") isEqual:@"error"]);
        assert([LTEventKind(@"player.audioFailed") isEqual:@"error"]);
        assert([LTEventKind(@"profile.editBackground") isEqual:@"call"]);
        assert([LTEventKind(@"chat.replyReadRequested") isEqual:@"call"]);
        assert([LTEventKind(@"profile.followPage") isEqual:@"call"]);
        assert([LTEventKind(@"voice.imported") isEqual:@"ok"]);
        assert([LTEventKind(@"voice.restoreError") isEqual:@"error"]);
        assert([LTEventKind(@"batches.cleanupError") isEqual:@"error"]);
        assert(!LTEventKind(@"voice.filename"));
    }
    return 0;
}
