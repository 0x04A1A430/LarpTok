#import "Render.h"

AVAssetExportSession *LTVoiceExport(AVAssetTrack *source, LTClip clip, NSURL *output, NSError **issue) {
    if (!source || !output.isFileURL || !LTClipDuration(clip, CMTimeGetSeconds(source.timeRange.duration))) return nil;
    CMTime offset = CMTimeMakeWithSeconds(clip.start, 48000);
    CMTime length = CMTimeMakeWithSeconds(clip.end - clip.start, 48000);
    CMTimeRange cut = CMTimeRangeGetIntersection(source.timeRange,
        CMTimeRangeMake(CMTimeAdd(source.timeRange.start, offset), length));
    if (!CMTIMERANGE_IS_VALID(cut) || CMTIMERANGE_IS_EMPTY(cut)) return nil;
    AVMutableComposition *mix = [AVMutableComposition composition];
    NSMutableArray *parameters = [NSMutableArray array];
    BOOL echo = clip.effect == 2;
    for (int i = 0; i < (echo ? 2 : 1); i++) {
        AVMutableCompositionTrack *track = [mix addMutableTrackWithMediaType:AVMediaTypeAudio
            preferredTrackID:kCMPersistentTrackID_Invalid];
        CMTime at = i ? CMTimeMake(180, 1000) : kCMTimeZero;
        if (![track insertTimeRange:cut ofTrack:source atTime:at error:issue]) return nil;
        [track scaleTimeRange:CMTimeRangeMake(at, cut.duration) toDuration:CMTimeMultiplyByFloat64(cut.duration, 1 / clip.rate)];
        AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
        input.audioTimePitchAlgorithm = clip.effect == 1 ? AVAudioTimePitchAlgorithmVarispeed : AVAudioTimePitchAlgorithmSpectral;
        [input setVolume:echo ? (i ? 0.25f : 0.75f) : 1.0f atTime:at];
        [parameters addObject:input];
    }
    AVMutableAudioMix *audio = [AVMutableAudioMix audioMix];
    audio.inputParameters = parameters;
    AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:mix presetName:AVAssetExportPresetAppleM4A];
    if (![session.supportedFileTypes containsObject:AVFileTypeAppleM4A]) return nil;
    session.audioMix = audio;
    session.outputFileType = AVFileTypeAppleM4A;
    session.outputURL = output;
    return session;
}
