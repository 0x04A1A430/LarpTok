#import "../Runtime.h"
#import "Render.h"
#import "Capture.h"
#import <PhotosUI/PhotosUI.h>
#import "Attachment.h"

typedef enum { LTVoiceListen, LTVoiceShare, LTVoiceCopy, LTVoiceAttach } LTVoiceAction;

extern UIViewController *LTCurrentUnlockedChat(void);

static UIViewController *composerPage(UIView *source, BOOL comments) {
    if (!source.window) return nil;
    if (!comments) {
        UIViewController *chat = LTCurrentUnlockedChat();
        return chat.viewIfLoaded && [source isDescendantOfView:chat.viewIfLoaded] ? chat : nil;
    }
    Class panel = NSClassFromString(@"TTKCommentPanelViewController");
    for (UIResponder *parent = source.nextResponder; parent; parent = parent.nextResponder)
        if ([parent isKindOfClass:panel]) return (UIViewController *)parent;
    return nil;
}

// Keep the destination inside the composer that opened the editor. A generic
// text or URL paste handler cannot accept a voice attachment.
static UIView *audioReceiver(UIView *view) {
    if (!view.window || view.hidden || view.alpha < 0.01 || !view.userInteractionEnabled) return nil;
    if ([view isKindOfClass:UITextView.class]) {
        UITextView *field = (UITextView *)view;
        if (!field.editable || field.isSecureTextEntry || field.hasText) return nil;
    }
    if ([view isKindOfClass:UITextField.class]) {
        UITextField *field = (UITextField *)view;
        if (!field.enabled || field.isSecureTextEntry || field.hasText) return nil;
    }
    if ([view respondsToSelector:@selector(canPasteItemProviders:)] &&
        [view respondsToSelector:@selector(pasteItemProviders:)] &&
        LTVoiceAcceptsAudio(view.pasteConfiguration.acceptableTypeIdentifiers)) return view;
    for (UIView *child in view.subviews) {
        UIView *target = audioReceiver(child);
        if (target) return target;
    }
    return nil;
}

@interface LTTrimSlider : UISlider
@property(nonatomic, strong) UILabel *caption;
@end

@implementation LTTrimSlider
- (void)step:(float)delta {
    if (!self.enabled) return;
    self.value += delta;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (void)accessibilityIncrement { [self step:0.1f]; }
- (void)accessibilityDecrement { [self step:-0.1f]; }

- (UIStackView *)row:(NSString *)title {
    self.accessibilityLabel = title;
    self.caption = [UILabel new];
    self.caption.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    self.caption.adjustsFontForContentSizeCategory = YES;
    self.caption.numberOfLines = 0;
    self.caption.isAccessibilityElement = NO;
    UIStackView *track = [UIStackView new];
    track.spacing = 8;
    for (NSNumber *direction in @[@(-1), @1]) {
        BOOL forward = direction.intValue > 0;
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:[NSString localizedStringWithFormat:forward ? @"+%.1f" : @"−%.1f", 0.1]
                forState:UIControlStateNormal];
        button.isAccessibilityElement = NO; // VoiceOver adjusts the slider by the same step.
        [button.widthAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [button addTarget:self action:forward ? @selector(accessibilityIncrement) : @selector(accessibilityDecrement)
            forControlEvents:UIControlEventTouchUpInside];
        [track addArrangedSubview:button];
    }
    [track insertArrangedSubview:self atIndex:1];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[self.caption, track]];
    row.axis = UILayoutConstraintAxisVertical;
    return row;
}

- (void)refreshTime {
    self.accessibilityValue = [NSString localizedStringWithFormat:LTTitle(@"%.2f с", @"%.2f s"), self.value];
    self.caption.text = [NSString stringWithFormat:@"%@   %@", self.accessibilityLabel, self.accessibilityValue];
}
@end

@interface LTVoiceEditor : UIViewController <UIDocumentPickerDelegate, PHPickerViewControllerDelegate, AVAudioPlayerDelegate>
@property(nonatomic, strong) AVURLAsset *asset;
@property(nonatomic, strong) AVURLAsset *loadingAsset;
@property(nonatomic, strong) AVAssetTrack *track;
@property(nonatomic, strong) AVAssetExportSession *job;
@property(nonatomic, strong) AVAudioPlayer *player;
@property(nonatomic, strong) NSURL *access, *output;
@property(nonatomic, strong) UILabel *status, *times;
@property(nonatomic, strong) LTTrimSlider *start, *end;
@property(nonatomic, strong) UISegmentedControl *rate, *effect;
@property(nonatomic, strong) UIButton *selectFile, *preview, *share;
@property(nonatomic, strong) UIButton *record, *photos;
@property(nonatomic, strong) LTVoiceCapture *capture;
@property(nonatomic, strong) NSTimer *clock;
@property(nonatomic, strong) NSURL *temporaryInput;
@property(nonatomic, strong) NSProgress *importProgress;
@property(nonatomic, strong) UIStackView *controls;
@property(nonatomic, weak) UIView *sourceBar, *receiver;
@property(nonatomic, weak) UIViewController *sourcePage;
@property(nonatomic, copy) NSString *account, *target;
@property(nonatomic) BOOL comments, closed, busy;
@property(nonatomic) NSUInteger actionVersion;
@property(nonatomic) double duration;
@property(nonatomic) NSInteger copyVersion;
- (void)loadInput:(NSURL *)url temporary:(BOOL)temporary;
@end

static void removeClip(NSURL *url) {
    NSError *issue = nil;
    if (url && ![NSFileManager.defaultManager removeItemAtURL:url error:&issue] && issue.code != NSFileNoSuchFileError)
        LTRecord(@"voice.cleanupError", 1);
}

@implementation LTVoiceEditor
- (void)dealloc {
    [_clock invalidate];
    [_importProgress cancel];
    [_asset cancelLoading];
    [_loadingAsset cancelLoading];
    [_job cancelExport];
    [_player stop];
    [_access stopAccessingSecurityScopedResource];
    removeClip(_output);
    removeClip(_temporaryInput);
}

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    CGFloat height = LTEnabled(@"menu.compact") ? 44 : 52;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:height].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

static UIStackView *voiceCard(NSArray<UIView *> *items, CGFloat spacing) {
    UIStackView *card = [[UIStackView alloc] initWithArrangedSubviews:items];
    card.axis = UILayoutConstraintAxisVertical;
    card.spacing = spacing;
    card.layoutMarginsRelativeArrangement = YES;
    card.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(spacing, 16, spacing, 16);
    card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    NSNumber *radius = [NSUserDefaults.standardUserDefaults objectForKey:@"larptok.menu.radius"];
    card.layer.cornerRadius = radius ? MIN(24, MAX(0, radius.doubleValue)) : 12;
    return card;
}

- (void)pauseForBackground:(NSNotification *)note {
    if (self.closed) return;
    self.actionVersion++;
    self.copyVersion = -1;
    [self stop];
    if (self.capture) [self finishRecording];
}

- (void)audioInterrupted:(NSNotification *)note {
    NSNumber *type = note.userInfo[AVAudioSessionInterruptionTypeKey];
    if (self.closed || !type || type.unsignedIntegerValue != AVAudioSessionInterruptionTypeBegan) return;
    if (self.capture) [self finishRecording];
    if (self.player) [self stop];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pauseForBackground:)
        name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(audioInterrupted:)
        name:AVAudioSessionInterruptionNotification object:AVAudioSession.sharedInstance];
    self.title = LTTitle(@"Редактор голоса", @"Voice editor");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(closePanel)];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    self.selectFile = [self button:LTTitle(@"Выбрать аудио или видео", @"Choose audio or video") action:@selector(pick)];
    self.record = [self button:LTTitle(@"Записать голос", @"Record voice") action:@selector(recordTapped)];
    self.photos = [self button:LTTitle(@"Видео из «Фото»", @"Video from Photos") action:@selector(pickVideo)];
    self.preview = [self button:LTTitle(@"Прослушать", @"Preview") action:@selector(play)];
    self.share = [self button:LTTitle(@"Экспорт M4A", @"Export M4A") action:@selector(exportFile)];
    UIButton *copy = [self button:LTTitle(@"Скопировать M4A на 2 минуты", @"Copy M4A for 2 minutes") action:@selector(copyAudio)];
    self.status = [UILabel new];
    self.status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.status.adjustsFontForContentSizeCategory = YES;
    self.times = [UILabel new];
    self.times.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium];
    self.times.numberOfLines = self.status.numberOfLines = 0;
    self.status.textColor = UIColor.secondaryLabelColor;
    self.status.text = LTTitle(@"Оригинал останется без изменений. Отправка через меню iOS.",
                               @"The original is unchanged. Share through iOS.");
    self.start = [LTTrimSlider new];
    self.end = [LTTrimSlider new];
    self.rate = [[UISegmentedControl alloc] initWithItems:@[@"0.5×", @"0.75×", @"1×", @"1.25×", @"1.5×", @"2×"]];
    self.rate.selectedSegmentIndex = 2;
    self.effect = [[UISegmentedControl alloc] initWithItems:@[LTTitle(@"Обычный", @"Natural"),
        LTTitle(@"Тон по скорости", @"Pitch by rate"), LTTitle(@"Эхо", @"Echo")]];
    self.effect.selectedSegmentIndex = 0;
    for (UIControl *field in @[self.start, self.end, self.rate, self.effect])
        [field addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    self.rate.accessibilityLabel = LTTitle(@"Скорость", @"Speed");
    self.effect.accessibilityLabel = LTTitle(@"Эффект", @"Effect");
    UIButton *reset = [self button:LTTitle(@"Сбросить изменения", @"Reset edits") action:@selector(resetEdits)];
    UIStackView *trim = voiceCard(@[
        [self.start row:LTTitle(@"Начало", @"Start")], [self.end row:LTTitle(@"Конец", @"End")],
        self.rate, self.effect, self.times], 14);
    UIStackView *actions = voiceCard(@[self.preview, self.share, copy, reset], 0);
    if (self.receiver) {
        UIButton *attach = [self button:LTTitle(@"Вставить аудио в поле ввода", @"Insert audio into composer")
                                action:@selector(attachAudio)];
        [actions insertArrangedSubview:attach atIndex:1];
    }
    self.controls = [[UIStackView alloc] initWithArrangedSubviews:@[trim, actions]];
    self.controls.hidden = YES;
    UIStackView *sources = voiceCard(@[self.record, self.photos, self.selectFile], 0);
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[sources, self.status, self.controls]];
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

- (void)cancelPending {
    if (self.closed) return;
    self.closed = YES;
    self.actionVersion++;
    [self stop];
    [self.loadingAsset cancelLoading];
    self.loadingAsset = nil;
    [self.clock invalidate];
    self.clock = nil;
    self.capture = nil;
    [self.importProgress cancel];
    self.importProgress = nil;
    [self.job cancelExport];
    self.job = nil;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed || !self.navigationController.presentingViewController)
        [self cancelPending];
}

- (void)closePanel {
    [self cancelPending];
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

- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    if (player != self.player) return;
    [self stop];
    LTRecord(@"voice.playbackError", 1);
    self.status.text = error.localizedDescription ?: LTTitle(@"Не удалось воспроизвести.", @"Playback failed.");
}

- (void)setBusy:(BOOL)busy {
    _busy = busy;
    self.start.enabled = self.end.enabled = self.rate.enabled = self.effect.enabled = !busy;
    self.record.enabled = !busy || self.capture != nil;
    self.selectFile.enabled = self.photos.enabled = self.controls.userInteractionEnabled = !busy;
}

- (void)recordTapped {
    if (self.capture) { [self finishRecording]; return; }
    if (!self.view.window.isKeyWindow || self.presentedViewController || self.busy || self.closed) return;
    [self stop];
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (![NSBundle.mainBundle objectForInfoDictionaryKey:@"NSMicrophoneUsageDescription"] ||
        session.recordPermission == AVAudioSessionRecordPermissionDenied) {
        self.status.text = LTTitle(@"Микрофон недоступен. Проверьте разрешение TikTok в настройках iPhone.",
                                   @"Microphone unavailable. Check TikTok permissions in iPhone settings.");
        return;
    }
    if (session.recordPermission == AVAudioSessionRecordPermissionUndetermined) {
        __weak LTVoiceEditor *weak = self;
        [session requestRecordPermission:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!weak || weak.closed || weak.busy) return;
                weak.status.text = granted ? LTTitle(@"Нажмите «Записать голос», чтобы начать.", @"Tap Record voice to start.")
                                           : LTTitle(@"Нет доступа к микрофону.", @"Microphone access denied.");
            });
        }];
        return;
    }
    LTVoiceCapture *capture = [LTVoiceCapture new];
    NSError *issue = nil;
    if (![capture start:&issue]) {
        self.status.text = issue.localizedDescription ?: LTTitle(@"Запись недоступна.", @"Recording unavailable.");
        return;
    }
    self.capture = capture;
    [self setBusy:YES];
    [self.record setTitle:LTTitle(@"Остановить запись", @"Stop recording") forState:UIControlStateNormal];
    self.status.text = LTTitle(@"Идёт запись…", @"Recording…");
    __weak LTVoiceEditor *weak = self;
    self.clock = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
        LTVoiceEditor *editor = weak;
        if (!editor.capture) { [timer invalidate]; return; }
        double seconds = editor.capture.duration;
        if (seconds < 0 || !editor.view.window.isKeyWindow) { [editor finishRecording]; return; }
        editor.status.text = [NSString stringWithFormat:LTTitle(@"Запись · %.1f с", @"Recording · %.1f s"), seconds];
    }];
}

- (void)finishRecording {
    [self.clock invalidate];
    self.clock = nil;
    NSURL *url = [self.capture finish];
    self.capture = nil;
    [self setBusy:NO];
    [self.record setTitle:LTTitle(@"Записать голос", @"Record voice") forState:UIControlStateNormal];
    if (url) [self loadInput:url temporary:YES];
}

- (void)pickVideo {
    if (self.closed || self.busy || self.presentedViewController) return;
    [self stop];
    PHPickerConfiguration *config = [PHPickerConfiguration new];
    config.filter = PHPickerFilter.videosFilter;
    config.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider = results.firstObject.itemProvider;
    if (!provider || self.closed || self.busy) return;
    [self setBusy:YES];
    self.status.text = LTTitle(@"Загружаю видео…", @"Loading video…");
    __weak LTVoiceEditor *weak = self;
    self.importProgress = [provider loadFileRepresentationForTypeIdentifier:UTTypeMovie.identifier
        completionHandler:^(NSURL *source, NSError *error) {
            NSURL *url = nil;
            NSError *issue = error;
            if (source.isFileURL && !issue && weak) {
                NSString *suffix = source.pathExtension.length ? source.pathExtension : @"mov";
                NSURL *copy = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
                    URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:suffix]];
                // Photos releases the source as soon as this callback returns.
                if ([NSFileManager.defaultManager copyItemAtURL:source toURL:copy error:&issue]) url = copy;
                else removeClip(copy);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                LTVoiceEditor *editor = weak;
                if (!editor || editor.closed || editor.importProgress.cancelled || editor.navigationController.isBeingDismissed) {
                    removeClip(url);
                    [editor setBusy:NO];
                    editor.importProgress = nil;
                    return;
                }
                editor.importProgress = nil;
                [editor setBusy:NO];
                if (url) [editor loadInput:url temporary:YES];
                else {
                    LTRecord(@"voice.importError", 1);
                    editor.status.text = issue.localizedDescription ?: LTTitle(@"Не удалось открыть видео.", @"Could not open video.");
                }
            });
        }];
}

- (void)pick {
    if (self.closed || self.busy || self.presentedViewController) return;
    [self stop];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeAudio, UTTypeMovie] asCopy:NO];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self loadInput:urls.firstObject temporary:NO];
}

- (void)loadInput:(NSURL *)url temporary:(BOOL)temporary {
    if (!url.isFileURL || self.closed || self.busy) {
        if (temporary) removeClip(url);
        return;
    }
    [self setBusy:YES];
    // Keep the current edit intact until the new source has a usable audio track.
    [self.loadingAsset cancelLoading];
    BOOL scoped = !temporary && [url startAccessingSecurityScopedResource];
    self.status.text = LTTitle(@"Читаю аудиодорожку…", @"Reading audio track…");
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    self.loadingAsset = asset;
    __weak LTVoiceEditor *weak = self;
    [asset loadTracksWithMediaType:AVMediaTypeAudio completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
        AVAssetTrack *track = nil;
        for (AVAssetTrack *candidate in tracks) {
            if (!LTUsableVoiceDuration(CMTimeGetSeconds(candidate.timeRange.duration))) continue;
            if (!track || candidate.enabled) track = candidate;
            if (candidate.enabled) break;
        }
        double duration = track ? CMTimeGetSeconds(track.timeRange.duration) : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            LTVoiceEditor *editor = weak;
            if (editor.loadingAsset != asset || !LTUsableVoiceDuration(duration) || error) {
                if (scoped) [url stopAccessingSecurityScopedResource];
                if (temporary) removeClip(url);
                if (editor.loadingAsset != asset) return;
                LTRecord(@"voice.importError", 1);
                editor.loadingAsset = nil;
                [editor setBusy:NO];
                editor.status.text = error.localizedDescription ?: LTTitle(@"Нет подходящей аудиодорожки.", @"No usable audio track.");
                return;
            }
            editor.loadingAsset = nil;
            [editor setBusy:NO];
            [editor.access stopAccessingSecurityScopedResource];
            removeClip(editor.temporaryInput);
            editor.temporaryInput = temporary ? url : nil;
            editor.access = scoped ? url : nil;
            editor.asset = asset;
            LTRecord(@"voice.imported", 1);
            editor.track = track;
            editor.duration = duration;
            editor.start.maximumValue = editor.end.maximumValue = (float)duration;
            editor.controls.hidden = NO;
            [editor resetEdits];
        });
    }];
}

- (LTClip)clip {
    static const double rates[] = {0.5, 0.75, 1, 1.25, 1.5, 2};
    NSInteger i = self.rate.selectedSegmentIndex;
    return (LTClip){self.start.value, MIN(self.duration, self.end.value), i >= 0 && i < 6 ? rates[i] : 1,
                    (int)self.effect.selectedSegmentIndex};
}

- (void)resetEdits {
    if (self.busy || self.closed) return;
    self.start.value = 0;
    self.end.value = self.end.maximumValue;
    self.rate.selectedSegmentIndex = 2;
    self.effect.selectedSegmentIndex = 0;
    [self changed:nil];
}

- (void)changed:(UIControl *)sender {
    [self stop];
    removeClip(self.output);
    self.output = nil;
    if (sender == self.start) self.start.value = LTTrimValue(self.start.value, self.end.value, self.duration, YES);
    if (sender == self.end) self.end.value = LTTrimValue(self.end.value, self.start.value, self.duration, NO);
    [self.start refreshTime];
    [self.end refreshTime];
    LTClip clip = [self clip];
    self.times.text = [NSString localizedStringWithFormat:LTTitle(@"Длительность   %.2f с", @"Duration   %.2f s"),
                       LTClipDuration(clip, self.duration)];
    self.status.text = self.temporaryInput ? LTTitle(@"Звук готов к обработке", @"Audio ready to edit") : self.asset.URL.lastPathComponent;
}

- (void)play {
    if (self.player.isPlaying) { [self stop]; return; }
    [self render:LTVoiceListen];
}

- (void)exportFile {
    [self stop];
    [self render:LTVoiceShare];
}

- (void)copyAudio {
    [self stop];
    self.copyVersion = UIPasteboard.generalPasteboard.changeCount;
    [self render:LTVoiceCopy];
}

- (void)attachAudio {
    [self stop];
    [self render:LTVoiceAttach];
}

- (void)insertAudio:(NSData *)data {
    UIView *bar = self.sourceBar, *destination = self.receiver;
    NSItemProvider *provider = LTVoiceAttachment(data);
    if (!provider) return;
    NSArray *items = @[provider];
    // TikTok can recycle the same input bar for another conversation or post.
    UIViewController *page = composerPage(bar, self.comments);
    if (!destination || !page || page != self.sourcePage || bar.window != self.view.window ||
        !LTEnabled(self.comments ? @"comments.voiceFile" : @"chat.voiceFile") ||
        !LTChatSessionMatches(self.account, self.target, LTChatAccount(), LTVoiceTarget(page, self.comments)) ||
        audioReceiver(bar) != destination ||
        ![destination canPasteItemProviders:items]) {
        self.status.text = LTTitle(@"Поле ввода недоступно или не принимает M4A. Используйте экспорт.",
                                    @"The composer is unavailable or cannot accept M4A. Use Export.");
        LTRecord(@"voice.attachmentUnavailable", 1);
        return;
    }
    [destination pasteItemProviders:items];
    LTRecord(@"voice.attachmentRequested", 1);
    [self closePanel];
}

- (void)render:(LTVoiceAction)action {
    if (!self.track || self.busy || self.closed) return;
    if (self.output && ![NSFileManager.defaultManager isReadableFileAtPath:self.output.path]) self.output = nil;
    if (self.output) { [self useClip:action]; return; }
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
    [self setBusy:YES];
    self.status.text = LTTitle(@"Обработка…", @"Processing…");
    NSUInteger version = self.actionVersion;
    __weak LTVoiceEditor *weak = self;
    [job exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            LTVoiceEditor *editor = weak;
            if (editor.job != job) { removeClip(url); return; }
            editor.job = nil;
            [editor setBusy:NO];
            if (job.status != AVAssetExportSessionStatusCompleted) {
                if (job.status == AVAssetExportSessionStatusFailed) LTRecord(@"voice.exportError", 1);
                removeClip(url);
                editor.status.text = job.error.localizedDescription ?: LTTitle(@"Экспорт прерван.", @"Export interrupted.");
                return;
            }
            editor.output = url;
            LTRecord(@"voice.exported", 1);
            editor.status.text = LTTitle(@"Аудио готово", @"Audio ready");
            if (editor.actionVersion == version) [editor useClip:action];
        });
    }];
}

- (void)useClip:(LTVoiceAction)action {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (!self.view.window.isKeyWindow || self.presentedViewController || self.navigationController.isBeingDismissed) return;
    if (action == LTVoiceCopy || action == LTVoiceAttach) {
        NSURL *url = self.output;
        NSUInteger version = self.actionVersion;
        __weak LTVoiceEditor *weak = self;
        [self setBusy:YES];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSError *issue = nil;
            NSNumber *size = nil;
            [url getResourceValue:&size forKey:NSURLFileSizeKey error:&issue];
            NSData *data = LTVoiceClipboardSize(size.unsignedLongLongValue)
                ? [NSData dataWithContentsOfURL:url options:0 error:&issue] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                LTVoiceEditor *editor = weak;
                [editor setBusy:NO];
                if (!editor || editor.actionVersion != version || editor.output != url || editor.navigationController.isBeingDismissed ||
                    !editor.view.window.isKeyWindow || editor.presentedViewController ||
                    UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
                if (!LTVoiceClipboardSize(data.length)) {
                    editor.status.text = issue.localizedDescription ?: LTTitle(@"Для файлов больше 16 МБ используйте экспорт.",
                        @"Use Export for files larger than 16 MB.");
                    return;
                }
                if (action == LTVoiceAttach) {
                    [editor insertAudio:data];
                    return;
                }
                UIPasteboard *board = UIPasteboard.generalPasteboard;
                if (editor.copyVersion != board.changeCount) {
                    editor.status.text = LTTitle(@"Копирование отменено. Чтобы скопировать аудио, нажмите ещё раз.",
                                                  @"Copy cancelled. Tap again to copy the audio.");
                    return;
                }
                [board setItems:@[@{UTTypeMPEG4Audio.identifier: data}]
                    options:@{UIPasteboardOptionLocalOnly: @YES,
                              UIPasteboardOptionExpirationDate: [NSDate dateWithTimeIntervalSinceNow:120]}];
                editor.status.text = LTTitle(@"M4A скопирован на 2 минуты. Вставка доступна только в приложениях с поддержкой аудио.",
                                              @"M4A copied for 2 minutes. Paste only works in apps that accept audio.");
                UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, editor.status.text);
            });
        });
        return;
    }
    if (action == LTVoiceListen) {
        NSError *issue = nil;
        self.player = [[AVAudioPlayer alloc] initWithContentsOfURL:self.output error:&issue];
        self.player.delegate = self;
        if ([self.player play]) [self.preview setTitle:LTTitle(@"Остановить", @"Stop") forState:UIControlStateNormal];
        else {
            [self stop];
            LTRecord(@"voice.playbackError", 1);
            self.status.text = issue.localizedDescription ?: LTTitle(@"Не удалось воспроизвести.", @"Playback failed.");
        }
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
    if (source) {
        editor.comments = [source isKindOfClass:NSClassFromString(@"TTKCommentPanelFakeInputBarView")];
        editor.sourcePage = composerPage(source, editor.comments);
        editor.account = LTChatAccount();
        editor.target = LTVoiceTarget(editor.sourcePage, editor.comments);
        if (editor.account && editor.target) {
            editor.sourceBar = source;
            editor.receiver = audioReceiver(source);
        }
    }
    UINavigationController *nav = LTMenuNavigation(editor, NO);
    [top presentViewController:nav animated:YES completion:nil];
}

@interface LTVoiceShortcut : UITapGestureRecognizer <UIGestureRecognizerDelegate>
@property(nonatomic, copy) NSString *option;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic, weak) UITextView *chatField;
- (void)updateButton;
@end

static UITextView *inputField(UIView *view, Class cls) {
    if (view.hidden || view.alpha < 0.01) return nil;
    if ([view isKindOfClass:cls]) return (UITextView *)view;
    for (UIView *child in view.subviews) {
        UITextView *field = inputField(child, cls);
        if (field) return field;
    }
    return nil;
}

// Place the shortcut only in the empty end of the input. Preserve the native
// recorder, mention controls, placeholder and any pre-existing accessory.
static BOOL overlapsControl(UIView *view, UIButton *own, CGRect rect) {
    for (UIView *child in view.subviews) {
        if (child == own || child.hidden || child.alpha < 0.01 || !CGRectIntersectsRect(child.frame, rect)) continue;
        if ([child isKindOfClass:UIControl.class] || [child isKindOfClass:UIImageView.class]) return YES;
        if ([child isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)child;
            if (!label.text.length) continue;
            CGRect text = [label textRectForBounds:label.bounds limitedToNumberOfLines:label.numberOfLines];
            if (CGRectIntersectsRect([label convertRect:text toView:view], rect)) return YES;
        } else if (overlapsControl(child, own, [view convertRect:rect toView:child])) return YES;
    }
    return NO;
}

@implementation LTVoiceShortcut
- (void)updateButton {
    UIView *bar = self.view;
    BOOL chat = [self.option isEqual:@"chat.voiceFile"];
    if (!bar.window || !LTEnabled(self.option) || bar.hidden) { self.button.hidden = YES; return; }
    UIView *area = nil;
    CGFloat reserved = 80;
    if (chat) {
        UITextView *field = self.chatField;
        if (!field || ![field isDescendantOfView:bar]) {
            Class cls = NSClassFromString(@"_TtC17TikTokIMImplSwiftP33_0440A4F47D4EC7CA59C3FD900FF502E217ChatInputTextView");
            if ([cls isSubclassOfClass:UITextView.class]) self.chatField = field = inputField(bar, cls);
        }
        if (field.hasText || field.isFirstResponder || !field.editable) { self.button.hidden = YES; return; }
        area = field;
    } else {
        area = LTObject(bar, @"textBgView");
        UILabel *label = LTObject(bar, @"placeholderLabel");
        if ([label isKindOfClass:UILabel.class] && !label.hidden)
            reserved = MAX(reserved, label.intrinsicContentSize.width + 12);
    }
    if (![area isKindOfClass:UIView.class] || ![area isDescendantOfView:bar]) { self.button.hidden = YES; return; }
    for (UIView *v = area; v && v != bar; v = v.superview) {
        if (v.hidden || v.alpha < 0.01) { self.button.hidden = YES; return; }
    }
    if (!self.button) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        button.accessibilityLabel = LTTitle(@"Редактор голоса", @"Voice editor");
        [button setTitle:LTTitle(@"Аудио", @"Audio") forState:UIControlStateNormal];
        [button addTarget:self action:@selector(openButton) forControlEvents:UIControlEventTouchUpInside];
        button.hidden = YES;
        self.button = button;
    }
    CGRect field = [area convertRect:area.bounds toView:bar];
    CGFloat width = MAX(44, ceil(self.button.intrinsicContentSize.width + 6));
    if (!LTVoiceButtonFits(field.size.width, field.size.height, reserved, width)) { self.button.hidden = YES; return; }
    BOOL rtl = area.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat x = rtl ? CGRectGetMinX(field) + 4 : CGRectGetMaxX(field) - 4 - width;
    CGFloat height = MIN(44, field.size.height);
    CGRect rect = CGRectMake(x, CGRectGetMidY(field) - height / 2, width, height);
    if (!CGRectContainsRect(bar.bounds, rect) || overlapsControl(bar, self.button, rect)) {
        self.button.hidden = YES;
        return;
    }
    if (self.button.superview != bar) [bar addSubview:self.button];
    self.button.frame = rect;
    self.button.hidden = NO;
}

- (void)openButton {
    [self updateButton];
    if (!self.button.hidden && self.button.window.isKeyWindow) openEditor(self.view);
}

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
    NSHashTable *shortcuts = NSHashTable.weakObjectsHashTable;
    LTAfter(className, @"didMoveToWindow", ^(UIView *bar) {
        if (!bar.window) return;
        for (UIGestureRecognizer *item in bar.gestureRecognizers)
            if ([item isKindOfClass:LTVoiceShortcut.class]) {
                [(LTVoiceShortcut *)item updateButton];
                return;
            }
        // A single-finger hold belongs to the native recorder.
        LTVoiceShortcut *tap = [LTVoiceShortcut new];
        tap.option = option;
        tap.delegate = tap;
        tap.numberOfTouchesRequired = 2;
        tap.cancelsTouchesInView = NO;
        tap.delaysTouchesEnded = NO;
        [tap addTarget:tap action:@selector(openFile)];
        [bar addGestureRecognizer:tap];
        [shortcuts addObject:tap];
        [tap updateButton];
    });
    LTAfter(className, @"layoutSubviews", ^(UIView *bar) {
        for (UIGestureRecognizer *item in bar.gestureRecognizers)
            if ([item isKindOfClass:LTVoiceShortcut.class]) [(LTVoiceShortcut *)item updateButton];
    });
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if ([note.object isEqual:option])
            for (LTVoiceShortcut *tap in shortcuts.allObjects) [tap updateButton];
    }];
    if ([option isEqual:@"chat.voiceFile"])
        for (NSString *event in @[UITextViewTextDidBeginEditingNotification, UITextViewTextDidEndEditingNotification,
                                  UITextViewTextDidChangeNotification])
            [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                for (LTVoiceShortcut *tap in shortcuts.allObjects)
                    if (tap.chatField == note.object) [tap updateButton];
            }];
}

void LTInstallVoiceEditor(void) {
    installShortcut(@"TTKCommentPanelFakeInputBarView", @"comments.voiceFile");
    installShortcut(@"_TtC17TikTokIMImplSwift18ChatInputStageView", @"chat.voiceFile");
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTVoiceEditor" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            openEditor(nil);
        }];
}
