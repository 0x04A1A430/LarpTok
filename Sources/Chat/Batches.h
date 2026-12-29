#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

static inline NSUInteger LTPhotoGroups(NSUInteger count) {
    return count / 9 + (count % 9 != 0);
}

static inline NSRange LTPhotoGroup(NSUInteger count, NSUInteger index) {
    if (index >= LTPhotoGroups(count)) return NSMakeRange(NSNotFound, 0);
    NSUInteger first = index * 9;
    return NSMakeRange(first, MIN(count - first, 9));
}

// Leave room for frame rounding, distribute the tail instead of exporting a tiny final clip.
static inline NSUInteger LTVideoParts(double seconds) {
    if (!isfinite(seconds) || seconds <= 0 || seconds > 86400) return 0;
    return seconds <= 60 ? 1 : (NSUInteger)ceil(seconds / 59.5);
}
