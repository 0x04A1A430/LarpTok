#pragma once
#import "../ModelAccess.h"
#import "Locations.h"
#import "Rules.h"

static inline NSString *LTFeedIdentifier(id value) {
    if ([value isKindOfClass:NSNumber.class]) value = [value stringValue];
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 20) return nil;
    for (NSUInteger i = 0; i < [value length]; ++i) {
        unichar c = [value characterAtIndex:i];
        if (c < '0' || c > '9' || (!i && c == '0')) return nil;
    }
    return value;
}

static inline BOOL LTFeedRepost(id item, id author) {
    NSString *owner = LTFeedIdentifier(LTObject(author, @"userID"));
    if (!owner) return NO;
    // isRepost alone checks awemeType == 13. A social feed can instead carry
    // the original video and identify the reposter in the recall metadata.
    NSString *source = LTFeedIdentifier(LTObject(item, @"repostFeedRecallUserID"));
    if (source) return LTRepostByOther(owner, source);
    if (!LTFlag(item, @"isRepost")) return NO;
    // Recent upvotes also occur on original posts. Require the repost wrapper
    // and a matching post before using the recent reposter as a fallback.
    NSString *itemID = LTFeedIdentifier(LTObject(item, @"itemID"));
    NSString *recent = LTFeedIdentifier(LTObject(item, @"recentRepostedUid"));
    if (recent && [itemID isEqual:LTFeedIdentifier(LTObject(item, @"repostedItemId"))])
        return LTRepostByOther(owner, recent);
    id reason = LTObject(item, @"upvoteReason");
    SEL user = NSSelectorFromString(@"userId"), post = NSSelectorFromString(@"itemId");
    Method uid = LTMethod(object_getClass(reason), user, "q16@0:8");
    Method pid = LTMethod(object_getClass(reason), post, "q16@0:8");
    if (!uid || !pid) return NO;
    int64_t postID = ((int64_t (*)(id, SEL))method_getImplementation(pid))(reason, post);
    if (postID <= 0 || ![itemID isEqual:@(postID).stringValue]) return NO;
    int64_t userID = ((int64_t (*)(id, SEL))method_getImplementation(uid))(reason, user);
    return userID > 0 && LTRepostByOther(owner, @(userID));
}

static inline BOOL LTStoreDestination(id candidate) {
    if (![candidate isKindOfClass:NSString.class] || [candidate length] > 4096) return NO;
    NSURLComponents *url = [NSURLComponents componentsWithString:candidate];
    NSString *scheme = url.scheme.lowercaseString, *host = url.host.lowercaseString;
    if (!([scheme isEqual:@"https"] || [scheme isEqual:@"itms-apps"] || [scheme isEqual:@"itms"]) ||
        !([host isEqual:@"apps.apple.com"] || [host isEqual:@"itunes.apple.com"]) ||
        url.user || url.password) return NO;
    NSString *last = url.path.lastPathComponent;
    return [last hasPrefix:@"id"] && LTFeedIdentifier([last substringFromIndex:2]) &&
        [url.path.pathComponents containsObject:@"app"];
}

static inline BOOL LTAppPromotion(id ad) {
    // A creator marketplace order is not evidence that the ad promotes an app.
    id link = LTObject(ad, @"linkModel");
    if (LTStoreDestination(LTObject(ad, @"downloadURL")) || LTStoreDestination(LTObject(ad, @"openURL")) ||
        LTStoreDestination(LTObject(ad, @"webURL")) || LTStoreDestination(LTObject(link, @"openURL")) ||
        LTStoreDestination(LTObject(link, @"webURL"))) return YES;
    if (!LTFeedIdentifier(LTObject(ad, @"appID")) && !LTFeedIdentifier(LTObject(link, @"appID"))) return NO;
    NSString *name = LTObject(ad, @"appName");
    return LTFlag(ad, @"appStoreEnabled") || ([name isKindOfClass:NSString.class] &&
        [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0);
}

static inline BOOL LTMovieDestination(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] > 4096) return NO;
    return LTMovieRoute([value UTF8String]);
}

static inline BOOL LTMoviePromotion(id item, id ad) {
    id anchorInfo = LTObject(item, @"anchorInfo");
    if (LTMovieDestination(LTObject(ad, @"openURL")) ||
        LTMovieDestination(LTObject(LTObject(ad, @"linkModel"), @"openURL")) ||
        LTMovieDestination(LTObject(anchorInfo, @"openURL"))) return YES;
    id anchors = LTObject(item, @"i18nAnchors");
    if (![anchors isKindOfClass:NSArray.class]) return NO;
    for (id anchor in anchors) {
        if (LTMovieDestination(LTObject(anchor, @"schema")) ||
            LTMovieDestination(LTObject(anchor, @"deepLink")) ||
            LTMovieDestination(LTObject(anchor, @"url")) ||
            LTMovieDestination(LTObject(LTObject(anchor, @"anchorStrongModel"), @"schema"))) return YES;
    }
    return NO;
}
