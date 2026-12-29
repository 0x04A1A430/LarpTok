#pragma once
#import "../ModelAccess.h"
#import "../Post/VideoSource.h"

static inline NSArray<NSURL *> *LTCommentPhotos(id comment) {
    NSArray *images = LTObject(comment, @"imageList");
    if (![images isKindOfClass:NSArray.class] || !images.count) return @[];
    NSMutableOrderedSet<NSURL *> *photos = [NSMutableOrderedSet orderedSet];
    for (id image in images) {
        NSURL *url = LTMediaURL(LTObject(image, @"originUrl")) ?: LTMediaURL(LTObject(image, @"cropUrl"));
        if (url) [photos addObject:url];
    }
    return photos.array;
}
