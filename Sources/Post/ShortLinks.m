#import "../Runtime.h"
#import "ShortLinks.h"

#import <UIKit/UIKit.h>
#import <dispatch/dispatch.h>
#import <stdatomic.h>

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

static atomic_bool writingShortLink;
static NSInteger lastPasteboardStamp = -1;
static NSString *lastPasteboardURL;

static void replaceShortLink(UIPasteboard *board, NSString *url, NSString *itemID, BOOL embed, NSInteger stamp) {
    // The caller may switch apps right after copying. Keep the replacement
    // request alive long enough to update the clipboard before suspension.
    __block UIBackgroundTaskIdentifier background = UIBackgroundTaskInvalid;
    __block BOOL finished = NO;
    void (^endBackground)(void) = ^{
        if (finished) return;
        finished = YES;
        if (background != UIBackgroundTaskInvalid) {
            [UIApplication.sharedApplication endBackgroundTask:background];
            background = UIBackgroundTaskInvalid;
        }
    };
    if (UIApplication.sharedApplication) {
        background = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"LarpTok.ShortLink"
            expirationHandler:^{ endBackground(); }];
    }
    LTShortLinkResolve(url, ^(NSString *resolved) {
        @try {
            if ([resolved isKindOfClass:NSString.class] && ![resolved isEqual:url] &&
                LTShortLinkValid(resolved) && board.changeCount == stamp) {
                atomic_store(&writingShortLink, true);
                if (embed && [itemID isKindOfClass:NSString.class] && itemID.length) {
                    NSDictionary *item = LTShortLinkPlayerItem(resolved, url, itemID);
                    if (item) {
                        board.items = @[item];
                        LTRecord(@"media.embedCopied", 1);
                        return;
                    }
                }
                board.string = resolved;
            }
        } @finally {
            atomic_store(&writingShortLink, false);
            endBackground();
        }
    });
}

// Called after TikTok or our own code writes the pasteboard. Only the
// clipboard value from that exact write is replaced; later user copies win.
static void offerShortLink(NSString *url, NSInteger stamp) {
    if (atomic_load(&writingShortLink) || !LTShortLinkEligible(url) || LTShortLinkValid(url)) return;
    UIPasteboard *board = UIPasteboard.generalPasteboard;
    if (board.changeCount != stamp) return;
    if (lastPasteboardStamp == stamp && [lastPasteboardURL isEqual:url]) return;
    lastPasteboardStamp = stamp;
    lastPasteboardURL = [url copy];
    replaceShortLink(board, url, nil, NO, stamp);
}

static void capturePasteboard(UIPasteboard *board) {
    if (!LTEnabled(@"media.clipboard")) return;
    if (![board isKindOfClass:UIPasteboard.class] || board != UIPasteboard.generalPasteboard) return;
    if (atomic_load(&writingShortLink)) return;
    NSInteger stamp = board.changeCount;
    NSString *raw = board.string;
    if (!raw.length) raw = board.URL.absoluteString;
    NSString *url = LTShortLinkCandidate(raw);
    if (!url.length) return;
    if (NSThread.isMainThread) {
        offerShortLink(url, stamp);
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{ offerShortLink(url, stamp); });
    }
}

static void installPasteboardHook(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls = UIPasteboard.class;
        NSArray<NSString *> *selectors = @[
            @"setString:", @"setURL:", @"setStrings:", @"setURLs:", @"setItems:",
            @"setItems:options:", @"setValue:forPasteboardType:", @"setData:forPasteboardType:", @"addItems:"
        ];
        NSDictionary<NSString *, NSString *> *encodings = @{
            @"setString:": @"v24@0:8@16", @"setURL:": @"v24@0:8@16",
            @"setStrings:": @"v24@0:8@16", @"setURLs:": @"v24@0:8@16",
            @"setItems:": @"v24@0:8@16", @"addItems:": @"v24@0:8@16",
            @"setItems:options:": @"v32@0:8@16@24",
            @"setValue:forPasteboardType:": @"v32@0:8@16@24",
            @"setData:forPasteboardType:": @"v32@0:8@16@24"
        };
        for (NSString *name in selectors) {
            SEL sel = NSSelectorFromString(name);
            Method method = LTMethod(cls, sel, encodings[name].UTF8String);
            if (!method) continue;
            void (*original)(id, SEL, ...) = (void *)method_getImplementation(method);
            const char *types = method_getTypeEncoding(method);
            if ([name isEqual:@"setString:"]) {
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, NSString *value) {
                    original(board, sel, value);
                    capturePasteboard(board);
                }), types);
            } else if ([name isEqual:@"setURL:"]) {
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, NSURL *value) {
                    original(board, sel, value);
                    capturePasteboard(board);
                }), types);
            } else if ([name isEqual:@"setStrings:"] || [name isEqual:@"setURLs:"]) {
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, NSArray *values) {
                    original(board, sel, values);
                    capturePasteboard(board);
                }), types);
            } else if ([name isEqual:@"setItems:"]) {
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, NSArray *items) {
                    original(board, sel, items);
                    capturePasteboard(board);
                }), types);
            } else if ([name isEqual:@"setItems:options:"]) {
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, NSArray *items, NSDictionary *options) {
                    original(board, sel, items, options);
                    capturePasteboard(board);
                }), types);
            } else if ([name isEqual:@"addItems:"]) {
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, NSArray *items) {
                    original(board, sel, items);
                    capturePasteboard(board);
                }), types);
            } else {
                // setValue:forPasteboardType: and setData:forPasteboardType:.
                class_replaceMethod(cls, sel, imp_implementationWithBlock(^(UIPasteboard *board, id value, NSString *type) {
                    original(board, sel, value, type);
                    capturePasteboard(board);
                }), types);
            }
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UIPasteboardChangedNotification object:nil
            queue:nil usingBlock:^(NSNotification *note) {
                id board = note.object;
                capturePasteboard([board isKindOfClass:UIPasteboard.class] ? board : UIPasteboard.generalPasteboard);
            }];
    });
}

void LTInstallShortLinkPasteboard(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ installPasteboardHook(); });
        return;
    }
    installPasteboardHook();
}

void LTShortLinkCopy(NSString *url, NSString *itemID, BOOL embed) {
    if (![url isKindOfClass:NSString.class] || !url.length) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ LTShortLinkCopy(url, itemID, embed); });
        return;
    }
    UIPasteboard *board = UIPasteboard.generalPasteboard;
    atomic_store(&writingShortLink, true);
    board.string = url;
    atomic_store(&writingShortLink, false);
    lastPasteboardStamp = board.changeCount;
    lastPasteboardURL = [url copy];
    replaceShortLink(board, url, itemID, embed, board.changeCount);
}
