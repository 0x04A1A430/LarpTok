#pragma once
#import <AVFoundation/AVFoundation.h>

@interface LTVoiceCapture : NSObject
@property(nonatomic, readonly) NSTimeInterval duration;
- (BOOL)start:(NSError **)error;
- (NSURL *)finish;
@end
