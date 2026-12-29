#import "../Runtime.h"
#import "Batches.h"
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static void discardPart(NSURL *url) {
    NSError *issue = nil;
    if (url && ![NSFileManager.defaultManager removeItemAtURL:url error:&issue] && issue.code != NSFileNoSuchFileError)
        LTRecord(@"batches.cleanupError", 1);
}

@interface LTBatchList : UITableViewController <UIDocumentPickerDelegate>
@property(nonatomic) BOOL pickingMovie, busy;
@property(nonatomic, copy) NSArray<NSURL *> *photos, *scoped;
@property(nonatomic, strong) AVURLAsset *movie;
@property(nonatomic, strong) AVAssetExportSession *job;
@property(nonatomic, strong) NSMutableIndexSet *shared;
@property(nonatomic, copy) NSString *status;
@property(nonatomic) NSUInteger count;
@property(nonatomic) CMTime duration;
@end

@implementation LTBatchList
- (void)dealloc {
    [_movie cancelLoading];
    [_job cancelExport];
    for (NSURL *url in _scoped) [url stopAccessingSecurityScopedResource];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LTTitle(@"Медиа по частям", @"Media batches");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(closePanel)];
}

- (void)closePanel {
    [self.job cancelExport];
    self.job = nil;
    [self.movie cancelLoading];
    self.movie = nil;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)finish:(NSString *)status {
    self.busy = NO;
    self.status = status;
    [self.tableView reloadData];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (!urls.count || self.busy) return;
    for (NSURL *url in self.scoped) [url stopAccessingSecurityScopedResource];
    NSMutableArray *scoped = [NSMutableArray array];
    for (NSURL *url in urls) if ([url startAccessingSecurityScopedResource]) [scoped addObject:url];
    self.scoped = scoped;
    self.shared = [NSMutableIndexSet indexSet];
    self.movie = nil;
    self.photos = nil;
    if (!self.pickingMovie) {
        self.photos = urls;
        self.count = LTPhotoGroups(urls.count);
        [self finish:nil];
        return;
    }
    self.count = 0;
    self.busy = YES;
    self.status = LTTitle(@"Проверяю видео…", @"Checking video…");
    [self.tableView reloadData];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:urls.firstObject options:nil];
    self.movie = asset;
    __weak LTBatchList *weak = self;
    [asset loadTracksWithMediaType:AVMediaTypeVideo completionHandler:^(NSArray *tracks, NSError *error) {
        CMTime duration = tracks.count ? asset.duration : kCMTimeInvalid;
        dispatch_async(dispatch_get_main_queue(), ^{
            LTBatchList *list = weak;
            if (list.movie != asset) return;
            list.duration = duration;
            list.count = error ? 0 : LTVideoParts(CMTimeGetSeconds(duration));
            [list finish:list.count ? nil : (error.localizedDescription ?: LTTitle(@"Нет доступной видеодорожки.", @"No usable video track."))];
        });
    }];
}

- (CMTimeRange)rangeForPart:(NSInteger)row {
    CMTime first = CMTimeMultiplyByRatio(self.duration, (int32_t)row, (int32_t)self.count);
    CMTime last = CMTimeMultiplyByRatio(self.duration, (int32_t)row + 1, (int32_t)self.count);
    return CMTimeRangeFromTimeToTime(first, last);
}

- (void)share:(NSArray<NSURL *> *)files path:(NSIndexPath *)path temporary:(NSURL *)part {
    if (!self.view.window.isKeyWindow || self.presentedViewController || self.navigationController.isBeingDismissed) {
        discardPart(part);
        [self finish:LTTitle(@"Откройте часть снова.", @"Select the part again.")];
        return;
    }
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:files applicationActivities:nil];
    sheet.popoverPresentationController.sourceView = self.tableView;
    sheet.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:path];
    sheet.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *error) {
        discardPart(part);
        if (done && !error) [self.shared addIndex:path.row];
        [self finish:error.localizedDescription];
    };
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)prepare:(NSIndexPath *)path {
    self.busy = YES;
    if (self.photos.count) {
        [self share:[self.photos subarrayWithRange:LTPhotoGroup(self.photos.count, path.row)] path:path temporary:nil];
        return;
    }
    if (self.count == 1) { [self share:@[self.movie.URL] path:path temporary:nil]; return; }
    AVAssetExportSession *job = [[AVAssetExportSession alloc] initWithAsset:self.movie presetName:AVAssetExportPresetHighestQuality];
    if (![job.supportedFileTypes containsObject:AVFileTypeMPEG4]) {
        [self finish:LTTitle(@"Экспорт MP4 недоступен.", @"MP4 export unavailable.")];
        return;
    }
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%03ld.mp4", NSUUID.UUID.UUIDString, (long)path.row + 1]];
    job.outputURL = url;
    job.outputFileType = AVFileTypeMPEG4;
    job.timeRange = [self rangeForPart:path.row];
    self.job = job;
    self.status = LTTitle(@"Готовлю фрагмент…", @"Preparing clip…");
    [self.tableView reloadData];
    __weak LTBatchList *weak = self;
    [job exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            LTBatchList *list = weak;
            if (list.job != job) { discardPart(url); return; }
            list.job = nil;
            if (job.status != AVAssetExportSessionStatusCompleted) {
                discardPart(url);
                [list finish:job.error.localizedDescription ?: LTTitle(@"Экспорт прерван.", @"Export interrupted.")];
                return;
            }
            [list share:@[url] path:path temporary:url];
        });
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section ? self.count : 2; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section) return nil;
    return self.status ?: LTTitle(@"Из Файлов. До 9 фото или минуты видео в каждой части. Нажмите на часть и выберите приложение. Отметка означает завершение действия iOS, а не доставку.",
        @"From Files. Up to 9 photos or one minute per clip. Tap a part and choose an app. Completion reflects the iOS action, not delivery.");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"part"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"part"];
    cell.detailTextLabel.text = path.section && [self.shared containsIndex:path.row] ? LTTitle(@"Готово", @"Done") : nil;
    if (!path.section) cell.textLabel.text = path.row ? LTTitle(@"Выбрать видео", @"Choose video") : LTTitle(@"Выбрать фото", @"Choose photos");
    else if (self.photos.count) {
        NSRange range = LTPhotoGroup(self.photos.count, path.row);
        cell.textLabel.text = [NSString stringWithFormat:LTTitle(@"Фото %lu–%lu", @"Photos %lu–%lu"),
            (unsigned long)range.location + 1, (unsigned long)NSMaxRange(range)];
    } else {
        CMTimeRange part = [self rangeForPart:path.row];
        cell.textLabel.text = [NSString stringWithFormat:LTTitle(@"Часть %ld · %.1f с", @"Part %ld · %.1f s"),
            (long)path.row + 1, CMTimeGetSeconds(part.duration)];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.busy || self.presentedViewController) return;
    if (path.section) { [self prepare:path]; return; }
    self.pickingMovie = path.row == 1;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[self.pickingMovie ? UTTypeMovie : UTTypeImage] asCopy:NO];
    picker.allowsMultipleSelection = !self.pickingMovie;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}
@end

void LTInstallBatches(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTMediaBatches" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            UIViewController *top = LTTopController(nil);
            if (!top.viewIfLoaded.window.isKeyWindow || top.presentedViewController) return;
            LTBatchList *list = [[LTBatchList alloc] initWithStyle:UITableViewStyleInsetGrouped];
            [top presentViewController:[[UINavigationController alloc] initWithRootViewController:list] animated:YES completion:nil];
        }];
}
