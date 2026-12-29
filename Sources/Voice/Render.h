#pragma once
#import <AVFoundation/AVFoundation.h>
#import "Clip.h"

AVAssetExportSession *LTVoiceExport(AVAssetTrack *source, LTClip clip, NSURL *output, NSError **issue);
