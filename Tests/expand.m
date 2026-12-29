#import "../Sources/Comments/Expand.h"
#include <assert.h>

@interface LTReplyFixture : NSObject
@property(nonatomic, strong) id subCommentInfo;
@property(nonatomic, copy) NSArray *subComments;
@property(nonatomic) _Bool shouldExpandWhenTapped, canExpand, isLoading, isPreLoading;
@end
@implementation LTReplyFixture @end

int main(void) {
    @autoreleasepool {
        LTReplyFixture *footer = [LTReplyFixture new], *info = [LTReplyFixture new];
        footer.subCommentInfo = info;
        info.canExpand = YES;
        assert(!LTCanExpandReplies(footer, info, nil));
        footer.shouldExpandWhenTapped = YES;
        assert(LTCanExpandReplies(footer, info, nil));
        assert(!LTCanExpandReplies(footer, info, @0));
        info.subComments = @[@"reply"];
        assert(LTCanExpandReplies(footer, info, @0));
        assert(!LTCanExpandReplies(footer, info, @1));
        assert(!LTCanExpandReplies(footer, info, @2));
        info.isLoading = YES;
        assert(!LTCanExpandReplies(footer, info, @0));
        info.isLoading = NO;
        footer.subCommentInfo = nil;
        assert(!LTCanExpandReplies(footer, info, @0));
    }
}
