#import "../Sources/Player/PictureInPicture.h"
#include <assert.h>

@interface LTAudioFixture : NSObject
@property(nonatomic, strong) id model;
@property(nonatomic, strong) id switchedPost;
@property(nonatomic) _Bool pauseBySingleClick, pauseByEarPhone, isPlaying, acceptsPlay;
@property(nonatomic) NSUInteger starts, restores, resumes, pauses;
@end
@implementation LTAudioFixture
- (void)playInBackground { self.starts++; }
- (void)playInForeground { self.restores++; }
- (_Bool)pause {
    self.pauses++;
    self.isPlaying = 0;
    if (self.switchedPost) self.model = self.switchedPost;
    return 1;
}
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
        assert(!LTWantsBackgroundAudio(NO, NO, NO, NO));
        assert(LTWantsBackgroundAudio(YES, NO, NO, NO));
        assert(!LTWantsBackgroundAudio(YES, YES, NO, NO));
        assert(!LTWantsBackgroundAudio(YES, NO, YES, NO));
        assert(!LTWantsBackgroundAudio(YES, NO, NO, YES));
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
        player.isPlaying = 1;
        assert(!LTEndBackgroundAudio(player, post, YES) && player.pauses == 0);
        player.switchedPost = nil;
        assert(LTEndBackgroundAudio(player, next, NO) && player.pauses == 0 && player.restores == 3);
        assert(LTEndBackgroundAudio(player, next, YES) && player.pauses == 1 && player.restores == 4);
        player.isPlaying = 1;
        player.switchedPost = post;
        assert(!LTEndBackgroundAudio(player, next, YES) && player.pauses == 2 && player.restores == 4);
    }
}
