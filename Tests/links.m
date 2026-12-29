#import "../Sources/Post/ExternalLinks.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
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
