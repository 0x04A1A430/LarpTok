#import "../Runtime.h"
#import "ShortLinks.h"

#import <UIKit/UIKit.h>
#import <dispatch/dispatch.h>

@interface LTShortLinkSessionDelegate : NSObject <NSURLSessionTaskDelegate>
@end

@implementation LTShortLinkSessionDelegate
- (void)URLSession:(__unused NSURLSession *)session task:(__unused NSURLSessionTask *)task
    willPerformHTTPRedirection:(__unused NSHTTPURLResponse *)response newRequest:(__unused NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    completionHandler(nil);
}
@end

static NSMutableDictionary<NSString *, NSDictionary *> *shortLinkCache(void) {
    static NSMutableDictionary<NSString *, NSDictionary *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });
    return cache;
}

static NSString *cachedShortLink(NSString *url) {
    NSMutableDictionary *cache = shortLinkCache();
    @synchronized (cache) {
        NSDictionary *entry = cache[url];
        if (![entry isKindOfClass:NSDictionary.class]) return nil;
        NSDate *expires = entry[@"expires"];
        NSString *value = entry[@"value"];
        if (![expires isKindOfClass:NSDate.class] || expires.timeIntervalSinceNow <= 0 ||
            ![value isKindOfClass:NSString.class] || !LTShortLinkValid(value)) {
            [cache removeObjectForKey:url];
            return nil;
        }
        return value;
    }
}

static void cacheShortLink(NSString *url, NSString *value) {
    if (!url.length || !LTShortLinkValid(value)) return;
    NSMutableDictionary *cache = shortLinkCache();
    @synchronized (cache) {
        if (cache.count >= 128) [cache removeAllObjects];
        cache[url] = @{@"value": value, @"expires": [NSDate dateWithTimeIntervalSinceNow:600]};
    }
}

static void deliverShortLink(NSString *fallback, NSString *result, void (^completion)(NSString *)) {
    if (!completion) return;
    NSString *value = result.length ? result : fallback;
    void (^deliver)(void) = ^{ completion(value); };
    if (NSThread.isMainThread) deliver();
    else dispatch_async(dispatch_get_main_queue(), deliver);
}

void LTShortLinkResolve(NSString *url, void (^completion)(NSString *)) {
    if (!completion) return;
    if (![url isKindOfClass:NSString.class] || !url.length) {
        deliverShortLink(nil, nil, completion);
        return;
    }
    if (!LTShortLinkEligible(url)) {
        deliverShortLink(url, url, completion);
        return;
    }
    NSString *cached = cachedShortLink(url);
    if (cached) {
        deliverShortLink(url, cached, completion);
        return;
    }
    NSURLRequest *request = LTShortLinkRequest(url);
    if (!request) {
        deliverShortLink(url, url, completion);
        return;
    }
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest = 4;
    config.timeoutIntervalForResource = 6;
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.URLCache = nil;
    LTShortLinkSessionDelegate *delegate = [LTShortLinkSessionDelegate new];
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:delegate delegateQueue:nil];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSString *resolved = nil;
            if (!error && [response isKindOfClass:NSHTTPURLResponse.class]) {
                NSInteger status = ((NSHTTPURLResponse *)response).statusCode;
                resolved = LTShortLinkFromResponse(data, status);
            }
            if (resolved) cacheShortLink(url, resolved);
            [session finishTasksAndInvalidate];
            deliverShortLink(url, resolved, completion);
        }];
    [task resume];
}

void LTShortLinkCopy(NSString *url, NSString *itemID, BOOL embed) {
    if (![url isKindOfClass:NSString.class] || !url.length) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ LTShortLinkCopy(url, itemID, embed); });
        return;
    }
    UIPasteboard *board = UIPasteboard.generalPasteboard;
    board.string = url;
    NSInteger stamp = board.changeCount;
    LTShortLinkResolve(url, ^(NSString *resolved) {
        if (![resolved isKindOfClass:NSString.class] || [resolved isEqual:url] || !LTShortLinkValid(resolved)) return;
        if (board.changeCount != stamp) return;
        if (![board.string isEqual:url]) return;
        if (embed && [itemID isKindOfClass:NSString.class] && itemID.length) {
            NSDictionary *item = LTShortLinkPlayerItem(resolved, url, itemID);
            if (item) {
                board.items = @[item];
                LTRecord(@"media.embedCopied", 1);
                return;
            }
        }
        board.string = resolved;
    });
}
