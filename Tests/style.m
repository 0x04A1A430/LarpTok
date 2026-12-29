#import "../Sources/Comments/Style.h"
#include <assert.h>

@interface StyleConfig : NSObject
@end
@implementation StyleConfig
+ (_Bool)cellSpacingAlignV1 { return 1; }
+ (_Bool)cellSpacingAlignV2 { return 0; }
+ (_Bool)fixCommentUserNameLabel { return 0; }
@end

@interface PartialConfig : NSObject
@end
@implementation PartialConfig
+ (_Bool)cellSpacingAlignV1 { return 1; }
@end

@interface StyleCell : NSObject
@property(nonatomic, strong) id commentModel;
@end
@implementation StyleCell
@end

@interface StyleModel : NSObject
@property(nonatomic) _Bool isSubComment;
@end
@implementation StyleModel
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        assert(!LTCommentSpacing(object_getClass(PartialConfig.class), prefs));
        assert(LTCommentSpacing(object_getClass(StyleConfig.class), prefs));
        assert([StyleConfig cellSpacingAlignV1] && ![StyleConfig cellSpacingAlignV2]);
        [prefs setBool:YES forKey:@"larptok.comments.typography"];
        assert([PartialConfig cellSpacingAlignV1]);
        assert(![StyleConfig cellSpacingAlignV1] && [StyleConfig cellSpacingAlignV2]);
        assert([StyleConfig fixCommentUserNameLabel]);
        [prefs setBool:NO forKey:@"larptok.comments.typography"];
        assert([StyleConfig cellSpacingAlignV1] && ![StyleConfig cellSpacingAlignV2]);
        assert(![StyleConfig fixCommentUserNameLabel]);
        StyleCell *cell = [StyleCell new];
        StyleModel *model = [StyleModel new];
        assert(LTCommentStyleForCell(cell, YES) == LTCommentPlain);
        cell.commentModel = model;
        assert(LTCommentStyleForCell(cell, YES) == LTCommentRoot);
        model.isSubComment = 1;
        assert(LTCommentStyleForCell(cell, YES) == LTCommentReply);
        assert(LTCommentStyleForCell(cell, NO) == LTCommentPlain);
        cell.commentModel = NSNull.null;
        assert(LTCommentStyleForCell(cell, YES) == LTCommentPlain);
    }
}
