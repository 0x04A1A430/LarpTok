#import "../Sources/Post/ExternalLinks.h"
#import "../Sources/Post/Embed.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSString *expected = @"https://www.tiktok.com/player/v1/6718335390845095173";
        assert([LTPlayerLink(@"https://www.tiktok.com/@a.b/video/6718335390845095173?x=3#t") isEqual:expected]);
        assert([LTPlayerLink(@"https://tiktok.com/@a_b/photo/6718335390845095173/") isEqual:expected]);
        assert(!LTPlayerLink(nil));
        for (NSString *invalid in @[@"https://vm.tiktok.com/short", @"https://www.tiktok.com/@a/video/0",
            @"https://www.tiktok.com/@a/video/123%2F4", @"https://www.tiktok.com/@a/video/123/4",
            @"https://tiktok.com.example/@a/video/123", @"https://tiktok.com@other.example/@a/video/123",
            @"https://tiktok.com/@a/music/123", @"http://www.tiktok.com/@a/video/123"]) {
            assert(!LTPlayerLink(invalid));
        }
        assert(LTExternalProfileURL(@"https://www.instagram.com/test.user/"));
        assert(LTExternalProfileURL([NSURL URLWithString:@"https://x.com/test_user"]));
        assert(LTExternalProfileURL(@"https://youtube.com/@test_user"));
        assert(LTExternalProfileURL(@"https://www.youtube.com/channel/UC1234567890123456789012"));
        assert(!LTExternalProfileURL(NSNull.null));
        for (NSString *value in @[@"http://x.com/test", @"https://x.com/intent", @"https://x.com/LOGIN/",
            @"https://youtube.com/watch?v=1", @"https://x.com/test?token=x", @"https://x.com/test#fragment",
            @"https://x.com:443/test", @"https://user@x.com/test", @"https://x.com@localhost/test",
            @"https://instagram.com/accounts/login/", @"https://www.instagram.com/checkout",
            @"https://x.com/i/authorize", @"https://x.com/test%2Flogin", @"https://x.com/test\n",
            @"https://x.com.example/test", @"https://localhost/test", @"https://tiktok.com/@test",
            @"https://instagram.com/..", @"https://youtube.com/channel/UC123", @"file:///test"]) {
            assert(!LTExternalProfileURL(value));
        }
    }
}
