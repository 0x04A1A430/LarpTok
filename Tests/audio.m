#import "../Sources/Player/PictureInPicture.h"
#include <assert.h>

@interface LTAudioFixture : NSObject
@property(nonatomic, strong) id model;
@property(nonatomic) _Bool isScreenLocked, isInPictureInPicture, isBackgroundPlayEnabled;
@property(nonatomic) NSUInteger starts;
@end
@implementation LTAudioFixture
- (void)playInBackground { self.starts++; }
@end

int main(void) {
    @autoreleasepool {
        LTAudioFixture *manager = [LTAudioFixture new], *player = [LTAudioFixture new];
        id post = [NSObject new], next = [NSObject new];
        player.model = post;
        player.isBackgroundPlayEnabled = 1;
        assert(!LTScreenOffAudio(manager, player, post));
        assert(!LTScreenOffAudio(next, player, post));
        manager.isScreenLocked = 1;
        manager.isInPictureInPicture = 1;
        assert(!LTScreenOffAudio(manager, player, post));
        manager.isInPictureInPicture = 0;
        assert(!LTScreenOffAudio(manager, player, next));
        player.isBackgroundPlayEnabled = 0;
        assert(!LTScreenOffAudio(manager, player, post));
        player.isBackgroundPlayEnabled = 1;
        assert(player.starts == 0);
        assert(LTScreenOffAudio(manager, player, post) && player.starts == 1);
    }
}
