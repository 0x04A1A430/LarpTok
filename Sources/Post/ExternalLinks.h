#pragma once
#import <Foundation/Foundation.h>

// Accept only canonical public profile routes. Never forward cookies, URL parameters or redirects.
static inline NSURL *LTExternalProfileURL(id candidate) {
    NSString *raw;
    if ([candidate isKindOfClass:NSURL.class]) {
        if ([candidate baseURL]) return nil;
        raw = [candidate absoluteString];
    } else if ([candidate isKindOfClass:NSString.class]) raw = candidate;
    else return nil;
    if (raw.length > 128 || ![raw hasPrefix:@"https://"] || ![raw canBeConvertedToEncoding:NSASCIIStringEncoding]) return nil;
    NSArray<NSString *> *parts = [[raw substringFromIndex:8] componentsSeparatedByString:@"/"];
    if (parts.count < 2 || parts.count > 4) return nil;
    NSString *host = parts[0].lowercaseString;
    if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
    NSUInteger count = parts.count - (parts.lastObject.length == 0 ? 1 : 0);
    NSString *name = parts[1];
    NSString *pattern = nil;
    if ([host isEqual:@"youtube.com"]) {
        if (count == 3 && [name isEqual:@"channel"]) {
            name = parts[2];
            pattern = @"^UC[A-Za-z0-9_-]{22}\\z";
        } else if (count == 2) pattern = @"^@[A-Za-z0-9_.-]{3,30}\\z";
    } else if (count == 2) {
        if ([host isEqual:@"instagram.com"]) pattern = @"^[A-Za-z0-9_][A-Za-z0-9_.]{0,29}\\z";
        if ([host isEqual:@"x.com"] || [host isEqual:@"twitter.com"]) pattern = @"^[A-Za-z0-9_]{1,15}\\z";
    }
    if (!pattern || [name rangeOfString:pattern options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    if ([name containsString:@".."] || [name hasSuffix:@"."]) return nil;
    if ([@[@"i", @"p", @"accounts", @"account", @"login", @"logout", @"signup", @"register", @"oauth", @"oauth2",
           @"token", @"authorize", @"auth", @"callback", @"intent", @"redirect", @"private", @"messages", @"direct",
           @"settings", @"checkout", @"payment", @"payments", @"pay", @"billing", @"wallet", @"shop", @"subscriptions"]
            containsObject:name.lowercaseString]) return nil;
    return [NSURL URLWithString:raw];
}

void LTInstallExternalLinks(void);
