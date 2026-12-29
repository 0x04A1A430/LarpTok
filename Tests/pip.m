#import "../Sources/Player/PictureInPicture.h"
#include <assert.h>

@interface LTPlayerFixture : NSObject
@property(nonatomic, strong) id currentPlayingAweme, dataServiceDelegate, model;
@property(nonatomic) _Bool isPictureInPictureSupportedPage, isSupportPip, isBanPictureinPictureInCases;
@property(nonatomic) _Bool isShortDramaPictureInPicturePage, isInsideRecorder, isPrepared;
@property(nonatomic) _Bool isCurrentStateCanPreparePictureInPicture, isCurrentStateCanStartPictureInPicture;
@property(nonatomic) _Bool isTrulyInPictureinPicture, isBackgroundPlayEnabled;
@property(nonatomic) NSUInteger preparations, starts, audioStarts;
@end
@implementation LTPlayerFixture
- (_Bool)pipPrepare { self.isPrepared = 1; return 1; }
- (void)prepareAutoStart { self.preparations++; }
- (void)startPictureInPicture { self.starts++; }
- (void)playInBackground { self.audioStarts++; }
@end

int main(void) {
    @autoreleasepool {
        LTPlayerFixture *manager = [LTPlayerFixture new], *component = [LTPlayerFixture new];
        id post = [NSObject new], next = [NSObject new];
        assert(!LTPlayerFlagOff(post, @"isInsideRecorder"));
        assert(!LTPlayerFlagOff(component, @"unavailable"));
        assert(!LTPlayerFlagOff(component, @"model"));
        component.currentPlayingAweme = post;
        manager.dataServiceDelegate = component;
        assert(!LTPreparePip(manager, component, post));
        component.isPictureInPictureSupportedPage = 1;
        component.isSupportPip = 1;
        assert(!LTPreparePip(manager, component, post));
        component.isCurrentStateCanPreparePictureInPicture = 1;
        assert(!LTPreparePip(manager, component, next));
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
        assert(!LTBackgroundPlay(component, post));
        component.isBackgroundPlayEnabled = 1;
        assert(!LTBackgroundPlay(component, next));
        assert(LTBackgroundPlay(component, post) && component.audioStarts == 1);
        assert(!LTPlayerAction(component, @"isPrepared"));
    }
}
