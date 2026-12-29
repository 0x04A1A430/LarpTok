#import "Capture.h"
#import "../Runtime.h"

@interface LTVoiceCapture ()
@property(nonatomic, strong) AVAudioRecorder *recorder;
@property(nonatomic, copy) AVAudioSessionCategory previous;
@property(nonatomic, copy) AVAudioSessionMode mode;
@property(nonatomic) AVAudioSessionCategoryOptions options;
@end

@implementation LTVoiceCapture
- (void)restore {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (!self.previous) return;
    // Do not change the route if TikTok took the session back during an interruption.
    if ([session.category isEqual:AVAudioSessionCategoryPlayAndRecord] &&
        [session.mode isEqual:AVAudioSessionModeDefault] &&
        session.categoryOptions == AVAudioSessionCategoryOptionDefaultToSpeaker) {
        NSError *error = nil;
        if (![session setCategory:self.previous mode:self.mode options:self.options error:&error])
            LTRecord(@"voice.restoreError", 1);
    }
    self.previous = nil;
}

- (BOOL)start:(NSError **)error {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (self.recorder || session.recordPermission != AVAudioSessionRecordPermissionGranted ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    self.previous = session.category;
    self.mode = session.mode;
    self.options = session.categoryOptions;
    if (![session setCategory:AVAudioSessionCategoryPlayAndRecord mode:AVAudioSessionModeDefault
        options:AVAudioSessionCategoryOptionDefaultToSpeaker error:error]) {
        self.previous = nil;
        return NO;
    }
    if (![session setActive:YES error:error]) { [self restore]; return NO; }
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"m4a"]];
    NSDictionary *settings = @{AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVSampleRateKey: @44100,
                               AVNumberOfChannelsKey: @1, AVEncoderBitRateKey: @96000};
    self.recorder = [[AVAudioRecorder alloc] initWithURL:url settings:settings error:error];
    if ([self.recorder record]) return YES;
    [self.recorder deleteRecording];
    self.recorder = nil;
    [self restore];
    return NO;
}

- (NSTimeInterval)duration {
    return self.recorder.isRecording ? self.recorder.currentTime : -1;
}

- (NSURL *)finish {
    NSURL *url = self.recorder.url;
    [self.recorder stop];
    self.recorder = nil;
    [self restore];
    return url;
}

- (void)dealloc {
    [_recorder stop];
    [_recorder deleteRecording];
    [self restore];
}
@end
