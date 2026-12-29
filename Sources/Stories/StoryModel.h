#pragma once
#import "../ModelAccess.h"

// Missing getters must not be interpreted as a negative privacy flag.
static inline BOOL LTStoryFlagIsOff(id model, SEL selector) {
    Method getter = LTMethod(object_getClass(model), selector, "B16@0:8");
    return getter && !((_Bool (*)(id, SEL))method_getImplementation(getter))(model, selector);
}

// For local labels only. Return an identifier, never a post usable by export actions.
static inline NSString *LTDisplayedStoryIdentifier(id controller) {
    id collection = LTObject(controller, @"collectionViewService");
    if (!LTStoryFlagIsOff(collection, NSSelectorFromString(@"isDraggingInProgress"))) return nil;
    id service = LTObject(controller, @"dataService") ?: LTObject(collection, @"dataService");
    Class cls = NSClassFromString(@"AWEAwemeModel");
    id displayed = LTObject(service, @"currentDisplayingAweme");
    if (![displayed isKindOfClass:cls]) return nil;
    id post = LTObject(displayed, @"currentPlayingStory") ?: displayed;
    if (![post isKindOfClass:cls] || !(LTFlag(post, @"isStory") || LTFlag(post, @"isTikTokStory")) ||
        LTFlag(post, @"isStoryPublishing") || LTFlag(post, @"isStoryPublishFailed") ||
        LTFlag(post, @"isExpiredNow") || LTFlag(post, @"isExpired") || LTFlag(LTObject(post, @"status"), @"deleted"))
        return nil;
    id item = LTObject(post, @"itemID");
    return [item isKindOfClass:NSString.class] ? [item copy] : nil;
}

static inline id LTCurrentPublicStory(id controller) {
    id collection = LTObject(controller, @"collectionViewService");
    if (!LTStoryFlagIsOff(collection, NSSelectorFromString(@"isDraggingInProgress"))) return nil;
    id service = LTObject(controller, @"dataService") ?: LTObject(collection, @"dataService");
    id post = LTObject(service, @"currentDisplayingAweme");
    if (![post isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) return nil;
    id status = LTObject(post, @"status");
    for (NSString *name in @[@"isPrivate", @"isNotPublic", @"isFriendVisible", @"deleted"]) {
        if (!LTStoryFlagIsOff(status, NSSelectorFromString(name))) return nil;
    }
    return post;
}
