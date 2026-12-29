#import "DraftMovie.h"
#import "Draft.h"
#import "../Runtime.h"
#import <AVFoundation/AVFoundation.h>

static AVAudioMixInputParameters *volume(AVAssetTrack *track, float gain) {
    AVMutableAudioMixInputParameters *params = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    [params setVolume:gain atTime:kCMTimeZero];
    return params;
}

static AVAudioMix *mixAudio(AVMutableComposition *movie, AVAssetTrack *original, NSDictionary *mix, BOOL loop,
                            CMTime end, BOOL (^cancelled)(void), NSError **issue) {
    NSMutableArray *params = [NSMutableArray array];
    if (original) [params addObject:volume(original, [mix[@"original"] floatValue])];
    for (NSDictionary *sound in mix[@"sounds"]) @autoreleasepool {
        if (cancelled()) return nil;
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:sound[@"file"]
            options:@{AVURLAssetPreferPreciseDurationAndTimingKey:@YES}];
        AVAssetTrack *input = [asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
        if (!input || !asset.composable || asset.hasProtectedContent) return nil;
        CMTime at = CMTimeMakeWithSeconds([sound[@"at"] doubleValue], 60000);
        CMTime left = CMTimeSubtract(end, at);
        if (CMTimeCompare(left, kCMTimeZero) <= 0) continue;
        double speed = [sound[@"speed"] doubleValue];
        CMTime start = CMTimeAdd(input.timeRange.start, CMTimeMakeWithSeconds([sound[@"start"] doubleValue], 60000));
        CMTime length = CMTimeMakeWithSeconds([sound[@"duration"] doubleValue], 60000);
        CMTimeRange trim = CMTimeRangeGetIntersection(input.timeRange, CMTimeRangeMake(start, length));
        if (!CMTIMERANGE_IS_VALID(trim) || !CMTIME_IS_NUMERIC(trim.duration) ||
            CMTimeCompare(trim.duration, kCMTimeZero) <= 0) return nil;
        // Separate tracks allow overlapping voiceovers and independently scaled music.
        AVMutableCompositionTrack *track = [movie addMutableTrackWithMediaType:AVMediaTypeAudio
            preferredTrackID:kCMPersistentTrackID_Invalid];
        LTDraftMusicPlan plan = LTDraftPlan(sound, CMTimeGetSeconds(trim.duration), CMTimeGetSeconds(left), loop);
        if (!plan.passes) return nil;
        CMTime target = CMTimeMinimum(left, CMTimeMakeWithSeconds(plan.duration, 60000));
        CMTime required = CMTimeMultiplyByFloat64(target, speed);
        CMTime inserted = kCMTimeZero;
        for (NSUInteger i = 0; i < plan.passes; ++i) {
            if (cancelled()) return nil;
            CMTime piece = CMTimeMinimum(trim.duration, CMTimeSubtract(required, inserted));
            if (CMTimeCompare(piece, kCMTimeZero) <= 0) break;
            if (![track insertTimeRange:CMTimeRangeMake(trim.start, piece) ofTrack:input
                                  atTime:CMTimeAdd(at, inserted) error:issue]) return nil;
            inserted = CMTimeAdd(inserted, piece);
        }
        if (CMTimeCompare(inserted, kCMTimeZero) <= 0) return nil;
        // Scale the assembled track once so rounding cannot accumulate between repeats.
        if (CMTimeCompare(target, inserted))
            [track scaleTimeRange:CMTimeRangeMake(at, inserted) toDuration:target];
        [params addObject:volume(track, [sound[@"gain"] floatValue])];
    }
    AVMutableAudioMix *audio = [AVMutableAudioMix audioMix];
    audio.inputParameters = params;
    return audio;
}

// Preserve each camera's rotation and the relative offset of its audio track.
static AVAssetExportSession *assemble(NSDictionary *snapshot, BOOL (^cancelled)(void), NSError **issue) {
    NSArray<NSURL *> *clips = snapshot[@"clips"];
    NSArray *ranges = snapshot[@"ranges"];
    AVMutableComposition *movie = [AVMutableComposition composition];
    AVMutableCompositionTrack *video = [movie addMutableTrackWithMediaType:AVMediaTypeVideo
        preferredTrackID:kCMPersistentTrackID_Invalid];
    AVMutableCompositionTrack *sound = nil;
    NSMutableArray *steps = [NSMutableArray array];
    CMTime cursor = kCMTimeZero;
    CGSize canvas = CGSizeZero;
    float rate = 0;
    for (NSURL *url in clips) @autoreleasepool {
        if (cancelled()) return nil;
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url
            options:@{AVURLAssetPreferPreciseDurationAndTimingKey:@YES}];
        AVAssetTrack *picture = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
        if (!picture || !asset.composable || asset.hasProtectedContent) return nil;
        CMTimeRange trim = picture.timeRange;
        if (ranges.count) {
            NSArray *range = ranges[steps.count];
            CMTime start = CMTimeAdd(trim.start, CMTimeMakeWithSeconds([range[0] doubleValue], 60000));
            CMTime duration = CMTimeMakeWithSeconds([range[1] doubleValue], 60000);
            trim = CMTimeRangeGetIntersection(trim, CMTimeRangeMake(start, duration));
            if (CMTimeGetSeconds(duration) - CMTimeGetSeconds(trim.duration) > 0.05) return nil;
        }
        if (!CMTIMERANGE_IS_VALID(trim) || !CMTIME_IS_NUMERIC(trim.duration) ||
            CMTimeCompare(trim.duration, kCMTimeZero) <= 0 ||
            ![video insertTimeRange:trim ofTrack:picture atTime:cursor error:issue]) return nil;
        AVAssetTrack *audio = [asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
        if (audio) {
            CMTimeRange overlap = CMTimeRangeGetIntersection(trim, audio.timeRange);
            if (CMTIMERANGE_IS_VALID(overlap) && CMTimeCompare(overlap.duration, kCMTimeZero) > 0) {
                if (!sound) sound = [movie addMutableTrackWithMediaType:AVMediaTypeAudio
                    preferredTrackID:kCMPersistentTrackID_Invalid];
                CMTime at = CMTimeAdd(cursor, CMTimeSubtract(overlap.start, trim.start));
                if (![sound insertTimeRange:overlap ofTrack:audio atTime:at error:issue]) return nil;
            }
        }
        CGAffineTransform matrix = picture.preferredTransform;
        CGRect rect = CGRectStandardize(CGRectApplyAffineTransform((CGRect){CGPointZero, picture.naturalSize}, matrix));
        if (CGRectIsEmpty(rect) || !isfinite(rect.size.width) || !isfinite(rect.size.height)) return nil;
        if (!steps.count) {
            canvas = CGSizeMake(2 * floor(rect.size.width / 2), 2 * floor(rect.size.height / 2));
            if (canvas.width < 2 || canvas.height < 2) return nil;
        }
        CGFloat scale = MIN(canvas.width / rect.size.width, canvas.height / rect.size.height);
        matrix = CGAffineTransformConcat(matrix, CGAffineTransformMakeScale(scale, scale));
        matrix.tx += canvas.width / 2 - CGRectGetMidX(rect) * scale;
        matrix.ty += canvas.height / 2 - CGRectGetMidY(rect) * scale;
        AVMutableVideoCompositionLayerInstruction *layer =
            [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:video];
        [layer setTransform:matrix atTime:cursor];
        AVMutableVideoCompositionInstruction *step = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
        step.timeRange = CMTimeRangeMake(cursor, trim.duration);
        step.layerInstructions = @[layer];
        [steps addObject:step];
        cursor = CMTimeAdd(cursor, trim.duration);
        rate = MAX(rate, picture.nominalFrameRate);
    }
    if (!steps.count || cancelled()) return nil;
    AVAudioMix *mix = nil;
    if (snapshot[@"mix"]) {
        mix = mixAudio(movie, sound, snapshot[@"mix"], [snapshot[@"repeatMusic"] boolValue], cursor, cancelled, issue);
        if (!mix) {
            if (issue && !*issue) *issue = [NSError errorWithDomain:@"LarpTok.Draft" code:1 userInfo:@{
                NSLocalizedDescriptionKey:LTTitle(@"Не удалось добавить звук. Выберите сборку без дополнительных дорожек.",
                                                  @"Could not mix audio. Try joining clips without extra tracks.")}];
            return nil;
        }
    }
    AVMutableVideoComposition *layout = [AVMutableVideoComposition videoComposition];
    layout.renderSize = canvas;
    layout.instructions = steps;
    layout.frameDuration = CMTimeMake(1, isfinite(rate) && rate >= 1 ? (int)round(MIN(rate, 60)) : 30);
    AVAssetExportSession *job = [[AVAssetExportSession alloc] initWithAsset:movie presetName:AVAssetExportPresetHighestQuality];
    if (![job.supportedFileTypes containsObject:AVFileTypeMPEG4]) return nil;
    job.videoComposition = layout;
    job.audioMix = mix;
    job.outputFileType = AVFileTypeMPEG4;
    return job;
}

@interface LTDraftMovie : NSObject
@property(nonatomic, weak) UIViewController *presenter;
@property(nonatomic, strong) NSURL *directory;
@property(nonatomic, strong) NSURL *output;
@property(nonatomic, strong) UIAlertController *progress;
@property(nonatomic, strong) AVAssetExportSession *job;
@property(nonatomic, copy) BOOL (^valid)(void);
@property(atomic) BOOL cancelled;
@end

@implementation LTDraftMovie
- (void)dealloc {
    NSError *issue = nil;
    if (_directory && ![NSFileManager.defaultManager removeItemAtURL:_directory error:&issue] &&
        issue.code != NSFileNoSuchFileError) LTRecord(@"media.cleanupError", 1);
}

- (void)finish:(NSString *)failure {
    self.job = nil;
    if (self.cancelled) return;
    [self.progress dismissViewControllerAnimated:YES completion:^{
        UIViewController *top = self.presenter;
        if (self.cancelled || !top.viewIfLoaded.window.isKeyWindow || top.presentedViewController) return;
        NSString *reason = failure;
        if (!reason && !self.valid()) reason = LTTitle(@"Черновик изменился. Откройте его заново.", @"The draft changed. Reopen it.");
        if (reason) {
            LTRecord(@"media.failed", 1);
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LarpTok" message:reason
                preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [top presentViewController:alert animated:YES completion:nil];
            return;
        }
        UIViewController *panel;
        if (LTEnabled(@"media.share")) {
            UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[self.output]
                applicationActivities:nil];
            share.popoverPresentationController.sourceView = top.view;
            share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds),
                CGRectGetMidY(top.view.bounds), 1, 1);
            panel = share;
        } else {
            panel = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[self.output] asCopy:YES];
        }
        // Keep the staging file alive for exactly the lifetime of the export panel.
        static char owner;
        objc_setAssociatedObject(panel, &owner, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [top presentViewController:panel animated:YES completion:nil];
        LTRecord(@"media.draftPicker", 1);
    }];
}

- (void)updateProgress:(NSInteger)last {
    if (self.cancelled || !self.job) return;
    float fraction = self.job.progress;
    if (isfinite(fraction) && fraction >= 0 && fraction <= 1) {
        NSInteger percent = MIN(99, (NSInteger)(fraction * 100));
        if (percent > last) {
            last = percent;
            self.progress.message = [NSString stringWithFormat:LTTitle(@"Экспорт видео · %ld%%", @"Exporting video · %ld%%"),
                (long)percent];
        }
    }
    __weak LTDraftMovie *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [weak updateProgress:last];
    });
}

- (void)start:(NSDictionary *)snapshot source:(NSURL *)source name:(NSString *)name {
    BOOL join = source == nil;
    self.directory = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    self.output = [self.directory URLByAppendingPathComponent:
        [name stringByAppendingPathExtension:join ? @"mp4" : source.pathExtension]];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *issue = nil;
        NSFileManager *fm = NSFileManager.defaultManager;
        BOOL ok = [fm createDirectoryAtURL:self.directory withIntermediateDirectories:NO attributes:nil error:&issue];
        AVAssetExportSession *job = nil;
        if (ok && join) {
            job = assemble(snapshot, ^BOOL{ return self.cancelled; }, &issue);
            ok = job != nil;
        } else if (ok && !self.cancelled) {
            ok = [fm copyItemAtURL:source toURL:self.output error:&issue];
            AVURLAsset *copy = ok && !self.cancelled ? [AVURLAsset URLAssetWithURL:self.output options:nil] : nil;
            ok = copy.playable && !copy.hasProtectedContent && [copy tracksWithMediaType:AVMediaTypeVideo].count > 0;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.cancelled) return;
            if (!ok) {
                [self finish:issue.localizedDescription ?: LTTitle(@"Видео недоступно. Сохраните исходники отдельно.",
                    @"Video unavailable. Save the source files separately.")];
                return;
            }
            if (!join) { [self finish:nil]; return; }
            // The account or source files can change while inspecting a long timeline.
            if (!self.valid()) {
                [self finish:LTTitle(@"Черновик изменился. Откройте его заново.", @"The draft changed. Reopen it.")];
                return;
            }
            self.job = job;
            job.outputURL = self.output;
            [job exportAsynchronouslyWithCompletionHandler:^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    NSString *reason = job.status == AVAssetExportSessionStatusCompleted ? nil :
                        (job.error.localizedDescription ?: LTTitle(@"Монтаж прерван.", @"Export interrupted."));
                    [self finish:reason];
                });
            }];
            [self updateProgress:-1];
        });
    });
}
@end

void LTSaveDraftMovie(UIViewController *presenter, NSDictionary *snapshot, NSURL *source,
                      NSString *name, BOOL (^valid)(void)) {
    LTDraftMovie *movie = [LTDraftMovie new];
    movie.presenter = presenter;
    movie.valid = valid;
    movie.progress = [UIAlertController alertControllerWithTitle:@"LarpTok"
        message:source ? LTTitle(@"Готовлю копию…", @"Preparing copy…") : LTTitle(@"Собираю клипы…", @"Joining clips…")
        preferredStyle:UIAlertControllerStyleAlert];
    __weak LTDraftMovie *weak = movie;
    [movie.progress addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel")
        style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *action) {
            weak.cancelled = YES;
            [weak.job cancelExport];
        }]];
    [presenter presentViewController:movie.progress animated:YES completion:^{
        if (!movie.cancelled) [movie start:snapshot source:source name:name];
    }];
}
