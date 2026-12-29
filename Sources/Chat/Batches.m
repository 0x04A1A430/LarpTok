#import "../Runtime.h"
#import "Batches.h"
#import <PhotosUI/PhotosUI.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static void discardPart(NSURL *url) {
    NSError *issue = nil;
    if (url && ![NSFileManager.defaultManager removeItemAtURL:url error:&issue] && issue.code != NSFileNoSuchFileError)
        LTRecord(@"batches.cleanupError", 1);
}

@interface LTMediaPart : NSObject
@property(nonatomic, strong) NSMutableArray<NSURL *> *photos;
@property(nonatomic, strong) AVURLAsset *movie;
@property(nonatomic) CMTimeRange range;
@property(nonatomic) NSUInteger index, count, source;
@property(nonatomic) BOOL shared;
@end
@implementation LTMediaPart
@end

@interface LTBatchList : UITableViewController <UIDocumentPickerDelegate, PHPickerViewControllerDelegate>
@property(nonatomic) BOOL pickingMovie, busy;
@property(nonatomic, strong) NSMutableArray<LTMediaPart *> *parts;
@property(nonatomic, strong) NSMutableArray<NSURL *> *scoped, *temporary;
@property(nonatomic, strong) AVURLAsset *loading;
@property(nonatomic, strong) AVAssetExportSession *job;
@property(nonatomic, strong) NSProgress *progress;
@property(nonatomic, copy) NSArray *inputs;
@property(nonatomic, copy) NSString *status;
@property(nonatomic) NSUInteger generation;
- (void)importNext:(NSUInteger)index;
@end

@implementation LTBatchList
- (void)discardSelection {
    _generation++;
    [_progress cancel];
    _progress = nil;
    [_loading cancelLoading];
    _loading = nil;
    _inputs = nil;
    _parts = nil;
    for (NSURL *url in _scoped) [url stopAccessingSecurityScopedResource];
    _scoped = nil;
    for (NSURL *url in _temporary) discardPart(url);
    _temporary = nil;
}

- (void)dealloc {
    [_job cancelExport];
    [self discardSelection];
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
    [self discardSelection];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)finish:(NSString *)status {
    self.busy = NO;
    self.navigationItem.leftBarButtonItem = nil;
    self.status = status;
    [self.tableView reloadData];
}

- (void)cancelWork {
    if (!self.busy) return;
    if (self.job) {
        [self.job cancelExport];
        self.job = nil;
    } else [self discardSelection];
    [self finish:LTTitle(@"Отменено", @"Cancelled")];
}

- (void)showCancel {
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(cancelWork)];
}

- (void)startImport:(NSArray *)inputs {
    if (!inputs.count || self.busy) return;
    [self discardSelection];
    self.busy = YES;
    self.inputs = inputs;
    self.parts = [NSMutableArray array];
    self.scoped = [NSMutableArray array];
    self.temporary = [NSMutableArray array];
    [self showCancel];
    [self importNext:0];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self startImport:urls];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:^{ [self startImport:results]; }];
}

- (void)failedAt:(NSUInteger)index reason:(NSString *)reason {
    [self discardSelection];
    [self finish:[NSString stringWithFormat:LTTitle(@"Файл %lu. %@", @"File %lu. %@"), (unsigned long)index + 1,
        reason ?: LTTitle(@"Не удалось открыть медиа.", @"Could not open media.")]];
}

- (void)addFile:(NSURL *)url movie:(BOOL)movie index:(NSUInteger)index {
    if (!url.isFileURL) { [self failedAt:index reason:nil]; return; }
    if (!movie) {
        LTMediaPart *part = self.parts.lastObject;
        if (LTStartPhotoGroup(part.photos.count)) {
            part = [LTMediaPart new];
            part.photos = [NSMutableArray array];
            part.source = index;
            [self.parts addObject:part];
        }
        [part.photos addObject:url];
        NSUInteger generation = self.generation;
        __weak LTBatchList *weak = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            LTBatchList *list = weak;
            if (list.generation == generation) [list importNext:index + 1];
        });
        return;
    }
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    self.loading = asset;
    __weak LTBatchList *weak = self;
    [asset loadTracksWithMediaType:AVMediaTypeVideo completionHandler:^(NSArray *tracks, NSError *error) {
        CMTime duration = tracks.count ? asset.duration : kCMTimeInvalid;
        dispatch_async(dispatch_get_main_queue(), ^{
            LTBatchList *list = weak;
            if (list.loading != asset) return;
            list.loading = nil;
            NSUInteger count = error ? 0 : LTVideoParts(CMTimeGetSeconds(duration));
            if (!count) {
                [list failedAt:index reason:error.localizedDescription ?: LTTitle(@"Проверьте видеодорожку и длительность до 24 ч.",
                                                                                  @"Check the video track and 24-hour duration limit.")];
                return;
            }
            CMTime first = kCMTimeZero;
            for (NSUInteger i = 0; i < count; ++i) {
                CMTime last = CMTimeMultiplyByRatio(duration, (int32_t)i + 1, (int32_t)count);
                LTMediaPart *part = [LTMediaPart new];
                part.movie = asset;
                part.range = CMTimeRangeFromTimeToTime(first, last);
                part.source = index;
                part.index = i;
                part.count = count;
                [list.parts addObject:part];
                first = last;
            }
            [list importNext:index + 1];
        });
    }];
}

- (void)importNext:(NSUInteger)index {
    if (index >= self.inputs.count) {
        self.inputs = nil;
        [self finish:nil];
        return;
    }
    self.status = [NSString stringWithFormat:LTTitle(@"Подготовка %lu из %lu…", @"Preparing %lu of %lu…"),
                   (unsigned long)index + 1, (unsigned long)self.inputs.count];
    [self.tableView reloadData];
    id input = self.inputs[index];
    if ([input isKindOfClass:NSURL.class]) {
        if ([input startAccessingSecurityScopedResource]) [self.scoped addObject:input];
        [self addFile:input movie:self.pickingMovie index:index];
        return;
    }
    NSItemProvider *provider = ((PHPickerResult *)input).itemProvider;
    BOOL movie = [provider hasItemConformingToTypeIdentifier:UTTypeMovie.identifier];
    NSString *type = movie ? UTTypeMovie.identifier : UTTypeImage.identifier;
    if (![provider hasItemConformingToTypeIdentifier:type]) { [self failedAt:index reason:nil]; return; }
    NSUInteger generation = self.generation;
    __weak LTBatchList *weak = self;
    self.progress = [provider loadFileRepresentationForTypeIdentifier:type completionHandler:^(NSURL *source, NSError *error) {
        NSError *issue = error;
        NSURL *url = nil;
        if (source.isFileURL && !issue && weak) {
            // The picker owns its file only until this callback returns.
            NSString *ext = source.pathExtension.length ? source.pathExtension : (movie ? @"mov" : @"jpg");
            NSURL *copy = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
                URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:ext]];
            if ([NSFileManager.defaultManager copyItemAtURL:source toURL:copy error:&issue]) url = copy;
            else discardPart(copy);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            LTBatchList *list = weak;
            if (!list || generation != list.generation) { discardPart(url); return; }
            list.progress = nil;
            if (!url) { [list failedAt:index reason:issue.localizedDescription]; return; }
            [list.temporary addObject:url];
            [list addFile:url movie:movie index:index];
        });
    }];
}

- (void)share:(NSArray<NSURL *> *)files path:(NSIndexPath *)path temporary:(NSURL *)part {
    self.navigationItem.leftBarButtonItem = nil;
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
        if (done && !error && path.row < self.parts.count) self.parts[path.row].shared = YES;
        [self finish:error.localizedDescription];
    };
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)prepare:(NSIndexPath *)path {
    if (path.row >= self.parts.count) return;
    self.busy = YES;
    LTMediaPart *part = self.parts[path.row];
    if (part.photos.count) { [self share:part.photos.copy path:path temporary:nil]; return; }
    if (part.count == 1) { [self share:@[part.movie.URL] path:path temporary:nil]; return; }
    AVAssetExportSession *job = [[AVAssetExportSession alloc] initWithAsset:part.movie presetName:AVAssetExportPresetHighestQuality];
    if (![job.supportedFileTypes containsObject:AVFileTypeMPEG4]) {
        [self finish:LTTitle(@"Экспорт MP4 недоступен.", @"MP4 export unavailable.")];
        return;
    }
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%03ld.mp4", NSUUID.UUID.UUIDString, (long)path.row + 1]];
    job.outputURL = url;
    job.outputFileType = AVFileTypeMPEG4;
    job.timeRange = part.range;
    self.job = job;
    [self showCancel];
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
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section ? (self.inputs ? 0 : self.parts.count) : 3; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section) return nil;
    return self.status ?: LTTitle(@"До 9 фото или минуты видео в каждой части. Нажмите на часть и выберите приложение. Отметка означает завершение действия iOS, а не доставку.",
        @"Up to 9 photos or one minute per clip. Tap a part and choose an app. Completion reflects the iOS action, not delivery.");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"part"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"part"];
    LTMediaPart *part = path.section ? self.parts[path.row] : nil;
    cell.detailTextLabel.text = part.shared ? LTTitle(@"Готово", @"Done") : nil;
    if (!part) {
        cell.textLabel.text = @[LTTitle(@"Фото и видео из медиатеки", @"Photos and videos from library"),
                                LTTitle(@"Фото из Файлов", @"Photos from Files"),
                                LTTitle(@"Видео из Файлов", @"Videos from Files")][path.row];
    } else if (part.photos.count) {
        cell.textLabel.text = [NSString stringWithFormat:LTTitle(@"Фото %lu–%lu", @"Photos %lu–%lu"),
            (unsigned long)part.source + 1, (unsigned long)(part.source + part.photos.count)];
    } else {
        cell.textLabel.text = [NSString stringWithFormat:LTTitle(@"Видео %lu · %lu/%lu · %.1f с", @"Video %lu · %lu/%lu · %.1f s"),
            (unsigned long)part.source + 1, (unsigned long)part.index + 1, (unsigned long)part.count,
            CMTimeGetSeconds(part.range.duration)];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.busy || self.presentedViewController) return;
    if (path.section) { [self prepare:path]; return; }
    if (!path.row) {
        PHPickerConfiguration *config = [PHPickerConfiguration new];
        config.filter = [PHPickerFilter anyFilterMatchingSubfilters:@[PHPickerFilter.imagesFilter, PHPickerFilter.videosFilter]];
        config.selectionLimit = 0;
        config.selection = PHPickerConfigurationSelectionOrdered;
        PHPickerViewController *library = [[PHPickerViewController alloc] initWithConfiguration:config];
        library.delegate = self;
        [self presentViewController:library animated:YES completion:nil];
        return;
    }
    self.pickingMovie = path.row == 2;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[self.pickingMovie ? UTTypeMovie : UTTypeImage] asCopy:NO];
    picker.allowsMultipleSelection = YES;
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
