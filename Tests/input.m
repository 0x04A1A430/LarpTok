#import "../Sources/Comments/Input.h"
#include <assert.h>

@interface InputFixture : NSObject
@property(nonatomic) NSUInteger limit;
@property(nonatomic) _Bool visible;
@property(nonatomic) _Bool generated, replyToTako;
@property(nonatomic, copy) NSArray *replyComments;
@property(nonatomic, copy) NSArray *commentArray;
@end
@implementation InputFixture
- (_Bool)hasCommentPanelBtn { return self.visible; }
- (_Bool)shouldShowTextExceedLimitHint { return self.visible; }
- (_Bool)showTwoLinesAsKeyBoardRaised { return self.visible; }
+ (_Bool)isTakoGeneratedComment:(InputFixture *)comment { return comment.generated; }
@end

static void checkReplyFilter(NSUserDefaults *prefs) {
    Class cls = InputFixture.class;
    assert(!LTFilterTakoReplies(cls, @"visible", cls, cls, prefs));
    assert(!LTFilterTakoReplies(cls, @"commentArray", cls, NSObject.class, prefs));
    assert(LTFilterTakoReplies(cls, @"commentArray", cls, cls, prefs));
    assert(LTFilterTakoReplies(cls, @"replyComments", cls, cls, prefs));
    InputFixture *response = [InputFixture new], *person = [InputFixture new], *bot = [InputFixture new];
    bot.generated = 1;
    person.replyToTako = 1;
    NSArray *all = @[bot, person, NSNull.null, bot];
    response.commentArray = all;
    person.replyComments = @[bot];
    assert([response.commentArray isEqual:all]);
    [prefs setBool:YES forKey:@"larptok.comments.hideAI"];
    NSArray *expected = @[person, NSNull.null];
    assert([response.commentArray isEqual:expected]);
    assert(!person.replyComments.count && !bot.replyComments);
    [prefs setBool:NO forKey:@"larptok.comments.hideAI"];
    assert([response.commentArray isEqual:all] && person.replyComments.firstObject == bot);
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        checkReplyFilter(prefs);
        assert(LTConfigureLongEditor(InputFixture.class, prefs));
        assert(!LTLongCommentLimit(InputFixture.class, @"visible", prefs));
        assert(LTLongCommentLimit(InputFixture.class, @"limit", prefs));
        assert(LTReplyButton(InputFixture.class, prefs));
        InputFixture *input = [InputFixture new];
        input.limit = 150;
        assert(![input shouldShowTextExceedLimitHint] && ![input showTwoLinesAsKeyBoardRaised]);
        assert(input.limit == 150 && ![input hasCommentPanelBtn]);
        [prefs setBool:YES forKey:@"larptok.comments.longInput"];
        assert(input.limit == 2200);
        assert([input shouldShowTextExceedLimitHint] && [input showTwoLinesAsKeyBoardRaised]);
        input.limit = 4000;
        assert(input.limit == 4000);
        input.limit = 0;
        assert(!input.limit);
        input.limit = 500;
        [prefs setBool:NO forKey:@"larptok.comments.longInput"];
        assert(input.limit == 500);
        assert(![input shouldShowTextExceedLimitHint] && ![input showTwoLinesAsKeyBoardRaised]);
        for (NSString *key in @[@"larptok.comments.replyPost", @"larptok.comments.replyStory"]) {
            [prefs setBool:YES forKey:key];
            assert([input hasCommentPanelBtn]);
            [prefs setBool:NO forKey:key];
            assert(![input hasCommentPanelBtn]);
        }
        input.visible = 1;
        assert([input hasCommentPanelBtn]);
    }
}
