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

static inline BOOL LTFeedAdvertisement(id item) {
    if (LTFlag(item, @"isAds") || LTFlag(item, @"isAd") || LTFlag(item, @"isAdVideo") ||
        LTFlag(item, @"isBiddingAdVideo") || LTFlag(item, @"isCPCAd") ||
        LTFlag(item, @"isNoAccountAd") || LTFlag(item, @"isSoftAds") || LTFlag(item, @"isDouPlusVideo"))
        return YES;
    if (LTFlag(item, @"isVSA") && (LTFlag(item, @"hasProductsOfVSA") || LTFlag(item, @"hasVSAData"))) return YES;
    // A current placement with valid campaign identifiers is ad evidence even
    // when the hasAd convenience flag is missing on this build.
    id ad = LTObject(item, @"originAdInfo");
    if (LTFeedIdentifier(LTObject(ad, @"adID")) &&
        (LTFeedIdentifier(LTObject(ad, @"creativeID")) || LTFeedIdentifier(LTObject(ad, @"advertiserID")) ||
         LTFeedIdentifier(LTObject(ad, @"campaignID"))))
        return YES;
    // A creator may have advertised in the past. Require a current placement and
    // valid campaign evidence, never a caption, product link or pseudo-ad alone.
    if (!LTFlag(item, @"hasAd")) return NO;
    return LTFeedIdentifier(LTObject(ad, @"adID")) &&
        (LTFeedIdentifier(LTObject(ad, @"creativeID")) || LTFlag(item, @"hasAdLandingPage") ||
         LTFlag(item, @"hasAdFormURL") || LTFlag(item, @"hasAdDownloadURL"));
}

static inline BOOL LTRewardedPlacement(id ad) {
    id reward = LTObject(ad, @"rewardADData");
    return reward != nil && reward != NSNull.null;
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
    NSString *originalID = LTFeedIdentifier(LTObject(item, @"repostedItemId"));
    NSString *recent = LTFeedIdentifier(LTObject(item, @"recentRepostedUid"));
    BOOL recentMatch = [itemID isEqual:originalID] && LTRepostByOther(owner, recent);
    id reason = LTObject(item, @"upvoteReason");
    SEL user = NSSelectorFromString(@"userId"), post = NSSelectorFromString(@"itemId");
    Method uid = LTMethod(object_getClass(reason), user, "q16@0:8");
    Method pid = LTMethod(object_getClass(reason), post, "q16@0:8");
    if (!uid || !pid) return recentMatch;
    int64_t postID = ((int64_t (*)(id, SEL))method_getImplementation(pid))(reason, post);
    // A wrapper and the original video can have distinct identifiers.
    NSString *target = @(postID).stringValue;
    if (postID <= 0 || (![itemID isEqual:target] && ![originalID isEqual:target])) return recentMatch;
    int64_t userID = ((int64_t (*)(id, SEL))method_getImplementation(uid))(reason, user);
    return userID > 0 && LTRepostByOther(owner, @(userID));
}

static inline BOOL LTCommissionLabel(id value) {
    if ([value isKindOfClass:NSAttributedString.class]) value = [value string];
    if (![value isKindOfClass:NSString.class] || [value length] > 200) return NO;
    NSString *label = [[value lowercaseString] precomposedStringWithCanonicalMapping];
    if (!label.length) return NO;
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [label componentsSeparatedByCharactersInSet:spaces])
        if (word.length) [words addObject:word];
    label = [words componentsJoinedByString:@" "];
    if ([label hasSuffix:@"."] || [label hasSuffix:@"。"]) label = [label substringToIndex:label.length - 1];
    const char *utf8 = label.UTF8String;
    return utf8 && strlen(utf8) == [label lengthOfBytesUsingEncoding:NSUTF8StringEncoding] && LTCommissionDisclosure(utf8);
}

static inline BOOL LTCommissionPost(id item) {
    // Only platform labels qualify. Captions and product links are not disclosures.
    id extras = LTObject(item, @"i18nAnchorsExtras");
    id tips = LTObject(extras, @"tips");
    id disclosure = LTObject(extras, @"panelTopDisclosureLabel");
    if (LTCommissionLabel(LTObject(LTObject(extras, @"i18nAdLabel"), @"adLabelName")) ||
        LTCommissionLabel(LTObject(disclosure, @"displayText")) || LTCommissionLabel(LTObject(disclosure, @"truncatableText")) ||
        [LTObject(tips, @"keyID") isEqual:@"creator_commission_label"] ||
        LTCommissionLabel(LTObject(tips, @"text"))) return YES;
    for (NSString *key in @[@"tagLabels", @"topTagLabels", @"hybridLabels"]) {
        id labels = LTObject(item, key);
        if (![labels isKindOfClass:NSArray.class]) continue;
        for (id label in labels) {
            if (LTCommissionLabel(label) || LTCommissionLabel(LTObject(label, @"text")) || LTCommissionLabel(LTObject(label, @"byText"))) return YES;
        }
    }
    return NO;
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
    if ([value isKindOfClass:NSURL.class]) value = [value absoluteString];
    if (![value isKindOfClass:NSString.class] || [value length] > 4096) return NO;
    const char *route = [value UTF8String];
    if (!route || strlen(route) != [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding]) return NO;
    if (LTMovieRoute(route)) return YES;
    if (![value hasPrefix:@"aweme://topic/movie"]) return NO;
    NSURLComponents *url = [NSURLComponents componentsWithString:value];
    if (![@[@"/movie", @"/movie/", @"/movie/info", @"/movie/info/"] containsObject:url.path]) return NO;
    for (NSURLQueryItem *part in url.queryItems)
        if ([part.name.lowercaseString isEqual:@"movie_id"] && LTFeedIdentifier(part.value)) return YES;
    return NO;
}

static inline BOOL LTMovieLink(id link) {
    return LTMovieDestination(LTObject(link, @"openURL")) || LTMovieDestination(LTObject(link, @"webURL"));
}

static inline BOOL LTMoviePromotion(id item, id ad) {
    if (LTMovieLink(ad) || LTMovieLink(LTObject(ad, @"linkModel")) ||
        LTMovieLink(LTObject(item, @"adLinkModel")) || LTMovieLink(LTObject(item, @"anchorInfo"))) return YES;
    id anchors = LTObject(item, @"i18nAnchors");
    if (![anchors isKindOfClass:NSArray.class]) return NO;
    for (id anchor in anchors) {
        if (LTMovieDestination(LTObject(anchor, @"schema")) ||
            LTMovieDestination(LTObject(anchor, @"deepLink")) ||
            LTMovieDestination(LTObject(anchor, @"universalLink")) ||
            LTMovieDestination(LTObject(LTObject(anchor, @"anchorStrongModel"), @"schema"))) return YES;
        id actions = LTObject(anchor, @"actions");
        if ([actions isKindOfClass:NSArray.class])
            for (id action in actions)
                if (LTMovieDestination(LTObject(action, @"schema"))) return YES;
    }
    return NO;
}
