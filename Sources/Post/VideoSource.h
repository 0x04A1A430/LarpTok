#pragma once
#import <Foundation/Foundation.h>

NSURL *LTPublicURL(id candidate);
NSURL *LTMediaURL(id source);
NSURL *LTOriginalMedia(id post, id photo);
NSInteger LTOriginalVideoResolution(id post);
NSURL *LTHDVideo(id video, NSInteger *resolution);
NSArray<NSURL *> *LTOriginalVideoURLs(id post);
NSArray<NSURL *> *LTStandardVideoURLs(id video);
NSDictionary<NSNumber *, NSArray<NSURL *> *> *LTHDChoices(id video);
BOOL LTVideoCanRetry(NSInteger code, NSUInteger attempt, NSUInteger count);
