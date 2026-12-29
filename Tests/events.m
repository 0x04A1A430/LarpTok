#import "../Sources/API/Events.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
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
