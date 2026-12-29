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
        LTReplyBudget budget = {0};
        for (int i = 0; i < 12; i++) assert(LTReplyWait(&budget, i) == 0);
        assert(LTReplyWait(&budget, 12) == 48);
        assert(LTReplyWait(&budget, 59) == 1);
        assert(LTReplyWait(&budget, 60) == 0);
        assert(LTReplyWait(&budget, 60) == 1);
        assert(LTReplyWait(&budget, 61) == 0);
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
        assert(LTRepliesLoading(footer, info));
        assert(!LTCanExpandReplies(footer, info, @0));
        info.isLoading = NO;
        info.isPreLoading = YES;
        assert(LTRepliesLoading(footer, info));
        assert(!LTCanExpandReplies(footer, info, @0));
        info.isPreLoading = NO;
        footer.isLoading = YES;
        assert(LTRepliesLoading(footer, info));
        assert(!LTCanExpandReplies(footer, info, @0));
        footer.isLoading = NO;
        assert(!LTRepliesLoading(footer, info));
        footer.subCommentInfo = [LTReplyFixture new];
        assert(!LTCanExpandReplies(footer, info, @0));
        footer.subCommentInfo = nil;
        assert(!LTCanExpandReplies(footer, info, @0));
    }
}
