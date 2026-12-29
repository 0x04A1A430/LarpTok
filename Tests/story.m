#import "../Sources/Stories/StoryModel.h"
#import "../Sources/Stories/Seen.h"
#import "../Sources/Stories/Ring.h"
#import "../Sources/Stories/Report.h"
#include <assert.h>

// Use the arm64 iOS "B" getter encoding even on Intel macOS.
@interface LTStoryFixture : NSObject
@property(nonatomic, copy) NSString *userID;
@property(nonatomic) NSUInteger unviewedStoryCount;
@property(nonatomic, strong) id user, avatarViewModel, aweme;
@property(nonatomic, copy) NSArray *stories;
@property(nonatomic) _Bool isPrivate, isNotPublic, isFriendVisible, deleted, isDraggingInProgress;
@property(nonatomic, strong) id currentDisplayingAweme, dataService, collectionViewService;
@end
@implementation LTStoryFixture
@end

@interface AWEAwemeModel : NSObject
@property(nonatomic, strong) id status;
@property(nonatomic, weak) id author, userStory, currentPlayingStory;
@property(nonatomic, copy) NSString *itemID;
@property(nonatomic) _Bool isStory, hasViewedBefore, isExpiredNow;
@end
@implementation AWEAwemeModel
@end

@interface LTReportFixture : NSObject
@property(nonatomic) NSInteger sent, local, retries;
@property(nonatomic, strong) id item, author, unlocked;
@end
@implementation LTReportFixture
- (void)reportMarkRead:(id)item { self.sent++; self.item = item; }
- (void)retryReportMarkReadIfNeeded:(id)item { self.sent++; self.item = item; }
- (void)markStoryReaded:(id)item { self.local++; self.item = item; }
- (void)_reportStoryRead:(id)item authorID:(id)author unlocked:(id)flag retryCnt:(NSInteger)count {
    self.sent++;
    self.item = item;
    self.author = author;
    self.unlocked = flag;
    self.retries = count;
}
@end

static void checkReports(void) {
    __block BOOL blocked = YES;
    assert(!LTBindStoryReports(NSObject.class, ^BOOL{ return YES; }));
    assert(LTBindStoryReports(LTReportFixture.class, ^BOOL{ return blocked; }));
    LTReportFixture *fixture = [LTReportFixture new];
    id item = [NSObject new], author = [NSObject new], flag = [NSObject new];
    [fixture reportMarkRead:item];
    [fixture retryReportMarkReadIfNeeded:item];
    [fixture _reportStoryRead:item authorID:author unlocked:flag retryCnt:2];
    [fixture markStoryReaded:item];
    assert(fixture.sent == 0 && fixture.local == 1);
    blocked = NO;
    [fixture reportMarkRead:item];
    [fixture retryReportMarkReadIfNeeded:item];
    [fixture _reportStoryRead:item authorID:author unlocked:flag retryCnt:2];
    assert(fixture.sent == 3 && fixture.item == item && fixture.author == author);
    assert(fixture.unlocked == flag && fixture.retries == 2);
    blocked = YES;
    [fixture retryReportMarkReadIfNeeded:item];
    assert(fixture.sent == 3);
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        assert(LTStoryVisitForItem(@"a", @"1", nil, nil, YES, NO) == LTStoryVisitNew);
        assert(LTStoryVisitForItem(@"a", @"1", @"a", @"1", NO, NO) == LTStoryVisitCurrent);
        assert(LTStoryVisitForItem(@"a", @"1", @"a", @"1", YES, NO) == LTStoryVisitNew);
        assert(LTStoryVisitForItem(@"a", @"1", @"a", @"1", YES, YES) == LTStoryVisitCurrent);
        assert(LTStoryVisitForItem(@"a", @"2", @"a", @"1", YES, YES) == LTStoryVisitNew);
        assert(LTStoryVisitForItem(@"b", @"1", @"a", @"1", YES, NO) == LTStoryVisitHidden);
        assert(LTStoryVisitForItem(nil, @"1", @"a", @"1", NO, NO) == LTStoryVisitHidden);
        assert(!LTRecordStoryPreview(prefs, @"preview", @"preview", @"story", 10));
        [prefs setBool:YES forKey:@"larptok.story.localSeen"];
        assert(LTStoryLocalOnly(prefs));
        [prefs setBool:NO forKey:@"larptok.story.localSeen"];
        assert(!LTStoryLocalOnly(prefs));
        [prefs setBool:YES forKey:@"larptok.story.noReport"];
        assert(LTStoryLocalOnly(prefs));
        [prefs setBool:YES forKey:@"larptok.story.localSeen"];
        assert(LTStoryLocalOnly(prefs));
        [prefs setBool:NO forKey:@"larptok.story.noReport"];
        assert(!LTRecordStoryPreview(prefs, @"preview", @"other", @"story", 10));
        assert(!LTRecordStoryPreview(prefs, @"preview", @"preview", nil, 10));
        assert(LTRecordStoryPreview(prefs, @"preview", @"preview", @"story", 11));
        assert(!LTRecordStoryPreview(prefs, @"preview", @"preview", @"story", 12));
        assert(LTStoryRemainingForItem(prefs, @"preview", @"story", 12) == 86399);
        assert(!LTStoryRemainingForItem(prefs, @"other", @"story", 12));
        assert(!LTResetStoryHistory(prefs, @"preview", @"other"));
        assert(LTStoryRemainingForItem(prefs, @"preview", @"story", 12));
        assert(LTResetStoryHistory(prefs, @"preview", @"preview"));
        assert(!LTStoryRemainingForItem(prefs, @"preview", @"story", 12));
        assert(!LTRememberStory(prefs, nil, @"1", 50));
        assert(!LTRememberStory(prefs, @"a", @"1", 50));
        assert(!LTRememberStory(prefs, @"b", @"1", 51));
        assert(LTRememberStory(prefs, @"a", @"1", 52));
        assert(!LTRememberStory(prefs, @"a", @"2", 53));
        assert(!LTRememberStory(prefs, @"a", @"1", 86450));
        assert(!LTRememberStory(prefs, @"a", @"1", 42));
        assert(!LTRememberStory(prefs, @"0", @"1", 42));
        assert(!LTRememberStory(prefs, @"a", @"1", NAN));
        assert(!LTStoryRemainingForItem(prefs, @"a", @"1", 41));
        assert(LTStoryRemainingForItem(prefs, @"a", @"1", 43) == 86399);
        NSMutableDictionary *full = [NSMutableDictionary dictionary];
        for (NSInteger i = 1; i <= 512; i++) full[@(i).stringValue] = @42;
        full[@"1"] = @40;
        [prefs setObject:full forKey:LTSeenKey(@"full")];
        assert(LTRememberStory(prefs, @"full", @"1", 42));
        assert(LTStoryRemainingForItem(prefs, @"full", @"1", 42) == 86398);
        assert(!LTRememberStory(prefs, @"full", @"new", 42));
        assert(!LTStoryRemainingForItem(prefs, @"full", @"1", 42));
        assert([prefs dictionaryForKey:LTSeenKey(@"full")].count == 512);
        assert(LTRememberStory(prefs, @"full", @"new", 42));
        LTStoryFixture *controller = [LTStoryFixture new];
        LTStoryFixture *collection = [LTStoryFixture new];
        LTStoryFixture *data = [LTStoryFixture new];
        LTStoryFixture *flags = [LTStoryFixture new];
        AWEAwemeModel *post = [AWEAwemeModel new];
        data.currentDisplayingAweme = post;
        controller.dataService = data;
        post.status = flags;
        assert(!LTCurrentPublicStory(controller));
        controller.collectionViewService = collection;
        post.status = nil;
        assert(!LTCurrentPublicStory(controller));
        post.status = [NSObject new];
        assert(!LTCurrentPublicStory(controller));
        post.status = flags;
        assert(LTCurrentPublicStory(controller) == post);
        post.itemID = @"first";
        assert(!LTDisplayedStoryIdentifier(controller));
        post.isStory = YES;
        for (NSString *key in @[@"isPrivate", @"isNotPublic", @"isFriendVisible", @"deleted"]) {
            [flags setValue:@YES forKey:key];
            assert(!LTCurrentPublicStory(controller));
            if ([key isEqual:@"deleted"]) assert(!LTDisplayedStoryIdentifier(controller));
            else assert([LTDisplayedStoryIdentifier(controller) isEqual:@"first"]);
            [flags setValue:@NO forKey:key];
        }
        collection.isDraggingInProgress = YES;
        assert(!LTCurrentPublicStory(controller));
        assert(!LTDisplayedStoryIdentifier(controller));
        collection.isDraggingInProgress = NO;
        controller.dataService = nil;
        collection.dataService = data;
        assert(LTCurrentPublicStory(controller) == post);
        AWEAwemeModel *second = [AWEAwemeModel new];
        second.isStory = YES;
        second.itemID = @"second";
        post.currentPlayingStory = second;
        assert(!LTCurrentPublicStory(controller));
        second.status = flags;
        assert(LTCurrentPublicStory(controller) == second);
        assert([LTDisplayedStoryIdentifier(controller) isEqual:@"second"]);
        second.isExpiredNow = YES;
        assert(!LTCurrentPublicStory(controller));
        assert(!LTDisplayedStoryIdentifier(controller));
        second.isExpiredNow = NO;
        LTStoryFixture *avatar = [LTStoryFixture new], *model = [LTStoryFixture new], *author = [LTStoryFixture new];
        author.userID = @"author";
        avatar.avatarViewModel = model;
        avatar.user = model.user = author;
        model.unviewedStoryCount = 1;
        model.aweme = post;
        post.author = second.author = author;
        post.userStory = collection;
        collection.stories = @[post, second];
        assert(!LTRememberStory(prefs, @"viewer", @"second", 100));
        assert(!LTLocalRingRemaining(avatar, prefs, @"viewer", 101));
        post.hasViewedBefore = YES;
        assert(LTLocalRingRemaining(avatar, prefs, @"viewer", 101) == 86399);
        assert(!LTLocalRingRemaining(avatar, prefs, @"other", 101));
        model.unviewedStoryCount = 2;
        assert(!LTLocalRingRemaining(avatar, prefs, @"viewer", 101));
        model.unviewedStoryCount = 1;
        post.hasViewedBefore = NO;
        post.isExpiredNow = YES;
        assert(LTLocalRingRemaining(avatar, prefs, @"viewer", 101) == 86399);
        LTPruneStoryHistory(prefs, @"viewer", 86500);
        assert(![prefs dictionaryForKey:LTSeenKey(@"viewer")]);
        assert(!LTLocalRingRemaining(avatar, prefs, @"viewer", 86500));
        data.currentDisplayingAweme = [NSObject new];
        assert(!LTCurrentPublicStory(controller));
        data.currentDisplayingAweme = nil;
        assert(!LTCurrentPublicStory(controller));
        checkReports();
    }
}
