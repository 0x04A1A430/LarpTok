#import "../Sources/Player/PictureInPicture.h"
#include <assert.h>

@interface LTAudioFixture : NSObject
@property(nonatomic, strong) id model;
@property(nonatomic, strong) id switchedPost;
@property(nonatomic) _Bool pauseBySingleClick, pauseByEarPhone, isPlaying, acceptsPlay;
@property(nonatomic) NSUInteger starts, restores, resumes;
@end
@implementation LTAudioFixture
- (void)playInBackground { self.starts++; }
- (void)playInForeground { self.restores++; }
- (_Bool)play {
    self.resumes++;
    if (self.switchedPost) self.model = self.switchedPost;
    return self.acceptsPlay;
}
@end

int main(void) {
    @autoreleasepool {
        LTAudioFixture *player = [LTAudioFixture new];
        id post = [NSObject new], next = [NSObject new];
        player.model = post;
        assert(!LTWantsBackgroundAudio(NO, NO, YES, NO, NO));
        assert(!LTWantsBackgroundAudio(NO, YES, NO, NO, NO));
        assert(LTWantsBackgroundAudio(NO, YES, YES, NO, NO));
        assert(LTWantsBackgroundAudio(YES, NO, NO, NO, NO));
        assert(!LTWantsBackgroundAudio(YES, YES, YES, YES, NO));
        assert(!LTWantsBackgroundAudio(YES, YES, YES, NO, YES));
        assert(!LTBackgroundPlay(player, next));
        player.pauseBySingleClick = 1;
        assert(!LTBackgroundPlay(player, post));
        player.pauseBySingleClick = 0;
        player.pauseByEarPhone = 1;
        assert(!LTBackgroundPlay(player, post));
        player.pauseByEarPhone = 0;
        assert(player.starts == 0);
        assert(!LTBackgroundPlay(player, post));
        assert(player.starts == 1 && player.restores == 1 && player.resumes == 1);
        player.acceptsPlay = 1;
        assert(LTBackgroundPlay(player, post) && player.resumes == 2);
        assert(LTRestoreVideo(player, post) && player.restores == 2);
        player.isPlaying = 1;
        assert(LTBackgroundPlay(player, post) && player.resumes == 2);
        player.isPlaying = 0;
        player.switchedPost = next;
        assert(!LTBackgroundPlay(player, post) && player.model == next && player.restores == 2);
        assert(!LTRestoreVideo(player, post) && player.restores == 2);
    }
}
