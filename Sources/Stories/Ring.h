#pragma once
#import "../ModelAccess.h"
#import "Seen.h"

static inline unsigned LTRingRGB(NSInteger choice) {
    static const unsigned palette[] = {0, 0xFF397E, 0x00CDBF, 0x995BFF, 0xFF871F, 0x25C86A};
    return choice > 0 && choice < (NSInteger)(sizeof(palette) / sizeof(*palette)) ? palette[choice] : 0;
}

static inline void LTRegisterRing(NSUserDefaults *prefs) {
    unsigned legacy = LTRingRGB([prefs integerForKey:@"larptok.story.ring"]);
    [prefs registerDefaults:@{@"larptok.story.customRing": @(legacy != 0),
                              @"larptok.story.ringRGB": @(legacy ?: 0xAD0001)}];
}

static inline BOOL LTRingNumber(id target, NSString *name, NSUInteger *result) {
    SEL sel = NSSelectorFromString(name);
    Method getter = LTMethod(object_getClass(target), sel, "Q16@0:8");
    if (!getter) return NO;
    *result = ((NSUInteger(*)(id,SEL))method_getImplementation(getter))(target, sel);
    return YES;
}

static inline BOOL LTUnseenStory(id owner) {
    id model = LTObject(owner, @"avatarViewModel");
    id user = LTObject(owner, @"user");
    if (!user || LTObject(model, @"user") != user) return NO;
    NSUInteger count = 0;
    return LTRingNumber(model, @"unviewedStoryCount", &count) && count > 0 && count != NSNotFound;
}

// A single local view must never dim a ring that also represents another unseen story.
static inline NSTimeInterval LTLocalRingRemaining(id owner, NSUserDefaults *prefs, NSString *account, NSTimeInterval now) {
    if (!LTStoryIdentifier(account) || !LTUnseenStory(owner)) return 0;
    id model = LTObject(owner, @"avatarViewModel");
    id post = LTObject(model, @"aweme");
    NSString *user = LTObject(LTObject(owner, @"user"), @"userID");
    NSUInteger count = 0;
    if (!post || !LTStoryIdentifier(user) || !LTRingNumber(model, @"unviewedStoryCount", &count)) return 0;
    id source = LTObject(owner, @"aweme");
    if (source && source != post) return 0;
    id group = LTObject(post, @"userStory");
    NSArray *stories = LTObject(group, @"stories") ?: LTObject(group, @"immutableStories");
    if (!stories && (LTFlag(post, @"isStory") || LTFlag(post, @"isTikTokStory"))) stories = @[post];
    if (![stories isKindOfClass:NSArray.class] || stories.count < count || stories.count > 512) return 0;
    NSDictionary *saved = [prefs dictionaryForKey:LTSeenKey(account)];
    if (!saved.count) return 0;
    NSTimeInterval remaining = 86400;
    NSMutableSet *identifiers = [NSMutableSet set];
    for (id story in stories) {
        if (LTFlag(story, @"isExpiredNow") || LTFlag(story, @"isExpired") ||
            LTFlag(LTObject(story, @"status"), @"deleted")) continue;
        NSString *item = LTObject(story, @"itemID");
        if (!LTStoryIdentifier(item) || !(LTFlag(story, @"isStory") || LTFlag(story, @"isTikTokStory")) ||
            ![user isEqual:LTObject(LTObject(story, @"author"), @"userID")]) return 0;
        // An already watched item is not part of TikTok's remaining count.
        // If the flags conflict with the count, leave the original ring intact.
        if (LTFlag(story, @"hasViewedBefore")) continue;
        NSTimeInterval time = LTStoryRemaining(saved[item], now);
        if (!time) return 0;
        remaining = MIN(remaining, time);
        [identifiers addObject:item];
    }
    return identifiers.count >= count ? remaining : 0;
}

// Other avatar badges (including live broadcasts) use the same ring view.
static inline id LTStoryAdapter(id node, id avatar, Class storyClass) {
    NSUInteger tag;
    NSDictionary *adapters = LTObject(avatar, @"adapters");
    if (![adapters isKindOfClass:NSDictionary.class] || !LTRingNumber(node, @"businessTag", &tag)) return nil;
    for (id adapter in adapters.allValues) {
        NSUInteger candidate;
        if ([adapter isKindOfClass:storyClass] && LTRingNumber(adapter, @"businessTag", &candidate) &&
            candidate == tag) return adapter;
    }
    return nil;
}
