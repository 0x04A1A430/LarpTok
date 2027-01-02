#import "../Sources/Comments/Style.h"
#include <assert.h>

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
