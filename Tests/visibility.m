#import "../Sources/Runtime/Visibility.h"
#import "../Sources/Comments/Translate.h"
#include <assert.h>

@interface VisibilityFixture : NSObject @end
@implementation VisibilityFixture
- (_Bool)requestMountView { return 1; }
- (_Bool)canShow { return 1; }
+ (_Bool)gesture { return 0; }
- (int)other { return 7; }
@end

@interface CaptionFixture : VisibilityFixture @end
@implementation CaptionFixture @end

@interface CommentFixture : NSObject
@property(nonatomic) _Bool isTranslatable, isTranslateDNTMatched, isAnyPartTranslating, nativeButton, newLine;
@property(nonatomic) _Bool nativeAudio, commentASRTranslatbale, shouldShowAudioASRView, shouldShowASRLoadingView;
@property(nonatomic, copy) NSString *asrText;
@property(nonatomic, copy) NSString *content;
@property(nonatomic) _Bool shouldShowCommentTranslationLabel;
@end
@implementation CommentFixture
- (id)commentModel { return self; }
- (id)audioModel { return self; }
- (_Bool)shouldShowAudioTranslateButton { return self.nativeAudio; }
- (_Bool)commentTextTranslatable { return 1; }
- (_Bool)shouldShowTranslateButton { return self.nativeButton; }
- (_Bool)shouldShowTranslateNewLineButton { return ![self shouldShowTranslateButton] && self.newLine; }
- (void)didTapTranslateButton {}
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        VisibilityFixture *view = [VisibilityFixture new];
        Class cls = VisibilityFixture.class;
        assert(!LTDisableLabelMount(NSObject.class));
        assert(LTDisableLabelMount(CaptionFixture.class));
        assert(![[CaptionFixture new] requestMountView]);
        assert([view requestMountView]);
        assert(!LTOverrideFlag(cls, @"missing", @"hide.survey", NO, prefs));
        assert(!LTOverrideFlag(cls, @"other", @"hide.survey", NO, prefs));
        assert(LTOverrideFlag(cls, @"canShow", @"hide.survey", NO, prefs));
        assert(LTOverrideFlag(object_getClass(cls), @"gesture", @"display.pullCamera", YES, prefs));
        assert([view canShow] && ![VisibilityFixture gesture]);
        [prefs setBool:YES forKey:@"larptok.hide.survey"];
        assert(![view canShow] && ![VisibilityFixture gesture]);
        [prefs setBool:YES forKey:@"larptok.display.pullCamera"];
        [prefs setBool:NO forKey:@"larptok.hide.survey"];
        assert([view canShow] && [VisibilityFixture gesture] && [view other] == 7);
        assert(LTInstallCommentTranslation(CommentFixture.class, prefs));
        CommentFixture *cell = [CommentFixture new];
        cell.isTranslatable = 1;
        assert(![cell shouldShowTranslateButton]);
        [prefs setBool:YES forKey:@"larptok.comments.translate"];
        // Our custom button was removed; TikTok's native button must stay visible.
        cell.nativeButton = 1;
        assert([cell shouldShowTranslateButton]);
        cell.nativeAudio = 1;
        assert([cell shouldShowAudioTranslateButton]);
        cell.nativeButton = 0;
        cell.nativeAudio = 0;
        cell.isTranslateDNTMatched = 1;
        assert(![cell shouldShowTranslateButton]);
        cell.isTranslateDNTMatched = 0;
        cell.isTranslatable = 0;
        cell.commentASRTranslatbale = 1;
        cell.shouldShowAudioASRView = 1;
        cell.asrText = @"transcript";
        assert(![cell shouldShowAudioTranslateButton] && ![cell shouldShowTranslateButton]);
        cell.isAnyPartTranslating = 1;
        assert(![cell shouldShowAudioTranslateButton]);
        cell.isAnyPartTranslating = 0;
        cell.shouldShowASRLoadingView = 1;
        assert(![cell shouldShowAudioTranslateButton]);
        cell.shouldShowASRLoadingView = 0;
        cell.asrText = @"  \n ";
        assert(![cell shouldShowAudioTranslateButton]);
        cell.asrText = @"transcript";
        cell.isTranslatable = 1;
        assert(![cell shouldShowTranslateButton] && ![cell shouldShowAudioTranslateButton]);
        cell.isTranslatable = 0;
        [prefs setBool:NO forKey:@"larptok.comments.translate"];
        cell.nativeButton = 1;
        cell.nativeAudio = 1;
        assert([cell shouldShowTranslateButton] && [cell shouldShowAudioTranslateButton]);
    }
}
