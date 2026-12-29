#import "../Runtime.h"
#import "Render.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface LTVoiceEditor : UIViewController <UIDocumentPickerDelegate, AVAudioPlayerDelegate>
@property(nonatomic, strong) AVURLAsset *asset;
@property(nonatomic, strong) AVAssetTrack *track;
@property(nonatomic, strong) AVAssetExportSession *job;
@property(nonatomic, strong) AVAudioPlayer *player;
@property(nonatomic, strong) NSURL *access, *output;
@property(nonatomic, strong) UILabel *status, *times;
@property(nonatomic, strong) UISlider *start, *end;
@property(nonatomic, strong) UISegmentedControl *rate, *effect;
@property(nonatomic, strong) UIButton *selectFile, *preview, *share;
@property(nonatomic, strong) UIStackView *controls;
@property(nonatomic) double duration;
- (void)pick;
@end

static void removeClip(NSURL *url) {
    NSError *issue = nil;
    if (url && ![NSFileManager.defaultManager removeItemAtURL:url error:&issue] && issue.code != NSFileNoSuchFileError)
        LTRecord(@"voice.cleanupError", 1);
}

@implementation LTVoiceEditor
- (void)dealloc {
    [_job cancelExport];
    [_player stop];
    [_access stopAccessingSecurityScopedResource];
    removeClip(_output);
}

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pauseForBackground:(NSNotification *)note {
    [self stop];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pauseForBackground:)
        name:UIApplicationWillResignActiveNotification object:nil];
    self.title = LTTitle(@"Редактор голоса", @"Voice editor");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(closePanel)];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    self.selectFile = [self button:LTTitle(@"Выбрать аудио или видео", @"Choose audio or video") action:@selector(pick)];
    self.preview = [self button:LTTitle(@"Прослушать", @"Preview") action:@selector(play)];
    self.share = [self button:LTTitle(@"Экспорт M4A", @"Export M4A") action:@selector(exportFile)];
    self.status = [UILabel new];
    self.times = [UILabel new];
    self.times.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium];
    self.times.numberOfLines = self.status.numberOfLines = 0;
    self.status.textColor = UIColor.secondaryLabelColor;
    self.status.text = LTTitle(@"Оригинал останется без изменений. Отправка через меню iOS.",
                               @"The original is unchanged. Share through iOS.");
    self.start = [UISlider new];
    self.end = [UISlider new];
    self.start.accessibilityLabel = LTTitle(@"Начало", @"Start");
    self.end.accessibilityLabel = LTTitle(@"Конец", @"End");
    self.rate = [[UISegmentedControl alloc] initWithItems:@[@"0.5×", @"0.75×", @"1×", @"1.25×", @"1.5×", @"2×"]];
    self.rate.selectedSegmentIndex = 2;
    self.effect = [[UISegmentedControl alloc] initWithItems:@[LTTitle(@"Обычный", @"Natural"),
        LTTitle(@"Тон по скорости", @"Pitch by rate"), LTTitle(@"Эхо", @"Echo")]];
    self.effect.selectedSegmentIndex = 0;
    for (UIControl *field in @[self.start, self.end, self.rate, self.effect])
        [field addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    self.controls = [[UIStackView alloc] initWithArrangedSubviews:@[self.times, self.start, self.end, self.rate, self.effect, self.preview, self.share]];
    self.controls.hidden = YES;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.selectFile, self.status, self.controls]];
    stack.axis = self.controls.axis = UILayoutConstraintAxisVertical;
    stack.spacing = self.controls.spacing = 16;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide, *content = scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor], [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor], [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:16], [stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16], [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32]
    ]];
}

- (void)closePanel {
    [self.job cancelExport];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)stop {
    [self.player stop];
    self.player = nil;
    [self.preview setTitle:LTTitle(@"Прослушать", @"Preview") forState:UIControlStateNormal];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)success {
    if (player == self.player) [self stop];
}

- (void)pick {
    [self stop];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeAudio, UTTypeMovie] asCopy:NO];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url.isFileURL) return;
    removeClip(self.output);
    self.output = nil;
    [self.asset cancelLoading];
    self.controls.hidden = YES;
    [self.access stopAccessingSecurityScopedResource];
    self.access = [url startAccessingSecurityScopedResource] ? url : nil;
    self.track = nil;
    self.status.text = LTTitle(@"Читаю аудиодорожку…", @"Reading audio track…");
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    self.asset = asset;
    __weak LTVoiceEditor *weak = self;
    [asset loadTracksWithMediaType:AVMediaTypeAudio completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
        AVAssetTrack *track = tracks.firstObject;
        double duration = track ? CMTimeGetSeconds(track.timeRange.duration) : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            LTVoiceEditor *editor = weak;
            if (editor.asset != asset) return;
            if (!isfinite(duration) || duration < 0.2 || error) {
                editor.status.text = error.localizedDescription ?: LTTitle(@"Нет подходящей аудиодорожки.", @"No usable audio track.");
                return;
            }
            editor.track = track;
            editor.duration = duration;
            editor.start.maximumValue = editor.end.maximumValue = (float)duration;
            editor.start.value = 0;
            editor.end.value = (float)duration;
            editor.controls.hidden = NO;
            [editor changed:nil];
        });
    }];
}

- (LTClip)clip {
    static const double rates[] = {0.5, 0.75, 1, 1.25, 1.5, 2};
    NSInteger i = self.rate.selectedSegmentIndex;
    return (LTClip){self.start.value, MIN(self.duration, self.end.value), i >= 0 && i < 6 ? rates[i] : 1,
                    (int)self.effect.selectedSegmentIndex};
}

- (void)changed:(UIControl *)sender {
    [self stop];
    removeClip(self.output);
    self.output = nil;
    if (sender == self.start) self.start.value = MIN(self.start.value, self.end.value - 0.15);
    if (sender == self.end) self.end.value = MAX(self.end.value, self.start.value + 0.15);
    LTClip clip = [self clip];
    self.times.text = [NSString stringWithFormat:@"%.2f – %.2f   ·   %.2f s", clip.start, clip.end, LTClipDuration(clip, self.duration)];
    self.status.text = self.asset.URL.lastPathComponent;
}

- (void)play {
    if (self.player.isPlaying) { [self stop]; return; }
    [self render:YES];
}

- (void)exportFile {
    [self stop];
    [self render:NO];
}

- (void)render:(BOOL)listen {
    if (!self.track || self.job) return;
    if (self.output) { [self useClip:listen]; return; }
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"m4a"]];
    NSError *issue = nil;
    AVAssetExportSession *job = LTVoiceExport(self.track, [self clip], url, &issue);
    LTRecord(@"voice.render", 1);
    if (!job) {
        LTRecord(@"voice.exportError", 1);
        self.status.text = issue.localizedDescription ?: LTTitle(@"Не удалось подготовить звук.", @"Could not prepare audio.");
        return;
    }
    self.job = job;
    self.selectFile.enabled = self.controls.userInteractionEnabled = NO;
    self.status.text = LTTitle(@"Обработка…", @"Processing…");
    __weak LTVoiceEditor *weak = self;
    [job exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            LTVoiceEditor *editor = weak;
            if (editor.job != job) { removeClip(url); return; }
            editor.job = nil;
            editor.selectFile.enabled = editor.controls.userInteractionEnabled = YES;
            if (job.status != AVAssetExportSessionStatusCompleted) {
                if (job.status == AVAssetExportSessionStatusFailed) LTRecord(@"voice.exportError", 1);
                removeClip(url);
                editor.status.text = job.error.localizedDescription ?: LTTitle(@"Экспорт прерван.", @"Export interrupted.");
                return;
            }
            editor.output = url;
            LTRecord(@"voice.exported", 1);
            editor.status.text = editor.asset.URL.lastPathComponent;
            [editor useClip:listen];
        });
    }];
}

- (void)useClip:(BOOL)listen {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (!self.view.window.isKeyWindow || self.presentedViewController || self.navigationController.isBeingDismissed) return;
    if (listen) {
        NSError *issue = nil;
        self.player = [[AVAudioPlayer alloc] initWithContentsOfURL:self.output error:&issue];
        self.player.delegate = self;
        if ([self.player play]) [self.preview setTitle:LTTitle(@"Остановить", @"Stop") forState:UIControlStateNormal];
        else self.status.text = issue.localizedDescription ?: LTTitle(@"Не удалось воспроизвести.", @"Playback failed.");
        return;
    }
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[self.output] applicationActivities:nil];
    sheet.popoverPresentationController.sourceView = self.share;
    sheet.popoverPresentationController.sourceRect = self.share.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}
@end

static void openEditor(UIView *source) {
    UIWindow *window = source.window;
    UIViewController *top = LTTopController(window);
    if ((source && (!window.isKeyWindow || ![source isDescendantOfView:top.viewIfLoaded])) ||
        !top.viewIfLoaded.window.isKeyWindow || top.isBeingDismissed || top.isBeingPresented ||
        [top isKindOfClass:UIAlertController.class] || [top isKindOfClass:UIDocumentPickerViewController.class] ||
        ([top isKindOfClass:UINavigationController.class] &&
         [((UINavigationController *)top).topViewController isKindOfClass:LTVoiceEditor.class])) return;
    LTVoiceEditor *editor = [LTVoiceEditor new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    BOOL pickImmediately = source != nil;
    [top presentViewController:nav animated:YES completion:^{
        if (pickImmediately && editor.view.window.isKeyWindow && !editor.presentedViewController) [editor pick];
    }];
}

@interface LTVoiceShortcut : UITapGestureRecognizer <UIGestureRecognizerDelegate>
@property(nonatomic, copy) NSString *option;
@end

@implementation LTVoiceShortcut
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    return LTEnabled(self.option);
}

- (void)openFile {
    if (self.state == UIGestureRecognizerStateRecognized && LTEnabled(self.option) && self.view.window)
        openEditor(self.view);
}
@end

static void installShortcut(NSString *className, NSString *option) {
    Class cls = NSClassFromString(className);
    BOOL supported = [cls isSubclassOfClass:UIView.class] && LTMethod(cls, @selector(didMoveToWindow), "v16@0:8");
    LTRecord(option, supported ? 0 : -1);
    if (!supported) return;
    LTAfter(className, @"didMoveToWindow", ^(UIView *bar) {
        if (!bar.window) return;
        for (UIGestureRecognizer *item in bar.gestureRecognizers)
            if ([item isKindOfClass:LTVoiceShortcut.class]) return;
        // A single-finger hold belongs to the native recorder.
        LTVoiceShortcut *tap = [LTVoiceShortcut new];
        tap.option = option;
        tap.delegate = tap;
        tap.numberOfTouchesRequired = 2;
        tap.cancelsTouchesInView = NO;
        tap.delaysTouchesEnded = NO;
        [tap addTarget:tap action:@selector(openFile)];
        [bar addGestureRecognizer:tap];
    });
}

void LTInstallVoiceEditor(void) {
    installShortcut(@"TTKCommentPanelFakeInputBarView", @"comments.voiceFile");
    installShortcut(@"_TtC17TikTokIMImplSwift18ChatInputStageView", @"chat.voiceFile");
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTVoiceEditor" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            openEditor(nil);
        }];
}
