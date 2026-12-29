#import "../Sources/Stories/StoryModel.h"
#import "../Sources/Stories/Seen.h"
#include <assert.h>

// Use the arm64 iOS "B" getter encoding even on Intel macOS.
@interface LTStoryFixture : NSObject
@property(nonatomic) _Bool isPrivate, isNotPublic, isFriendVisible, deleted, isDraggingInProgress;
@property(nonatomic, strong) id currentDisplayingAweme, dataService, collectionViewService;
@end
@implementation LTStoryFixture
@end

@interface AWEAwemeModel : NSObject
@property(nonatomic, strong) id status;
@end
@implementation AWEAwemeModel
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        assert(!LTRecordStoryPreview(prefs, @"preview", @"preview", @"story", 10));
        [prefs setBool:YES forKey:@"larptok.story.localSeen"];
        assert(!LTRecordStoryPreview(prefs, @"preview", @"other", @"story", 10));
        assert(!LTRecordStoryPreview(prefs, @"preview", @"preview", nil, 10));
        assert(LTRecordStoryPreview(prefs, @"preview", @"preview", @"story", 11));
        assert(!LTRecordStoryPreview(prefs, @"preview", @"preview", @"story", 12));
        assert(LTStoryRemainingForItem(prefs, @"preview", @"story", 12) == 86399);
        assert(!LTStoryRemainingForItem(prefs, @"other", @"story", 12));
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
        [prefs setObject:full forKey:LTSeenKey(@"full")];
        assert(!LTRememberStory(prefs, @"full", @"new", 42));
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
        for (NSString *key in @[@"isPrivate", @"isNotPublic", @"isFriendVisible", @"deleted"]) {
            [flags setValue:@YES forKey:key];
            assert(!LTCurrentPublicStory(controller));
            [flags setValue:@NO forKey:key];
        }
        collection.isDraggingInProgress = YES;
        assert(!LTCurrentPublicStory(controller));
        collection.isDraggingInProgress = NO;
        controller.dataService = nil;
        collection.dataService = data;
        assert(LTCurrentPublicStory(controller) == post);
        data.currentDisplayingAweme = [NSObject new];
        assert(!LTCurrentPublicStory(controller));
        data.currentDisplayingAweme = nil;
        assert(!LTCurrentPublicStory(controller));
    }
}
