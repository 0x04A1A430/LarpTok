#pragma once
#import <Foundation/Foundation.h>

static inline BOOL LTOrdinaryPage(NSURL *url, BOOL destination);

// Accept only canonical public profile routes. Never forward cookies, URL parameters or redirects.
static inline NSURL *LTExternalProfileURL(id candidate) {
    NSString *raw;
    if ([candidate isKindOfClass:NSURL.class]) {
        if ([candidate baseURL]) return nil;
        raw = [candidate absoluteString];
    } else if ([candidate isKindOfClass:NSString.class]) raw = candidate;
    else return nil;
    if (raw.length > 128 || ![raw.lowercaseString hasPrefix:@"https://"] || ![raw canBeConvertedToEncoding:NSASCIIStringEncoding]) return nil;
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
    NSURL *url = [NSURL URLWithString:raw];
    return LTOrdinaryPage(url, YES) ? url : nil;
}

// Restrict both sides of a tap. Login and purchase flows must stay in their original browser.
static inline BOOL LTOrdinaryPage(NSURL *url, BOOL destination) {
    if (![url isKindOfClass:NSURL.class] || url.baseURL || ![url.scheme.lowercaseString isEqual:@"https"] ||
        url.user || url.password || url.port || url.query || url.fragment) return NO;
    NSString *raw = url.absoluteString;
    if (raw.length > 1024 || ![raw canBeConvertedToEncoding:NSASCIIStringEncoding] ||
        [raw rangeOfString:@"^(?i:https)://[a-zA-Z0-9.-]+(/[a-zA-Z0-9._~@/-]*)?\\z"
                   options:NSRegularExpressionSearch].location == NSNotFound) return NO;
    NSString *host = url.host.lowercaseString;
    if (!host.length || host.length > 253 || [host rangeOfString:@"\\.[a-z]{2,63}\\z"
        options:NSRegularExpressionSearch].location == NSNotFound) return NO;
    for (NSString *label in [host componentsSeparatedByString:@"."]) {
        if (!label.length || label.length > 63 || [label hasPrefix:@"-"] || [label hasSuffix:@"-"]) return NO;
    }
    for (NSString *suffix in @[@"local", @"localhost", @"internal", @"lan", @"home", @"arpa", @"onion",
            @"apple.com", @"apple.co", @"icloud.com", @"paypal.com", @"stripe.com", @"adyen.com", @"klarna.com",
            @"bytedance.com", @"byteoversea.com", @"tiktokv.com", @"tiktokcdn.com", @"musical.ly", @"douyin.com",
            @"bit.ly", @"t.co", @"tinyurl.com", @"onelink.me", @"app.link", @"page.link", @"linktr.ee",
            @"lnk.bio", @"cutt.ly", @"goo.gl", @"l.instagram.com", @"l.facebook.com", @"linkprotect.cudasvc.com"]) {
        if ([host isEqual:suffix] || [host hasSuffix:[@"." stringByAppendingString:suffix]]) return NO;
    }
    if (destination && ([host isEqual:@"tiktok.com"] || [host hasSuffix:@".tiktok.com"])) return NO;
    if ([raw containsString:@".."] || [url.path containsString:@"/./"] ||
        [url.path containsString:@"//"] || [url.path hasSuffix:@"/."]) return NO;
    NSString *route = [host stringByAppendingString:url.path.lowercaseString ?: @""];
    NSString *privateRoute = @"(^|[./_~-])(accounts?|auth[a-z]*|oauth[0-9]*|log[_-]?(in|out)|sign[_-]?(in|out|up)|"
        @"sso|register|verify|verification|identity|password|passkey|consent|callback|return|redirects?|redirector|"
        @"go|out|jump|forward|linkout|deeplink|continue|relay|invite|recover|reset|captcha|challenge|mfa|2fa|"
        @"session|token|connect|intent|private|messages|direct|settings|admin|api|checkout|purchases?|cart|orders?|"
        @"book(ings?)?|reservations?|reserve|tickets?|confirmation|payments?|pay|billing|wallet|shops?|subscriptions?|"
        @"bank|donate|donation|cashier|recharge|download|install|invoices?|payout|paywall|basket|"
        @"stores?|buynow|buy|shipping|coupons?|redeem|transfer|withdraw)([./_~-]|$)";
    if ([route rangeOfString:privateRoute options:NSRegularExpressionSearch].location != NSNotFound) return NO;
    return YES;
}

static inline NSURL *LTDirectWebLink(id value) {
    NSURL *url = nil;
    if ([value isKindOfClass:NSURL.class]) url = value;
    else if ([value isKindOfClass:NSString.class] && [value length] && [value length] <= 1024)
        url = [NSURL URLWithString:value];
    return LTOrdinaryPage(url, YES) ? url : nil;
}

// Only for already validated pages. The scheme and host ignore case, while
// the server may distinguish /Article, /article and /article/.
static inline NSURL *LTBrowserIdentity(NSURL *url) {
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    parts.scheme = parts.scheme.lowercaseString;
    parts.host = parts.host.lowercaseString;
    if (!parts.percentEncodedPath.length) parts.percentEncodedPath = @"/";
    return parts.URL ?: url;
}

static inline NSURL *LTStickerDestination(id deepLink, id webURL) {
    // Never choose a web fallback in place of a separate app route.
    NSURL *url = LTDirectWebLink(webURL);
    if (!url) return nil;
    if (!deepLink || ([deepLink isKindOfClass:NSString.class] && ![deepLink length])) return url;
    NSURL *route = LTDirectWebLink(deepLink);
    return route && [LTBrowserIdentity(route) isEqual:LTBrowserIdentity(url)] ? url : nil;
}

static inline BOOL LTExternalFrames(BOOL mainSource, BOOL hasTarget, BOOL mainTarget) {
    // WebKit uses a nil target for a link requesting a new window.
    return mainSource && (!hasTarget || mainTarget);
}

static inline NSURL *LTExternalWebURL(NSURLRequest *source, NSURLRequest *target) {
    for (NSURLRequest *request in @[source ?: NSNull.null, target ?: NSNull.null]) {
        if (![request isKindOfClass:NSURLRequest.class] || ![request.HTTPMethod isEqual:@"GET"] ||
            request.HTTPBody || request.HTTPBodyStream || [request valueForHTTPHeaderField:@"Authorization"] ||
            [request valueForHTTPHeaderField:@"Proxy-Authorization"]) return nil;
    }
    if (!LTOrdinaryPage(source.URL, NO) || !LTOrdinaryPage(target.URL, YES)) return nil;
    if ([LTBrowserIdentity(source.URL) isEqual:LTBrowserIdentity(target.URL)]) return nil;
    return target.URL;
}

void LTInstallExternalLinks(void);
