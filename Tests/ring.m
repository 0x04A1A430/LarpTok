#import "../Sources/Stories/Ring.h"
#include <assert.h>

@interface TestRingModel : NSObject
@property(nonatomic) NSUInteger businessTag, unviewedStoryCount;
@property(nonatomic, strong) id user, avatarViewModel;
@property(nonatomic, strong) id aweme, author, userStory;
@property(nonatomic, copy) NSArray *stories, *immutableStories, *items;
@property(nonatomic, copy) NSString *userID, *itemID;
@property(nonatomic) _Bool isStory;
@property(nonatomic, copy) NSDictionary *adapters;
@end
@implementation TestRingModel
@end

int main(void) {
    @autoreleasepool {
        assert(!LTRingRGB(0) && !LTRingRGB(-1) && !LTRingRGB(6));
        NSMutableSet *colors = [NSMutableSet set];
        for (NSInteger i = 1; i <= 5; i++) [colors addObject:@(LTRingRGB(i))];
        assert(colors.count == 5 && ![colors containsObject:@0]);
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        [prefs setInteger:3 forKey:@"larptok.story.ring"];
        LTRegisterRing(prefs);
        assert([prefs boolForKey:@"larptok.story.customRing"]);
        assert([prefs integerForKey:@"larptok.story.ringRGB"] == 0x995BFF);
        [prefs setInteger:0 forKey:@"larptok.story.ringRGB"];
        [prefs setBool:NO forKey:@"larptok.story.customRing"];
        LTRegisterRing(prefs);
        assert(![prefs boolForKey:@"larptok.story.customRing"]);
        assert(![prefs integerForKey:@"larptok.story.ringRGB"]);
        TestRingModel *owner = [TestRingModel new], *model = [TestRingModel new];
        TestRingModel *node = [TestRingModel new], *avatar = [TestRingModel new];
        assert(!LTUnseenStory(owner));
        model.user = [NSObject new];
        owner.user = model.user;
        owner.avatarViewModel = model;
        assert(!LTUnseenStory(owner));
        model.unviewedStoryCount = 1;
        assert(LTUnseenStory(owner));
        owner.user = [NSObject new];
        assert(!LTUnseenStory(owner));
        owner.user = model.user;
        model.unviewedStoryCount = NSNotFound;
        assert(!LTUnseenStory(owner));
        avatar.adapters = @{@1:owner};
        node.businessTag = 10;
        assert(!LTStoryAdapter(node, avatar, TestRingModel.class));
        owner.businessTag = 10;
        assert(LTStoryAdapter(node, avatar, TestRingModel.class) == owner);
        assert(!LTStoryAdapter(node, avatar, NSString.class));
        assert(!LTStoryAdapter(nil, avatar, TestRingModel.class));
        TestRingModel *author = [TestRingModel new], *first = [TestRingModel new], *second = [TestRingModel new];
        owner.user = model.user = author;
        author.userID = @"author";
        first.author = second.author = author;
        first.isStory = second.isStory = 1;
        first.itemID = @"first";
        second.itemID = @"second";
        model.unviewedStoryCount = 1;
        model.aweme = owner.aweme = first;
        assert(!LTRememberStory(prefs, @"account", @"first", 10));
        assert(LTLocalRingRemaining(owner, prefs, @"account", 11) == 86399);
        assert(!LTLocalRingRemaining(owner, prefs, @"other", 11));
        model.unviewedStoryCount = 2;
        assert(!LTLocalRingRemaining(owner, prefs, @"account", 11));
        first.userStory = node;
        node.stories = @[first, second];
        assert(!LTLocalRingRemaining(owner, prefs, @"account", 11));
        assert(!LTRememberStory(prefs, @"account", @"second", 12));
        assert(LTLocalRingRemaining(owner, prefs, @"account", 13) == 86397);
        assert(!LTLocalRingRemaining(owner, prefs, @"account", 86410));
        second.author = avatar;
        assert(!LTLocalRingRemaining(owner, prefs, @"account", 13));
        node.stories = @[first, first];
        assert(!LTLocalRingRemaining(owner, prefs, @"account", 13));
        second.author = author;
        node.stories = @[];
        node.immutableStories = @[first, second];
        assert(LTLocalRingRemaining(owner, prefs, @"account", 13) == 86397);
        node.immutableStories = nil;
        node.items = @[first, second];
        model.aweme = nil;
        assert(LTLocalRingRemaining(owner, prefs, @"account", 13) == 86397);
        node.stories = @[first];
        node.items = @[second];
        assert(LTLocalRingRemaining(owner, prefs, @"account", 13) == 86397);
        model.unviewedStoryCount = 1;
        assert(!LTMarkedRingRemaining(owner, @{@"first":@10}, 13));
        assert(LTResetStoryHistory(prefs, @"account", @"account"));
        assert(!LTLocalRingRemaining(owner, prefs, @"account", 13));
        node.items = nil;
        node.stories = nil;
    }
}
