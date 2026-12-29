#pragma once
#import "../ModelAccess.h"

// Missing getters must not be interpreted as a negative privacy flag.
static inline BOOL LTStoryFlagIsOff(id model, SEL selector) {
    Method getter = LTMethod(object_getClass(model), selector, "B16@0:8");
    return getter && !((_Bool (*)(id, SEL))method_getImplementation(getter))(model, selector);
}

static inline BOOL LTStoryUnavailable(id post) {
    return LTFlag(post, @"isStoryPublishing") || LTFlag(post, @"isStoryPublishFailed") ||
           LTFlag(post, @"isExpiredNow") || LTFlag(post, @"isExpired") || LTFlag(LTObject(post, @"status"), @"deleted");
}

static inline BOOL LTStoryIsPublic(id post) {
    if (![post isKindOfClass:NSClassFromString(@"AWEAwemeModel")] || LTStoryUnavailable(post)) return NO;
    id status = LTObject(post, @"status");
    for (NSString *flag in @[@"isPrivate", @"isNotPublic", @"isFriendVisible", @"deleted"]) {
        if (!LTStoryFlagIsOff(status, NSSelectorFromString(flag))) return NO;
    }
    return YES;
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
        LTStoryUnavailable(post))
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
    if (!LTStoryIsPublic(post)) return nil;
    // A group remains stable while playback advances between its children.
    // The press and release checks must refer to the displayed child.
    id current = LTObject(post, @"currentPlayingStory");
    if (!current || current == post) return post;
    return LTStoryIsPublic(current) && (LTFlag(current, @"isStory") || LTFlag(current, @"isTikTokStory")) ? current : nil;
}
