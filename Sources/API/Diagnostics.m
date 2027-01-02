#import "../Runtime.h"
#import "EventBuffer.h"
#include <time.h>

extern NSURL *LTAPIOrigin(void);
extern NSString *LTModVersion(void);

@interface LTLogUpload : NSObject <NSURLSessionTaskDelegate>
@end
@implementation LTLogUpload
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion {
    completion(nil);
}
@end

static NSMutableDictionary<NSString *, NSNumber *> *indexes;
static LTEventBuffer events;
static uint64_t start;
static BOOL automaticEnabled;
static _Thread_local BOOL recording;
static NSString *sessionID, *lastStatus;
static NSURL *automaticOrigin;
static NSURLSessionDataTask *upload;
static NSTimer *timer;
static NSUInteger revision, acknowledged;

static void sendReport(BOOL manual);

static BOOL changed(void) {
    @synchronized (LTLogUpload.class) { return revision != acknowledged; }
}

static void schedule(void) {
    if (!automaticOrigin || timer || upload || !changed() ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    timer = [NSTimer scheduledTimerWithTimeInterval:30 repeats:NO block:^(NSTimer *fired) {
        timer = nil;
        if (automaticOrigin && changed() &&
            UIApplication.sharedApplication.applicationState == UIApplicationStateActive) sendReport(NO);
    }];
}

static NSUInteger elapsed(void) {
    return (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / NSEC_PER_SEC;
}

void LTRecord(NSString *key, NSInteger delta) {
    if (recording) return;
    recording = YES;
    @try {
        BOOL wake = NO;
        @synchronized (LTLogUpload.class) {
            if (!indexes) {
                start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
                indexes = [NSMutableDictionary dictionary];
            }
            if (LTAccumulate(&events, indexes, key, delta, elapsed())) {
                wake = automaticEnabled && revision == acknowledged;
                revision++;
            }
        }
        if (wake) dispatch_async(dispatch_get_main_queue(), ^{ schedule(); });
    } @finally {
        recording = NO;
    }
}

static NSDictionary *readEvents(BOOL apiOnly, NSUInteger *sent) {
    LTEventBuffer copy;
    NSDictionary *keys;
    @synchronized (LTLogUpload.class) {
        if (sent) *sent = revision;
        copy = events;
        keys = indexes.copy;
    }
    return LTBufferSnapshot(&copy, keys, apiOnly);
}

static void stopReporting(void) {
    @synchronized (LTLogUpload.class) { automaticEnabled = NO; }
    automaticOrigin = nil;
    [timer invalidate];
    timer = nil;
    [upload cancel];
    upload = nil;
}

static void showStatus(NSString *message) {
    UIViewController *top = LTTopController(nil);
    if (!top.viewIfLoaded.window.isKeyWindow || [top isKindOfClass:UIAlertController.class]) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}

static void sendReport(BOOL manual) {
    NSURL *base = LTAPIOrigin();
    if (upload || !base || (!manual && ![automaticOrigin isEqual:base])) return;
    NSUInteger sent;
    NSDictionary *snapshot = readEvents(YES, &sent);
    NSData *body = LTEventPayload(snapshot, sessionID, UIDevice.currentDevice.systemVersion,
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"], LTModVersion());
    if (!body) {
        if (manual) showStatus(LTTitle(@"Пока нет событий для отправки.", @"No events to send yet."));
        return;
    }
    NSURL *url = [base URLByAppendingPathComponent:@"api/v1/debug/log"];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.HTTPBody = body;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPCookieStorage = nil;
    config.URLCredentialStorage = nil;
    config.URLCache = nil;
    config.timeoutIntervalForResource = 10;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:[LTLogUpload new] delegateQueue:NSOperationQueue.mainQueue];
    __block __weak NSURLSessionDataTask *current;
    upload = [session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (!current || current != upload) return;
        upload = nil;
        if (![LTAPIOrigin() isEqual:base]) return;
        NSInteger code = [response isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        id json = !error && code == 200 && [response.URL isEqual:url] && data.length && data.length < 4096
            ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        if ([json isKindOfClass:NSDictionary.class] && [json[@"ok"] isEqual:@YES]) {
            @synchronized (LTLogUpload.class) { acknowledged = sent; }
            lastStatus = LTTitle(@"API принял отчёт", @"API accepted report");
        } else {
            lastStatus = [NSString stringWithFormat:LTTitle(@"Ошибка отправки (%ld)", @"Upload failed (%ld)"),
                (long)(error ? error.code : code)];
        }
        if (manual) showStatus([NSString stringWithFormat:@"%@ · %@", sessionID, lastStatus]);
        schedule();
    }];
    current = upload;
    [upload resume];
    [session finishTasksAndInvalidate];
}

static void options(void) {
    NSURL *base = LTAPIOrigin();
    if (!base) {
        showStatus(LTTitle(@"Сначала укажите сервер в разделе «API и обновления».", @"Set a server in API and updates first."));
        return;
    }
    NSString *status = upload ? LTTitle(@"Отправка…", @"Sending…") : lastStatus ?: @"";
    NSString *note = LTTitle(@"Версии, время и счётчики событий за запуск со случайным номером сессии. Автоотправка раз в 30 секунд при изменениях до перезапуска.",
                             @"Versions, time and event counts with a random session ID. Send changes every 30 seconds until restart.");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[@"LarpTok · " stringByAppendingString:sessionID]
        message:[NSString stringWithFormat:@"%@\n%@\n%@", base.host, note, status] preferredStyle:UIAlertControllerStyleAlert];
    if (!upload) [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отправить сейчас", @"Send now")
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if ([base isEqual:LTAPIOrigin()]) sendReport(YES);
        }]];
    NSString *title = automaticOrigin ? LTTitle(@"Остановить отправку", @"Stop reporting")
                                      : LTTitle(@"Включить на этот запуск", @"Enable for this launch");
    [alert addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        if (automaticOrigin) { stopReporting(); return; }
        if (![base isEqual:LTAPIOrigin()]) return;
        automaticOrigin = base;
        @synchronized (LTLogUpload.class) { automaticEnabled = YES; }
        schedule();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [LTTopController(nil) presentViewController:alert animated:YES completion:nil];
}

void LTInstallDiagnostics(void) {
    sessionID = [[NSUUID.UUID.UUIDString substringToIndex:8] lowercaseString];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTDiagnosticSnapshot" object:nil queue:nil usingBlock:^(NSNotification *note) {
        NSMutableDictionary *result = note.object;
        if (![result isKindOfClass:NSMutableDictionary.class]) return;
        [result addEntriesFromDictionary:readEvents(NO, NULL)];
        @synchronized (LTLogUpload.class) { result[@"seconds"] = @(start ? elapsed() : 0); }
    }];
    [center addObserverForName:@"LTDiagnosticCleanupError" object:nil queue:nil
        usingBlock:^(NSNotification *note) { LTRecord(@"diagnostics.cleanupError", 1); }];
    [center addObserverForName:@"LTMenuShown" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { LTRecord(@"menu.shown", 1); }];
    [center addObserverForName:@"LTReportOptions" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { options(); }];
    [center addObserverForName:@"LTAPIChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            stopReporting();
            lastStatus = nil;
            // Events buffered for the old origin must not resend to the new one.
            @synchronized (LTLogUpload.class) { acknowledged = revision; }
        }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { schedule(); }];
}
