#import "../Sources/Comments/Input.h"
#include <assert.h>
#import "../Sources/Feed/Tako.h"

@interface InputFixture : NSObject
@property(nonatomic) NSUInteger limit;
@property(nonatomic) NSInteger maxInputCount;
@property(nonatomic) _Bool visible;
@property(nonatomic) _Bool generated, replyToTako;
@property(nonatomic) NSInteger isTakoGenerated;
@property(nonatomic, copy) NSArray *replies;
@property(nonatomic, copy) NSArray *replyComments;
@property(nonatomic, copy) NSArray *commentArray;
@end
@implementation InputFixture
- (_Bool)hasCommentPanelBtn { return self.visible; }
- (_Bool)shouldShowTextExceedLimitHint { return self.visible; }
- (_Bool)showTwoLinesAsKeyBoardRaised { return self.visible; }
+ (_Bool)isTakoGeneratedComment:(InputFixture *)comment { return comment.generated; }
@end

@interface EntranceFixture : NSObject
@end
@implementation EntranceFixture
- (_Bool)shouldShowTakoEntranceForGeneralCondition { return 1; }
- (_Bool)shouldShowTakoEntranceWithAwemeModel:(id)model referString:(id)ref playlistPreviousPage:(id)page { return 1; }
- (_Bool)shouldShowTakoSmartSearchEntranceWith:(id)context { return 1; }
+ (_Bool)shouldShowTikBotButtonWithModel:(id)post context:(id)context { return 1; }
- (NSInteger)shouldShowTakoInboxEntrance { return 7; }
+ (_Bool)takoEntranceHideFeed { return 0; }
@end

@interface EntryChild : EntranceFixture
@end
@implementation EntryChild
@end

@interface BannerFixture : NSObject
@property(nonatomic, getter=isHidden) _Bool hidden;
@property(nonatomic, strong) id model;
@end
@implementation BannerFixture
- (void)updateDataWithViewModel:(id)model { self.model = model; }
@end

static void checkBannerReuse(void) {
    assert(!LTTakoBanner(NSObject.class, InputFixture.class));
    assert(LTTakoBanner(BannerFixture.class, InputFixture.class));
    BannerFixture *banner = [BannerFixture new];
    id bot = [InputFixture new], ordinary = [NSObject new];
    [banner updateDataWithViewModel:bot];
    assert(banner.hidden && banner.model == bot);
    banner.hidden = false;
    assert(banner.hidden);
    [banner updateDataWithViewModel:ordinary];
    assert(!banner.hidden && banner.model == ordinary);
    [banner updateDataWithViewModel:bot];
    banner.hidden = true;
    [banner updateDataWithViewModel:ordinary];
    assert(banner.hidden);
    banner.hidden = false;
    assert(!banner.hidden);
}

static void checkTako(void) {
    EntranceFixture *parent = [EntranceFixture new];
    EntryChild *child = [EntryChild new];
    checkBannerReuse();
    assert(LTTakoPair(object_getClass(EntryChild.class), @"shouldShowTikBotButtonWithModel:context:"));
    assert(![EntryChild shouldShowTikBotButtonWithModel:nil context:nil]);
    assert([EntranceFixture shouldShowTikBotButtonWithModel:nil context:nil]);
    assert(!LTTakoServiceGates(Nil));
    assert(!LTTakoContext(EntryChild.class, @"shouldShowTakoEntranceForGeneralCondition"));
    assert(LTTakoServiceGates(EntryChild.class));
    assert(![child shouldShowTakoEntranceForGeneralCondition]);
    assert(![child shouldShowTakoEntranceWithAwemeModel:nil referString:nil playlistPreviousPage:nil]);
    assert(![child shouldShowTakoSmartSearchEntranceWith:nil]);
    assert([child shouldShowTakoInboxEntrance] == 7);
    assert([parent shouldShowTakoEntranceForGeneralCondition]);
    assert([parent shouldShowTakoEntranceWithAwemeModel:nil referString:nil playlistPreviousPage:nil]);
    assert(LTTakoFlag(object_getClass(EntryChild.class), @"takoEntranceHideFeed", YES));
    assert([EntryChild takoEntranceHideFeed] && ![EntranceFixture takoEntranceHideFeed]);
}

static void checkReplyFilter(void) {
    Class cls = InputFixture.class;
    assert(!LTFilterTakoReplies(cls, @"visible", cls, cls));
    assert(!LTFilterTakoReplies(cls, @"commentArray", NSObject.class, NSObject.class));
    assert(LTFilterTakoReplies(cls, @"replies", cls, Nil));
    assert(LTFilterTakoReplies(cls, @"commentArray", cls, cls));
    assert(LTFilterTakoReplies(cls, @"replyComments", cls, cls));
    InputFixture *response = [InputFixture new], *person = [InputFixture new], *bot = [InputFixture new];
    bot.generated = 1;
    person.replyToTako = 1;
    InputFixture *tagged = [InputFixture new];
    tagged.isTakoGenerated = 1;
    person.isTakoGenerated = -1;
    response.replies = @[tagged, person];
    NSArray *all = @[bot, person, NSNull.null, bot];
    response.commentArray = all;
    person.replyComments = @[bot];
    assert([response.replies isEqual:@[person]]);
    tagged.isTakoGenerated = 2;
    assert(response.replies.count == 2);
    tagged.isTakoGenerated = 1;
    NSArray *expected = @[person, NSNull.null];
    assert([response.commentArray isEqual:expected]);
    assert(!person.replyComments.count && !bot.replyComments);
    assert(all.count == 4 && all.firstObject == bot);
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        checkTako();
        checkReplyFilter();
        assert(LTConfigureLongEditor(InputFixture.class, prefs));
        assert(!LTLongCommentLimit(InputFixture.class, @"visible", prefs));
        assert(LTLongCommentLimit(InputFixture.class, @"limit", prefs));
        assert(LTLongCommentLimit(InputFixture.class, @"maxInputCount", prefs));
        assert(LTReplyButton(InputFixture.class, prefs));
        InputFixture *input = [InputFixture new];
        input.limit = 150;
        input.maxInputCount = 150;
        assert(input.maxInputCount == 150);
        assert(![input shouldShowTextExceedLimitHint] && ![input showTwoLinesAsKeyBoardRaised]);
        assert(input.limit == 150 && ![input hasCommentPanelBtn]);
        [prefs setBool:YES forKey:@"larptok.comments.longInput"];
        assert(input.limit == 2200);
        assert(input.maxInputCount == 2200);
        input.maxInputCount = -1;
        assert(input.maxInputCount == -1);
        input.maxInputCount = 0;
        assert(input.maxInputCount == 0);
        input.maxInputCount = 3000;
        assert(input.maxInputCount == 3000);
        input.maxInputCount = 500;
        input.limit = NSUIntegerMax;
        assert(input.limit == NSUIntegerMax);
        assert([input shouldShowTextExceedLimitHint] && [input showTwoLinesAsKeyBoardRaised]);
        input.limit = 4000;
        assert(input.limit == 4000);
        input.limit = 0;
        assert(!input.limit);
        input.limit = 500;
        [prefs setBool:NO forKey:@"larptok.comments.longInput"];
        assert(input.limit == 500);
        assert(input.maxInputCount == 500);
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
