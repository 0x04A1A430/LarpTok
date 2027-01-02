#pragma once
#import <Foundation/Foundation.h>
#import "Embed.h"

static inline BOOL LTShortLinkEligible(NSString *url) {
    if (![url isKindOfClass:NSString.class] || !url.length || url.length > 4096) return NO;
    if ([url rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        [url rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) return NO;
    NSURL *link = [NSURL URLWithString:url];
    NSString *scheme = link.scheme.lowercaseString;
    NSString *host = link.host.lowercaseString;
    if (!host.length || !([scheme isEqual:@"https"] || [scheme isEqual:@"http"])) return NO;
    if ([host isEqual:@"tiktok.com"] || [host hasSuffix:@".tiktok.com"]) return YES;
    if ([host rangeOfString:@"tiktokcdn"].location == NSNotFound &&
        [host rangeOfString:@"tiktokv"].location == NSNotFound) return NO;
    NSString *low = url.lowercaseString;
    return [low rangeOfString:@"video_mp4"].location != NSNotFound ||
        [low rangeOfString:@"/video/"].location != NSNotFound ||
        [low rangeOfString:@"/play/"].location != NSNotFound ||
        [low rangeOfString:@".mp4"].location != NSNotFound;
}

// Clipboard writes can carry surrounding whitespace on some share paths.
static inline NSString *LTShortLinkCandidate(NSString *raw) {
    if (![raw isKindOfClass:NSString.class] || !raw.length) return nil;
    NSString *trimmed = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return LTShortLinkEligible(trimmed) ? trimmed : nil;
}

static inline NSURLRequest *LTShortLinkRequest(NSString *url) {
    if (!LTShortLinkEligible(url)) return nil;
    NSURL *endpoint = [NSURL URLWithString:@"https://rx.lastly.asia/api/v1/shortlink"];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:endpoint
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:5];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    // Never send signed query parameters (CDN tokens) to the shortening service.
    NSURLComponents *parts = [NSURLComponents componentsWithURL:[NSURL URLWithString:url]
        resolvingAgainstBaseURL:NO];
    parts.query = nil;
    parts.fragment = nil;
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{@"url": parts.string ?: url} options:0 error:nil];
    if (!body.length) return nil;
    request.HTTPBody = body;
    return request;
}

static inline BOOL LTShortLinkValid(NSString *url) {
    if (![url isKindOfClass:NSString.class] || !url.length || url.length > 4096) return NO;
    NSString *pattern = @"^(?i:https://rx\\.lastly\\.asia)/v/[A-Za-z0-9_-]{1,64}\\z";
    return [url rangeOfString:pattern options:NSRegularExpressionSearch].location != NSNotFound;
}

static inline NSString *LTShortLinkFromResponse(NSData *data, NSInteger status) {
    if (status != 200 || ![data isKindOfClass:NSData.class] || !data.length || data.length > 65536) return nil;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *fields = json;
    id ok = fields[@"ok"];
    if ([ok isKindOfClass:NSNumber.class] && ![ok boolValue]) return nil;
    for (NSString *key in @[@"shortUrl", @"url"]) {
        id value = fields[key];
        if ([value isKindOfClass:NSString.class] && LTShortLinkValid(value)) return value;
    }
    return nil;
}

static inline NSDictionary *LTShortLinkPlayerItem(NSString *shortURL, NSString *url, NSString *itemID) {
    if (!LTShortLinkValid(shortURL)) return nil;
    NSString *player = LTPlayerLink(url, itemID);
    if (!player) return nil;
    NSString *html = [NSString stringWithFormat:
        @"<iframe src=\"%@\" title=\"TikTok\" width=\"325\" height=\"578\" allowfullscreen></iframe>"
        @"<a href=\"%@\">%@</a>", player, shortURL, shortURL];
    return @{@"public.url": [NSURL URLWithString:shortURL], @"public.utf8-plain-text": shortURL,
             @"public.html": [html dataUsingEncoding:NSUTF8StringEncoding]};
}

void LTShortLinkResolve(NSString *url, void (^completion)(NSString *resolved));
void LTShortLinkCopy(NSString *url, NSString *itemID, BOOL embed);
