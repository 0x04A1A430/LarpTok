#pragma once
#import <Foundation/Foundation.h>

// Only canonical post links contain a usable post ID. Never resolve short links over the network.
static inline NSString *LTPlayerLink(NSString *url) {
    if (![url isKindOfClass:NSString.class] || url.length > 4096) return nil;
    NSString *base = [url componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@"?#"]].firstObject;
    NSString *pattern = @"^https://(www\\.)?tiktok\\.com/@[A-Za-z0-9._]{1,30}/(video|photo)/[1-9][0-9]{0,19}/?\\z";
    if ([base rangeOfString:pattern options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    return [@"https://www.tiktok.com/player/v1/" stringByAppendingString:base.lastPathComponent];
}
