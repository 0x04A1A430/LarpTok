#import "../Runtime.h"
#import "Formats.h"
#import "PhotoSave.h"
#import "Filenames.h"
#import <AVFoundation/AVFoundation.h>
#import <QuickLook/QuickLook.h>

@interface LTExport : NSObject <NSURLSessionDownloadDelegate, UIDocumentPickerDelegate, QLPreviewControllerDataSource>
@property(nonatomic, copy) dispatch_block_t onPreview;
@property(nonatomic, weak) UIViewController *presenter;
@property(nonatomic, strong) UIAlertController *progress;
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSURL *directory;
@property(nonatomic, copy) NSArray<NSURL *> *urls;
@property(nonatomic, strong) NSMutableArray<NSURL *> *files;
@property(nonatomic, copy) NSString *baseName;
@property(nonatomic) LTMediaType type;
@property(nonatomic) NSUInteger index;
@property(nonatomic) BOOL cancelled;
@property(nonatomic) NSInteger failureCode;
@property(nonatomic) BOOL verifyHD;
@property(nonatomic, copy) NSString *failureReason;
@end

@implementation LTExport

- (void)dealloc {
    [self cleanup];
}

- (void)cleanup {
    if (!self.directory) return;
    NSError *issue = nil;
    if (![NSFileManager.defaultManager removeItemAtURL:self.directory error:&issue] &&
        issue.code != NSFileNoSuchFileError) LTRecord(@"media.cleanupError", 1);
    self.directory = nil;
}

- (void)share {
    if (!self.presenter.viewIfLoaded.window || !self.files.count) {
        [self cleanup];
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:self.files applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.presenter.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.presenter.view.bounds),
        CGRectGetMidY(self.presenter.view.bounds), 1, 1);
    share.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *error) {
        [self cleanup];
        if (error) LTRecord(@"media.shareError", 1);
        else if (done) LTRecord(@"media.shared", self.files.count);
        else LTRecord(@"media.shareCancelled", 1);
    };
    [self.presenter presentViewController:share animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    LTRecord(@"media.files", urls.count);
    [self cleanup];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    LTRecord(@"media.filesCancelled", 1);
    [self cleanup];
}

- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)controller {
    return self.files.count;
}

- (id<QLPreviewItem>)previewController:(QLPreviewController *)controller previewItemAtIndex:(NSInteger)index {
    return self.files[index];
}

- (void)deliver {
    if (!self.presenter.viewIfLoaded.window || !self.files.count) { [self cleanup]; return; }
    if (self.onPreview) {
        QLPreviewController *viewer = [QLPreviewController new];
        viewer.dataSource = self;
        objc_setAssociatedObject(viewer, @selector(deliver), self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        dispatch_block_t shown = self.onPreview;
        self.onPreview = nil;
        [self.presenter presentViewController:viewer animated:YES completion:^{
            if (viewer.viewIfLoaded.window.isKeyWindow && !viewer.isBeingDismissed &&
                UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
                LTRecord(@"media.previewShown", 1);
                shown();
            }
        }];
        return;
    }
    if (LTEnabled(@"media.share")) { [self share]; return; }
    if (self.type == LTAudio) {
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
            initForExportingURLs:self.files asCopy:YES];
        picker.delegate = self;
        // The delegate is weak. Keep temporary files alive while Files is presented.
        objc_setAssociatedObject(picker, @selector(deliver), self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.presenter presentViewController:picker animated:YES completion:nil];
        return;
    }
    LTSaveToPhotos(self.files.copy, self.type == LTVideo, LTEnabled(@"media.author"), ^(NSString *failure) {
        if (!failure) {
            LTRecord(@"media.photos", self.files.count);
            [self cleanup];
            return;
        }
        LTRecord(@"media.photosError", 1);
        if (!self.presenter.viewIfLoaded.window) { [self cleanup]; return; }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:failure
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Поделиться", @"Share")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self share]; }]];
        [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
            style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) { [self cleanup]; }]];
        [self.presenter presentViewController:alert animated:YES completion:nil];
    });
}

- (void)finish {
    [self.session finishTasksAndInvalidate];
    if (self.files.count) LTRecord(@"media.downloaded", self.files.count);
    if (self.urls.count > self.files.count) {
        LTRecord(@"media.failed", self.urls.count - self.files.count);
        switch (self.failureCode) {
            case 403: LTRecord(@"media.http403", 1); break;
            case 404: LTRecord(@"media.http404", 1); break;
            case 429: LTRecord(@"media.http429", 1); break;
            case NSURLErrorTimedOut: LTRecord(@"media.timeout", 1); break;
            case NSURLErrorNotConnectedToInternet: LTRecord(@"media.offline", 1); break;
            case NSURLErrorCannotDecodeContentData: LTRecord(@"media.invalidData", 1); break;
            default:
                if (self.failureCode >= 500 && self.failureCode <= 599) LTRecord(@"media.http5xx", 1);
        }
    }
    [self.progress dismissViewControllerAnimated:YES completion:^{
        if (self.cancelled || !self.presenter.viewIfLoaded.window) { [self cleanup]; return; }
        if (self.files.count == self.urls.count) { [self deliver]; return; }
        NSString *detail = self.failureReason ?: [NSString stringWithFormat:LTTitle(@"Сохранено во временные файлы %lu из %lu. Ошибка %ld.",
            @"Downloaded %lu of %lu temporary files. Error %ld."), (unsigned long)self.files.count,
            (unsigned long)self.urls.count, (long)self.failureCode];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:detail
            preferredStyle:UIAlertControllerStyleAlert];
        if (self.files.count) [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Продолжить", @"Continue")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self deliver]; }]];
        [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel
            handler:^(UIAlertAction *action) { [self cleanup]; }]];
        [self.presenter presentViewController:alert animated:YES completion:nil];
    }];
}

- (void)checkVideo {
    self.progress.message = LTTitle(@"Проверка разрешения", @"Checking resolution");
    NSURL *file = self.files.firstObject;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:file options:nil];
        AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
        CGSize size = track ? track.naturalSize : CGSizeZero;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.cancelled) return;
            if (MIN(size.width, size.height) < 720) {
                [self.files removeAllObjects];
                self.failureReason = LTTitle(@"HD не подтверждено. Попробуйте обычную загрузку.",
                                             @"HD unavailable. Try the standard download.");
                LTRecord(@"media.hdRejected", 1);
            } else LTRecord(@"media.hdVerified", 1);
            [self finish];
        });
    });
}

- (void)next {
    if (self.cancelled) return;
    if (self.index >= self.urls.count) {
        if (self.verifyHD && self.files.count) [self checkVideo]; else [self finish];
        return;
    }
    self.progress.message = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)self.index + 1,
                             (unsigned long)self.urls.count];
    [[self.session downloadTaskWithURL:self.urls[self.index]] resume];
}

- (void)start {
    self.files = [NSMutableArray array];
    self.directory = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForResource = 120;
    config.HTTPCookieStorage = nil;
    config.URLCredentialStorage = nil;
    config.HTTPShouldSetCookies = NO;
    config.URLCache = nil;
    self.session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:NSOperationQueue.mainQueue];
    self.progress = [UIAlertController alertControllerWithTitle:LTTitle(@"Загрузка", @"Downloading")
        message:@"…" preferredStyle:UIAlertControllerStyleAlert];
    __weak LTExport *weakSelf = self;
    [self.progress addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
        style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
            LTExport *job = weakSelf;
            job.cancelled = YES;
            LTRecord(@"media.cancelled", 1);
            [job.session invalidateAndCancel];
            [job cleanup];
        }]];
    [self.presenter presentViewController:self.progress animated:YES completion:^{ [self next]; }];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion {
    NSURL *url = request.URL;
    completion([url.scheme.lowercaseString isEqual:@"https"] && url.host.length &&
               !url.user && !url.password ? request : nil);
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
    didFinishDownloadingToURL:(NSURL *)local {
    if (self.cancelled) return;
    NSInteger status = [task.response isKindOfClass:NSHTTPURLResponse.class] ?
        [(NSHTTPURLResponse *)task.response statusCode] : 0;
    if (status != 200) { self.failureCode = status; return; }
    NSError *issue = nil;
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:local error:&issue];
    NSData *header = [handle readDataUpToLength:16 error:&issue];
    [handle closeAndReturnError:NULL];
    const char *suffix = LTMediaExtension(self.type, header.bytes, header.length);
    if (!suffix) { self.failureCode = issue ? issue.code : NSURLErrorCannotDecodeContentData; return; }
    NSString *name = LTExportName(self.baseName, self.index, self.urls.count, @(suffix));
    NSURL *target = [self.directory URLByAppendingPathComponent:name];
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm createDirectoryAtURL:self.directory withIntermediateDirectories:YES attributes:nil error:&issue] &&
        [fm moveItemAtURL:local toURL:target error:&issue]) [self.files addObject:target];
    else self.failureCode = issue.code;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (self.cancelled) return;
    if (error) self.failureCode = error.code;
    self.index++;
    [self next];
}
@end

static void startExport(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type, dispatch_block_t shown) {
    if (!urls.count || !presenter.viewIfLoaded.window) return;
    LTRecord(@"media.export", 1);
    LTExport *job = [LTExport new];
    job.presenter = presenter;
    job.onPreview = shown;
    job.urls = urls;
    job.baseName = name;
    job.verifyHD = type == LTHD;
    job.type = job.verifyHD ? LTVideo : type;
    [job start];
}

void LTExportFiles(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type) {
    startExport(presenter, urls, name, type, nil);
}

void LTPreviewFiles(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type, dispatch_block_t shown) {
    if (shown) startExport(presenter, urls, name, type, shown);
}
