#import "../Sources/Player/PictureInPicture.h"
#include <assert.h>

@interface LTPlayerFixture : NSObject
@property(nonatomic, strong) id currentPlayingAweme, dataServiceDelegate, model;
@property(nonatomic, strong) id switchedPost;
@property(nonatomic, copy) NSString *itemID;
@property(nonatomic) _Bool isPipSystemVersionSupported, isScreenLocked, ttkFeedPictureInPictureSettings;
@property(nonatomic) _Bool p_isPipEffectivelyOpen, isInPictureInPicture;
@property(nonatomic) _Bool isPictureInPictureSupportedPage, isSupportPip, isBanPictureinPictureInCases;
@property(nonatomic) _Bool isShortDramaPictureInPicturePage, isInsideRecorder, isPrepared;
@property(nonatomic) _Bool isCurrentStateCanPreparePictureInPicture, isCurrentStateCanStartPictureInPicture;
@property(nonatomic) _Bool isTrulyInPictureinPicture, pauseBySingleClick, pauseByEarPhone, isPlaying;
@property(nonatomic) NSUInteger preparations, starts, audioStarts;
@end
@implementation LTPlayerFixture
- (_Bool)pipPrepare {
    self.isPrepared = 1;
    if (self.switchedPost) self.currentPlayingAweme = self.switchedPost;
    return 1;
}
- (void)prepareAutoStart { self.preparations++; }
- (void)startPictureInPicture { self.starts++; }
- (void)playInBackground { self.audioStarts++; }
- (void)playInForeground {}
- (_Bool)play { return 0; }
- (_Bool)pause { self.isPlaying = 0; return 1; }
@end

int main(void) {
    @autoreleasepool {
        LTPlayerFixture *manager = [LTPlayerFixture new], *component = [LTPlayerFixture new];
        id post = [NSObject new], next = [NSObject new];
        assert(!LTPlaybackMatches(nil, nil));
        assert(!LTPlaybackMatches(manager, component));
        manager.itemID = component.itemID = @"0";
        assert(!LTPlaybackMatches(manager, component));
        manager.itemID = component.itemID = @"4711";
        assert(LTPlaybackMatches(manager, component));
        component.itemID = @"4712";
        assert(!LTPlaybackMatches(manager, component));
        assert(!LTShouldArmPip(manager, component, YES, YES));
        manager.isPipSystemVersionSupported = 1;
        assert(!LTShouldArmPip(manager, component, NO, YES));
        assert(LTShouldArmPip(manager, component, YES, NO));
        component.p_isPipEffectivelyOpen = 1;
        assert(!LTShouldArmPip(manager, component, NO, NO));
        assert(LTShouldArmPip(manager, component, NO, YES));
        component.p_isPipEffectivelyOpen = 0;
        manager.ttkFeedPictureInPictureSettings = 1;
        assert(LTShouldArmPip(manager, component, NO, YES));
        manager.isScreenLocked = 1;
        assert(!LTShouldArmPip(manager, component, YES, YES));
        manager.isScreenLocked = 0;
        assert(!LTPlayerFlagOff(post, @"isInsideRecorder"));
        assert(!LTPlayerFlagOff(component, @"unavailable"));
        assert(!LTPlayerFlagOff(component, @"model"));
        component.currentPlayingAweme = post;
        manager.dataServiceDelegate = component;
        assert(LTPipInactive(manager, manager));
        assert(!LTPipInactive(manager, nil));
        assert(!LTPipInactive(nil, manager));
        assert(LTPipIdleForAudio(manager, manager, component, post));
        assert(!LTPipIdleForAudio(manager, manager, component, next));
        assert(!LTPipIdleForAudio(post, manager, component, post));
        assert(!LTPipIdleForAudio(manager, manager, nil, post));
        manager.isInPictureInPicture = 1;
        assert(!LTPipInactive(manager, manager));
        assert(!LTPipIdleForAudio(manager, manager, component, post));
        manager.isInPictureInPicture = 0;
        manager.isTrulyInPictureinPicture = 1;
        assert(!LTPipInactive(manager, manager));
        assert(!LTPipIdleForAudio(manager, manager, component, post));
        manager.isTrulyInPictureinPicture = 0;
        assert(!LTPreparePip(manager, component, post));
        component.isPictureInPictureSupportedPage = 1;
        component.isSupportPip = 1;
        assert(!LTPreparePip(manager, component, post));
        component.isCurrentStateCanPreparePictureInPicture = 1;
        assert(!LTPreparePip(manager, component, next));
        component.switchedPost = next;
        assert(!LTPreparePip(manager, component, post) && manager.preparations == 0);
        component.switchedPost = nil;
        component.currentPlayingAweme = post;
        component.isPrepared = 0;
        assert(LTPreparePip(manager, component, post));
        assert(component.isPrepared && manager.preparations == 1);
        assert(!LTStartPip(manager, component, post));
        component.isCurrentStateCanStartPictureInPicture = 1;
        component.isShortDramaPictureInPicturePage = 1;
        assert(!LTStartPip(manager, component, post));
        component.isShortDramaPictureInPicturePage = 0;
        component.isBanPictureinPictureInCases = 1;
        assert(!LTStartPip(manager, component, post));
        component.isBanPictureinPictureInCases = 0;
        manager.isTrulyInPictureinPicture = 1;
        assert(!LTStartPip(manager, component, post));
        manager.isTrulyInPictureinPicture = 0;
        manager.dataServiceDelegate = nil;
        assert(!LTStartPip(manager, component, post));
        manager.dataServiceDelegate = component;
        assert(!LTStartPip(manager, component, next));
        assert(LTStartPip(manager, component, post) && manager.starts == 1);
        component.model = post;
        component.pauseBySingleClick = 1;
        assert(!LTBackgroundPlay(component, post));
        component.pauseBySingleClick = 0;
        component.isPlaying = 1;
        assert(!LTBackgroundPlay(component, next));
        assert(LTBackgroundPlay(component, post) && component.audioStarts == 1);
        assert(!LTPlayerAction(component, @"isPrepared"));
    }
}
