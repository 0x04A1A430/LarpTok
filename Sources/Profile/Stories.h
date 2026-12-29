#pragma once
#import "../Stories/StoryModel.h"
#import "../Post/VideoSource.h"
#import "../Feed/UploadDate.h"

static inline NSArray<NSURL *> *LTProfileStoryURLs(id post, NSString *owner) {
    if (![owner isKindOfClass:NSString.class] || !owner.length || [owner isEqual:@"0"] ||
        ![post isKindOfClass:NSClassFromString(@"AWEAwemeModel")] ||
        ![owner isEqual:LTObject(LTObject(post, @"author"), @"userID")] ||
        !LTFlag(post, @"isStory") || !LTStoryFlagIsOff(post, NSSelectorFromString(@"disableDownload")) ||
        !LTStoryFlagIsOff(post, NSSelectorFromString(@"preventDownload"))) return nil;
    NSDate *created = LTUploadDate(LTObject(post, @"createTime"));
    if (!created || created.timeIntervalSinceNow > 0 || created.timeIntervalSinceNow <= -86400) return nil;
    id status = LTObject(post, @"status");
    for (NSString *flag in @[@"isPrivate", @"isNotPublic", @"isFriendVisible", @"deleted"]) {
        if (!LTStoryFlagIsOff(status, NSSelectorFromString(flag))) return nil;
    }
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
    id root = LTObject(avatar, @"aweme");
    id collection = LTObject(root, @"userStory");
    NSMutableArray *stories = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (id list in @[LTObject(collection, @"stories") ?: @[], LTObject(collection, @"items") ?: @[],
                      root ? @[root] : @[]]) {
        if (![list isKindOfClass:NSArray.class]) continue;
        for (id post in list) {
            NSString *key = LTObject(post, @"itemID");
            if (![key isKindOfClass:NSString.class] || !key.length || [seen containsObject:key] ||
                !LTProfileStoryURLs(post, owner).count) continue;
            [stories addObject:post];
            [seen addObject:key];
        }
    }
    return stories;
}
