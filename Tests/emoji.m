#import "../Sources/Chat/Emoji.h"
#include <assert.h>

@interface EmojiFixture : NSObject
@end
@implementation EmojiFixture
+ (id)bigEmojiFont { return @"large"; }
+ (id)textFontForBigEmoji:(_Bool)large { return large ? @"large" : @"body"; }
+ (_Bool)shouldShowBigEmojisWithoutBubbleForMessage:(id)message { return [message boolValue]; }
+ (id)awe_isBigEmojiCandidate:(id)message { return message; }
+ (void)awe_setEmojiTraits:(NSMutableArray *)events isBigEmojiCandidate:(_Bool)large
    isPureSameSystemEmoji:(_Bool)system isPureSameOfficialEmoji:(_Bool)official {
    [events addObject:@[@(large), @(system), @(official)]];
}
@end

int main(void) {
    @autoreleasepool {
        NSString *suite = NSUUID.UUID.UUIDString;
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
        assert(!LTInstallEmojiTraits(NSObject.class, prefs));
        assert(LTInstallEmojiTraits(EmojiFixture.class, prefs));
        assert(!LTInstallEmojiLayout(NSObject.class, NSObject.class, prefs));
        assert(LTInstallEmojiLayout(EmojiFixture.class, EmojiFixture.class, prefs));
        NSMutableArray *events = [NSMutableArray array];
        for (int i = 0; i < 24; i++) {
            BOOL enabled = i >= 8 && i < 16;
            [prefs setBool:enabled forKey:@"larptok.chat.smallEmoji"];
            assert([[EmojiFixture textFontForBigEmoji:YES] isEqual:(enabled ? @"body" : @"large")]);
            assert([[EmojiFixture textFontForBigEmoji:NO] isEqual:@"body"]);
            assert([[EmojiFixture bigEmojiFont] isEqual:(enabled ? @"body" : @"large")]);
            assert([EmojiFixture shouldShowBigEmojisWithoutBubbleForMessage:@YES] == !enabled);
            assert(![EmojiFixture shouldShowBigEmojisWithoutBubbleForMessage:@NO]);
            assert([[EmojiFixture awe_isBigEmojiCandidate:@YES] boolValue] == !enabled);
            assert(![EmojiFixture awe_isBigEmojiCandidate:nil]);
            [EmojiFixture awe_setEmojiTraits:events isBigEmojiCandidate:(i & 1)
                isPureSameSystemEmoji:(i & 2) isPureSameOfficialEmoji:(i & 4)];
            NSArray *expected = @[@(!enabled && (i & 1)), @((i & 2) != 0), @((i & 4) != 0)];
            assert([events.lastObject isEqual:expected]);
        }
        assert(events.count == 24);
        [prefs removePersistentDomainForName:suite];
    }
    return 0;
}
