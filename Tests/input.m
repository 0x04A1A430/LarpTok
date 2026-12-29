#import "../Sources/Comments/Input.h"
#include <assert.h>

@interface InputFixture : NSObject
@property(nonatomic) NSUInteger limit;
@property(nonatomic) _Bool visible;
@end
@implementation InputFixture
- (_Bool)hasCommentPanelBtn { return self.visible; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        assert(!LTLongCommentLimit(InputFixture.class, @"visible", prefs));
        assert(LTLongCommentLimit(InputFixture.class, @"limit", prefs));
        assert(LTReplyButton(InputFixture.class, prefs));
        InputFixture *input = [InputFixture new];
        input.limit = 150;
        assert(input.limit == 150 && ![input hasCommentPanelBtn]);
        [prefs setBool:YES forKey:@"larptok.comments.longInput"];
        assert(input.limit == 2200);
        input.limit = 4000;
        assert(input.limit == 4000);
        input.limit = 0;
        assert(!input.limit);
        input.limit = 500;
        [prefs setBool:NO forKey:@"larptok.comments.longInput"];
        assert(input.limit == 500);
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
