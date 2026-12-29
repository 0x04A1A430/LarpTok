#pragma once
#import <Foundation/Foundation.h>

static inline NSString *LTPlayerLink(NSString *url, NSString *itemID) {
    if (![url isKindOfClass:NSString.class] || url.length > 4096 ||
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
