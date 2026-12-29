#pragma once
#import <Foundation/Foundation.h>

NSURL *LTPublicURL(id candidate);
NSURL *LTMediaURL(id source);
NSURL *LTOriginalMedia(id post, id photo);
NSURL *LTHDVideo(id video, NSInteger *resolution);
