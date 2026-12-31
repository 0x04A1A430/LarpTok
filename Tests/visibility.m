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
        assert(LTTranslationOrigin(40, 78, 8, 108, NO) == 82);
        assert(isnan(LTTranslationOrigin(40, 78, 8, 99, NO)));
        assert(LTTranslationOrigin(38, 76, 8, 108, YES) == 16);
        assert(isnan(LTTranslationOrigin(29, 76, 8, 108, YES)));
        assert(isnan(LTTranslationOrigin(80, 80, 8, 320, NO)));
        assert(isnan(LTTranslationOrigin(20, NAN, 8, 320, NO)));
        id native = [NSMutableString stringWithString:@"Translate"];
        id action = [NSMutableString stringWithString:@"Translate"];
        NSArray *actions = LTTranslationActions(@[native], action, YES);
        assert(actions.count == 2 && actions.firstObject == native && actions.lastObject == action);
        assert(LTTranslationActions(actions, action, YES) == actions);
        NSArray *kept = LTTranslationActions(actions, action, NO);
        assert(kept.count == 1 && kept.firstObject == native);
        assert(!LTTranslationActions(@[action], action, NO));
        assert(LTTranslationActions(nil, action, YES).firstObject == action);
        CommentFixture *cell = [CommentFixture new];
        cell.isTranslatable = 1;
        assert(![cell shouldShowTranslateButton]);
        [prefs setBool:YES forKey:@"larptok.comments.translate"];
        assert([cell shouldShowTranslateButton]);
        assert(LTNativeTranslationAvailable(cell));
        cell.newLine = 1;
        assert(LTNativeTranslationAvailable(cell));
        assert(![cell shouldShowTranslateButton]);
        cell.newLine = 0;
        cell.isTranslateDNTMatched = 1;
        assert(![cell shouldShowTranslateButton]);
        cell.nativeButton = 1;
        assert([cell shouldShowTranslateButton]);
        assert(!LTNativeTranslationAvailable(cell));
        cell.nativeButton = 0;
        cell.isTranslatable = 0;
        cell.commentASRTranslatbale = 1;
        cell.shouldShowAudioASRView = 1;
        cell.asrText = @"transcript";
        assert(![cell shouldShowAudioTranslateButton]);
        cell.isTranslateDNTMatched = 0;
        assert([cell shouldShowAudioTranslateButton] && ![cell shouldShowTranslateButton]);
        assert(LTNativeTranslationAvailable(cell));
        cell.isAnyPartTranslating = 1;
        assert(!LTNativeTranslationAvailable(cell));
        assert(![cell shouldShowAudioTranslateButton]);
        cell.isAnyPartTranslating = 0;
        cell.shouldShowASRLoadingView = 1;
        assert(![cell shouldShowAudioTranslateButton]);
        cell.shouldShowASRLoadingView = 0;
        cell.asrText = @"  \n ";
        assert(![cell shouldShowAudioTranslateButton]);
        cell.asrText = @"transcript";
        cell.isTranslatable = 1;
        assert([cell shouldShowTranslateButton] && ![cell shouldShowAudioTranslateButton]);
        cell.nativeAudio = 1;
        assert(![cell shouldShowTranslateButton] && [cell shouldShowAudioTranslateButton]);
        cell.nativeAudio = 0;
        cell.isTranslatable = 0;
        assert([LTCommentTranslationSource(cell) isEqual:@"transcript"]);
        cell.commentASRTranslatbale = 0;
        assert([LTCommentTranslationSource(cell) isEqual:@"transcript"]);
        assert(!LTNativeTranslationAvailable(cell));
        cell.shouldShowASRLoadingView = 1;
        assert(!LTCommentTranslationSource(cell));
        cell.content = @"  Привет!\n";
        assert([LTCommentTranslationSource(cell) isEqual:@"Привет!"]);
        cell.newLine = 1;
        assert([LTCommentTranslationSource(cell) isEqual:@"Привет!"]);
        cell.newLine = 0;
        cell.shouldShowCommentTranslationLabel = 1;
        assert([LTCommentTranslationSource(cell) isEqual:@"Привет!"]);
        cell.shouldShowCommentTranslationLabel = 0;
        cell.isTranslateDNTMatched = 1;
        assert(!LTCommentTranslationSource(cell));
        cell.isTranslateDNTMatched = 0;
        cell.content = @"123 🙃";
        assert(!LTCommentTranslationSource(cell));
        cell.content = @"中文";
        assert([LTCommentTranslationSource(cell) isEqual:@"中文"]);
        cell.commentASRTranslatbale = 1;
        cell.shouldShowASRLoadingView = 0;
        [prefs setBool:NO forKey:@"larptok.comments.translate"];
        assert(![cell shouldShowAudioTranslateButton]);
    }
}
