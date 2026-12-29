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

// Collection cells receive configWithComment: but expose no commentModel getter.
// Only keep a reference for the current binding, never after prepareForReuse.
static char LTBoundCommentKey;

static inline id LTCellComment(id cell) {
    return LTObject(cell, @"commentModel") ?: objc_getAssociatedObject(cell, &LTBoundCommentKey);
}

static inline void LTClearCellComment(id cell) {
    objc_setAssociatedObject(cell, &LTBoundCommentKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static inline BOOL LTWatchCommentBinding(Class cls, Class model, void (^refresh)(id)) {
    BOOL native = LTMethod(cls, NSSelectorFromString(@"commentModel"), "@16@0:8") != NULL;
    SEL bind = NSSelectorFromString(@"configWithComment:");
    Method method = LTMethod(cls, bind, "v24@0:8@16");
    if (!method || !model || !refresh) return NO;
    void (*original)(id, SEL, id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, bind, imp_implementationWithBlock(^(id cell, id comment) {
        if (!native) LTClearCellComment(cell);
        original(cell, bind, comment);
        if (!native && [comment isKindOfClass:model])
            objc_setAssociatedObject(cell, &LTBoundCommentKey, comment, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        refresh(cell);
    }), method_getTypeEncoding(method));
    return YES;
}
