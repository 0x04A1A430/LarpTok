#pragma once
#import <Foundation/Foundation.h>

NSURL *LTPublicURL(id candidate);
NSURL *LTMediaURL(id source);
NSURL *LTOriginalMedia(id post, id photo);
NSInteger LTOriginalVideoResolution(id post);
NSURL *LTHDVideo(id video, NSInteger *resolution);
