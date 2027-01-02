#import "../Runtime.h"
#import "Formats.h"
#import "PhotoSave.h"
#import "Filenames.h"
#import "Toast.h"
#import "VideoSource.h"
#import <AVFoundation/AVFoundation.h>
#import <QuickLook/QuickLook.h>

@interface LTExport : NSObject <NSURLSessionDownloadDelegate, UIDocumentPickerDelegate, QLPreviewControllerDataSource>
@property(nonatomic, copy) dispatch_block_t onPreview;
@property(nonatomic, weak) UIViewController *presenter;
@property(nonatomic, weak) LTDownloadToast *progress;
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSURL *directory;
@property(nonatomic, copy) NSArray<NSURL *> *urls;
@property(nonatomic, copy) NSArray<NSURL *> *mirrors;
@property(nonatomic) NSUInteger attempt;
@property(nonatomic) NSInteger minimumResolution;
@property(nonatomic, strong) NSMutableArray<NSURL *> *files;
@property(nonatomic, copy) NSString *baseName;
@property(nonatomic) LTMediaType type;
@property(nonatomic) NSUInteger index;
@property(nonatomic) BOOL cancelled;
@property(nonatomic) NSInteger failureCode;
@property(nonatomic) BOOL verifyHD;
@property(nonatomic) BOOL suppressShare;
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
    share.completionWithItemsHandler = ^(__unused UIActivityType type, BOOL done, __unused NSArray *items, NSError *error) {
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
            // Share only after Photos has actually accepted the media, so the
            // sheet never appears ahead of the saved file.
            if (!self.suppressShare && LTEnabled(@"media.share")) [self share];
            else [self cleanup];
            return;
        }
        LTRecord(@"media.photosError", 1);
        UIWindow *window = self.presenter.viewIfLoaded.window;
        if (!window) { [self cleanup]; return; }
        LTToastAction *share = [LTToastAction actionWithTitle:LTTitle(@"Поделиться", @"Share")
            handler:^{ [self share]; }];
        LTToastAction *cancel = [LTToastAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
            handler:^{ [self cleanup]; }];
        [LTDownloadToast showInWindow:window title:LTTitle(@"Не удалось сохранить", @"Couldn't save")
            message:failure progress:NO actions:@[share, cancel]];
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
    [self.progress dismiss];
    self.progress = nil;
    UIWindow *window = self.presenter.viewIfLoaded.window;
    if (self.cancelled || !window) { [self cleanup]; return; }
    if (self.files.count == self.urls.count) { [self deliver]; return; }
    NSString *detail = self.failureReason ?: [NSString stringWithFormat:LTTitle(@"Сохранено во временные файлы %lu из %lu. Ошибка %ld.",
        @"Downloaded %lu of %lu temporary files. Error %ld."), (unsigned long)self.files.count,
        (unsigned long)self.urls.count, (long)self.failureCode];
    NSMutableArray<LTToastAction *> *actions = [NSMutableArray array];
    if (self.files.count) [actions addObject:[LTToastAction actionWithTitle:LTTitle(@"Продолжить", @"Continue")
        emphasized:YES handler:^{ [self deliver]; }]];
    [actions addObject:[LTToastAction actionWithTitle:LTTitle(@"Закрыть", @"Close") handler:^{ [self cleanup]; }]];
    NSString *title = self.files.count ? LTTitle(@"Загрузка не завершена", @"Download incomplete") :
        LTTitle(@"Не удалось скачать", @"Download failed");
    [LTDownloadToast showInWindow:window title:title message:detail progress:NO actions:actions];
}

- (BOOL)tryNextMirror {
    if (self.cancelled || !self.presenter.viewIfLoaded.window ||
        !LTVideoCanRetry(self.failureCode, self.attempt, self.mirrors.count)) return NO;
    self.attempt++;
    self.failureCode = 0;
    self.failureReason = nil;
    LTRecord(@"media.mirrorRetry", 1);
    [self next];
    return YES;
}

- (void)checkVideo {
    [self.progress updateMessage:LTTitle(@"Проверка разрешения", @"Checking resolution")];
    NSURL *file = self.files.firstObject;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:file options:nil];
        AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
        CGSize size = track ? track.naturalSize : CGSizeZero;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.cancelled) return;
            if (!isfinite(size.width) || !isfinite(size.height) ||
                MIN(size.width, size.height) < MAX(1, self.minimumResolution)) {
                [self.files removeAllObjects];
                self.failureCode = NSURLErrorCannotDecodeContentData;
                NSError *issue = nil;
                if (![NSFileManager.defaultManager removeItemAtURL:file error:&issue] && issue.code != NSFileNoSuchFileError)
                    self.failureCode = issue.code;
                if (self.verifyHD) LTRecord(@"media.hdRejected", 1);
                if ([self tryNextMirror]) return;
                self.failureReason = self.verifyHD ? LTTitle(@"Выбранное разрешение не подтверждено. Попробуйте другое качество.",
                    @"Requested resolution unavailable. Try a different quality.") :
                    LTTitle(@"В файле нет видеодорожки.", @"The file has no video track.");
            } else if (self.verifyHD) LTRecord(@"media.hdVerified", 1);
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
    NSString *message = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)self.index + 1,
                         (unsigned long)self.urls.count];
    if (self.attempt) message = [NSString stringWithFormat:
        LTTitle(@"Другой источник · %lu", @"Alternate source · %lu"), (unsigned long)self.attempt + 1];
    [self.progress updateMessage:message];
    NSURL *url = self.mirrors.count ? self.mirrors[self.attempt] : self.urls[self.index];
    [[self.session downloadTaskWithURL:url] resume];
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
    __weak LTExport *weakSelf = self;
    LTToastAction *cancel = [LTToastAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
        handler:^{
            LTExport *job = weakSelf;
            job.cancelled = YES;
            LTRecord(@"media.cancelled", 1);
            [job.session invalidateAndCancel];
            [job cleanup];
        }];
    self.progress = [LTDownloadToast showPlainInWindow:self.presenter.viewIfLoaded.window
        title:LTTitle(@"Загрузка", @"Downloading") message:@"…" progress:YES actions:@[cancel]];
    [self next];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion {
    NSURL *url = request.URL;
    completion([url.scheme.lowercaseString isEqual:@"https"] && url.host.length &&
               !url.user && !url.password ? request : nil);
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
    didWriteData:(int64_t)bytesWritten totalBytesWritten:(int64_t)totalBytesWritten
    totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    if (self.cancelled) return;
    // Bound temp storage: a hostile or broken mirror must not fill the disk.
    if (totalBytesWritten > (int64_t)2 * 1024 * 1024 * 1024) {
        self.failureCode = NSURLErrorDataLengthExceedsMaximum;
        [task cancel];
        return;
    }
    if (totalBytesExpectedToWrite <= 0) return;
    double file = (double)totalBytesWritten / (double)totalBytesExpectedToWrite;
    double overall = ((double)self.index + fmax(0.0, fmin(1.0, file))) /
        (double)MAX((NSUInteger)1, self.urls.count);
    [self.progress updateProgress:overall];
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
    if (error && (!self.mirrors.count || !self.failureCode)) self.failureCode = error.code;
    if (self.mirrors.count) {
        if (self.files.count) { [self checkVideo]; return; }
        if ([self tryNextMirror]) return;
    }
    self.index++;
    [self next];
}
@end

static void startExportEx(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type,
                          dispatch_block_t shown, NSArray<NSURL *> *mirrors, NSInteger minimumResolution, BOOL silent) {
    if (!urls.count || !presenter.viewIfLoaded.window) return;
    LTRecord(@"media.export", 1);
    LTExport *job = [LTExport new];
    job.presenter = presenter;
    job.onPreview = shown;
    job.urls = urls;
    job.mirrors = mirrors;
    job.minimumResolution = minimumResolution;
    job.baseName = name;
    job.verifyHD = type == LTHD;
    job.type = job.verifyHD ? LTVideo : type;
    job.suppressShare = silent;
    [job start];
}

void LTExportFiles(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type) {
    startExportEx(presenter, urls, name, type, nil, nil, type == LTHD ? 720 : 0, NO);
}

void LTExportFilesSilent(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type) {
    startExportEx(presenter, urls, name, type, nil, nil, type == LTHD ? 720 : 0, YES);
}

void LTExportVideo(UIViewController *presenter, NSArray<NSURL *> *mirrors, NSString *name, NSInteger minimumResolution) {
    if (!mirrors.count) return;
    startExportEx(presenter, @[mirrors.firstObject], name, minimumResolution ? LTHD : LTVideo, nil, mirrors, minimumResolution, NO);
}

void LTPreviewFiles(UIViewController *presenter, NSArray<NSURL *> *urls, NSString *name, LTMediaType type, dispatch_block_t shown) {
    if (shown) startExportEx(presenter, urls, name, type, shown, nil, type == LTHD ? 720 : 0, NO);
}
