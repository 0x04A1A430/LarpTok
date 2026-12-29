#pragma once
#import <Foundation/Foundation.h>

static inline NSString *LTPlayerLink(NSString *url, NSString *itemID) {
    if ((itemID && ![itemID isKindOfClass:NSString.class]) ||
        ![url isKindOfClass:NSString.class] || url.length > 4096 ||
        [url rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        [url rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) return nil;
    NSString *base = [url componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@"?#"]].firstObject;
    NSString *direct = @"^(?i:https://(?:(?:www|m)\\.)?tiktok\\.com)/"
        @"(?:@[A-Za-z0-9._]{1,30}/(?:video|photo)|share/(?:video|photo))/([1-9][0-9]{0,19})/?\\z";
    if ([base rangeOfString:direct options:NSRegularExpressionSearch].location != NSNotFound) {
        NSString *identifier = base.lastPathComponent;
        if (itemID.length && ![itemID isEqual:identifier]) return nil;
        itemID = identifier;
    } else {
        // A short code is opaque. Only use the ID from the same post, without following redirects.
        NSString *shortLink = @"^(?i:https://(?:(?:vm|vt)\\.tiktok\\.com/|(?:www\\.)?tiktok\\.com/t/))"
            @"[A-Za-z0-9_-]{4,64}/?\\z";
        if (!itemID.length || [base rangeOfString:shortLink options:NSRegularExpressionSearch].location == NSNotFound ||
            [itemID rangeOfString:@"^[1-9][0-9]{0,19}\\z" options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    }
    return [@"https://www.tiktok.com/player/v1/" stringByAppendingString:itemID];
}

static inline NSDictionary *LTPlayerItem(NSString *url, NSString *itemID) {
    NSString *player = LTPlayerLink(url, itemID);
    if (!player) return nil;
    // Keep the frame source entirely numeric after the fixed URL prefix. Rich
    // editors can keep the frame, while messengers can read the URL or text.
    NSString *html = [NSString stringWithFormat:
        @"<iframe src=\"%@\" title=\"TikTok\" width=\"325\" height=\"578\" allowfullscreen></iframe>"
        @"<a href=\"%@\">%@</a>", player, player, player];
    return @{@"public.url": [NSURL URLWithString:player], @"public.utf8-plain-text": player,
             @"public.html": [html dataUsingEncoding:NSUTF8StringEncoding]};
}

static inline BOOL LTShareWroteLink(NSInteger before, NSInteger after, NSInteger count) {
    return before >= 0 && before < NSIntegerMax && after == before + 1 && count == 1;
}

static inline NSDictionary *LTSharedPlayerItem(NSString *copied, NSString *itemID, NSString *direct, NSString *shortURL) {
    if (![itemID isKindOfClass:NSString.class] || !itemID.length) return nil;
    NSDictionary *item = LTPlayerItem(copied, itemID);
    if (!item) return nil;
    if (LTPlayerLink(copied, nil)) return item;
    // A profile, a live event and a post can all have indistinguishable short
    // URLs. Only accept the exact short code advertised by the selected post.
    NSURL *url = [NSURL URLWithString:copied];
    if (!url.host.length || !url.path.length) return nil;
    for (id value in @[direct ?: @"", shortURL ?: @""]) {
        if (!LTPlayerLink(value, itemID)) continue;
        NSURL *candidate = [NSURL URLWithString:value];
        if ([candidate.host.lowercaseString isEqual:url.host.lowercaseString] &&
            [candidate.path isEqual:url.path]) return item;
    }
    return nil;
}
