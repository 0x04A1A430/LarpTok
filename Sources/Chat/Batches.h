#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

// A movie ends the preceding photo group, even when it still has space.
static inline BOOL LTStartPhotoGroup(NSUInteger previousPhotoCount) {
    return previousPhotoCount == 0 || previousPhotoCount >= 9;
}

// Leave room for frame rounding, distribute the tail instead of exporting a tiny final clip.
static inline NSUInteger LTVideoParts(double seconds) {
    if (!isfinite(seconds) || seconds <= 0 || seconds > 86400) return 0;
    return seconds <= 60 ? 1 : (NSUInteger)ceil(seconds / 59.5);
}
