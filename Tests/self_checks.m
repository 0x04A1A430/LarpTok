#import "../Sources/Runtime/SelfChecks.h"
#import "../Sources/Runtime/Host.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSDictionary *host = @{@"CFBundleExecutable": @"TikTok"};
        assert(LTIsTikTokHost(@"/Payload/TikTok.app", host));
        assert(!LTIsTikTokHost(@"/Payload/TikTok.app/PlugIns/Widget.appex", host));
        assert(!LTIsTikTokHost(@"Other.app", @{@"CFBundleExecutable": @"Other"}));
        assert(!LTIsTikTokHost(@"TikTok.app", @{@"CFBundleExecutable": @"TikTok", @"NSExtension": @{}}));
        NSString *names = @"feed.ads feed.shared feed.words feed.authors feed.countries feed.ranges feed.reposts feed.refresh "
                           @"glass.layout glass.icons glass.switch glass.visibility glass.video "
                           @"chat.lock chat.session chat.receipts chat.streaks privacy.tabs "
                           @"stories.expiry stories.seen voice.clip voice.size region.mode region.flag "
                           @"comments.pages comments.replies media.format media.filename links.routes links.frames "
                           @"app.limits app.accent app.version";
        NSArray *expected = [names componentsSeparatedByString:@" "];
        NSDictionary *checks = LTAlgorithmChecks();
        assert(checks.count == expected.count);
        assert([[NSSet setWithArray:checks.allKeys] isEqualToSet:[NSSet setWithArray:expected]]);
        for (NSString *key in expected) {
            if (![checks[key] isEqual:@YES]) NSLog(@"Failed self-check %@", key);
            assert([checks[key] isEqual:@YES]);
        }
        assert([checks isEqual:LTAlgorithmChecks()]);
    }
}
