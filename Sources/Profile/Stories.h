#pragma once
#import "../Stories/StoryModel.h"
#import "../Stories/Seen.h"
#import "../Post/VideoSource.h"
#import "../Feed/UploadDate.h"

static inline NSArray<NSURL *> *LTProfileStoryURLs(id post, NSString *owner) {
    if (!LTStoryIdentifier(owner) || !LTStoryIsPublic(post) || !LTStoryIdentifier(LTObject(post, @"itemID")) ||
        ![owner isEqual:LTObject(LTObject(post, @"author"), @"userID")] ||
        !(LTFlag(post, @"isStory") || LTFlag(post, @"isTikTokStory")) ||
        !LTStoryFlagIsOff(post, NSSelectorFromString(@"disableDownload")) ||
        !LTStoryFlagIsOff(post, NSSelectorFromString(@"preventDownload"))) return nil;
    NSDate *created = LTUploadDate(LTObject(post, @"createTime"));
    if (!created || created.timeIntervalSinceNow > 0 || created.timeIntervalSinceNow <= -86400) return nil;
    BOOL preferOriginal = [NSUserDefaults.standardUserDefaults boolForKey:@"larptok.media.original"];
    if (!LTFlag(post, @"isStoryPhoto")) {
        NSURL *url = (preferOriginal ? LTOriginalMedia(post, nil) : nil) ?:
            LTMediaURL(LTObject(LTObject(post, @"video"), @"downloadURL"));
        return url ? @[url] : nil;
    }
    NSArray *photos = LTObject(LTObject(post, @"photoAlbum"), @"photos");
    if (![photos isKindOfClass:NSArray.class] || !photos.count) return nil;
    NSMutableArray *urls = [NSMutableArray array];
    for (id photo in photos) {
        NSURL *url = (preferOriginal ? LTOriginalMedia(post, photo) : nil) ?:
            LTMediaURL(LTObject(photo, @"userWatermarkedPhotoURL"));
        if (!url) return nil;
        [urls addObject:url];
    }
    return urls;
}

static inline NSArray *LTProfileStories(id avatar, NSString *owner) {
    id root = LTObject(avatar, @"aweme") ?: LTObject(LTObject(avatar, @"avatarViewModel"), @"aweme");
    id collection = LTObject(root, @"userStory");
    NSMutableArray *stories = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (id list in @[LTObject(collection, @"stories") ?: LTObject(collection, @"immutableStories") ?: @[],
                      LTObject(collection, @"items") ?: @[],
                      root ? @[root] : @[]]) {
        if (![list isKindOfClass:NSArray.class]) continue;
        for (id post in list) {
            NSString *key = LTObject(post, @"itemID");
            if (!LTStoryIdentifier(key) || [seen containsObject:key] ||
                !LTProfileStoryURLs(post, owner).count) continue;
            [stories addObject:post];
            [seen addObject:key];
        }
    }
    return stories;
}
