#pragma once
#import "../ModelAccess.h"
#import "../Post/VideoSource.h"

static inline NSArray<NSURL *> *LTPhotoURLsFromList(id images) {
    if (![images isKindOfClass:NSArray.class] || !((NSArray *)images).count) return @[];
    NSMutableOrderedSet<NSURL *> *photos = [NSMutableOrderedSet orderedSet];
    for (id image in images) {
        if ([image isKindOfClass:NSNull.class]) continue;
        NSURL *url = LTMediaURL(LTObject(image, @"originUrl")) ?: LTMediaURL(LTObject(image, @"cropUrl"));
        if (url) [photos addObject:url];
    }
    return photos.array;
}

static inline NSArray<NSURL *> *LTCommentPhotos(id comment) {
    if (!comment || [comment isKindOfClass:NSNull.class]) return @[];
    return LTPhotoURLsFromList(LTObject(comment, @"imageList"));
}

// Expanded comment photo viewers do not share the cell model getter. Walk
// getters and object ivars with small bounds until an object owns a photo list.
static inline NSArray<NSURL *> *LTCommentPhotoURLsInObject(id root) {
    if (!root || [root isKindOfClass:NSNull.class]) return @[];
    NSArray<NSString *> *listGetters = @[@"imageList", @"photos", @"images", @"photoList", @"imageModels", @"mediaList"];
    NSArray<NSString *> *objectGetters = @[@"commentModel", @"comment", @"model", @"awemeComment", @"selectedComment",
        @"currentComment", @"commentInfo", @"data", @"item", @"viewModel", @"config", @"source", @"content"];
    NSMutableArray *pending = [NSMutableArray arrayWithObject:root];
    NSMutableArray<NSNumber *> *depths = [NSMutableArray arrayWithObject:@0];
    NSMutableSet<NSNumber *> *seen = [NSMutableSet set];
    for (NSUInteger head = 0; head < pending.count && head < 256; head++) {
        id object = pending[head];
        NSUInteger depth = depths[head].unsignedIntegerValue;
        if (!object || [object isKindOfClass:NSNull.class]) continue;
        NSNumber *identity = @((uintptr_t)(__bridge void *)object);
        if ([seen containsObject:identity]) continue;
        [seen addObject:identity];
        if ([object isKindOfClass:NSString.class] || [object isKindOfClass:NSNumber.class] ||
            [object isKindOfClass:NSURL.class] || [object isKindOfClass:NSData.class]) continue;
        for (NSString *name in listGetters) {
            NSArray<NSURL *> *urls = LTPhotoURLsFromList(LTObject(object, name));
            if (urls.count) return urls;
        }
        if (depth >= 4) continue;
        NSMutableArray<id> *children = [NSMutableArray array];
        for (NSString *name in objectGetters) {
            id child = LTObject(object, name);
            if (child && child != object && ![child isKindOfClass:NSNull.class]) [children addObject:child];
        }
        if ([object isKindOfClass:NSArray.class]) {
            NSUInteger limit = MIN(((NSArray *)object).count, 16);
            for (NSUInteger i = 0; i < limit; i++) {
                id child = ((NSArray *)object)[i];
                if (child && ![child isKindOfClass:NSNull.class]) [children addObject:child];
            }
        } else if ([object isKindOfClass:NSDictionary.class]) {
            NSArray *values = ((NSDictionary *)object).allValues;
            for (NSUInteger i = 0; i < MIN(values.count, 16); i++) {
                id child = values[i];
                if (child && ![child isKindOfClass:NSNull.class]) [children addObject:child];
            }
        }
        if (depth < 3) {
            for (Class cls = object_getClass(object); cls && cls != NSObject.class; cls = class_getSuperclass(cls)) {
                unsigned int count = 0;
                Ivar *ivars = class_copyIvarList(cls, &count);
                for (unsigned int i = 0; i < count && pending.count < 256; i++) {
                    const char *encoding = ivar_getTypeEncoding(ivars[i]);
                    if (!encoding || encoding[0] != '@') continue;
                    id child = object_getIvar(object, ivars[i]);
                    if (child && child != object && ![child isKindOfClass:NSNull.class]) [children addObject:child];
                }
                free(ivars);
                if (children.count >= 64) break;
            }
        }
        for (id child in children) {
            if (pending.count >= 256) break;
            [pending addObject:child];
            [depths addObject:@(depth + 1)];
        }
    }
    return @[];
}

// Resolve the photo currently on screen in an expanded comment photo viewer.
// Viewers keep the photo list on the model, while the visible page lives on a
// paging controller or scroll view. Only fall back to the first photo when the
// viewer exposes no usable index at all.
static inline NSArray<NSURL *> *LTCommentCurrentPhoto(id controller, NSArray<NSURL *> *all) {
    if (!all.count) return @[];
    if (all.count == 1) return @[all.firstObject];
    NSMutableArray *pending = [NSMutableArray arrayWithObject:controller ?: NSNull.null];
    NSMutableSet *seen = [NSMutableSet set];
    NSUInteger selected = NSNotFound;
    NSArray<NSString *> *indexGetters = @[@"currentIndex", @"currentImageIndex", @"index", @"selectedIndex",
        @"currentPage", @"pageIndex", @"currentPhotoIndex", @"selectedIndexPath"];
    for (NSUInteger head = 0; head < pending.count && head < 96 && selected == NSNotFound; head++) {
        id object = pending[head];
        if (!object || [object isKindOfClass:NSNull.class]) continue;
        NSNumber *ident = @((uintptr_t)(__bridge void *)object);
        if ([seen containsObject:ident]) continue;
        [seen addObject:ident];
        for (NSString *name in indexGetters) {
            id value = LTObject(object, name);
            NSInteger valueIndex = NSNotFound;
            if ([value isKindOfClass:NSNumber.class]) valueIndex = [(NSNumber *)value integerValue];
            else if ([value isKindOfClass:NSIndexPath.class]) {
                id item = [value respondsToSelector:NSSelectorFromString(@"item")] ? [value valueForKey:@"item"] : nil;
                id row = [value respondsToSelector:NSSelectorFromString(@"row")] ? [value valueForKey:@"row"] : nil;
                if ([item isKindOfClass:NSNumber.class] && [item integerValue] >= 0) valueIndex = [item integerValue];
                else if ([row isKindOfClass:NSNumber.class]) valueIndex = [row integerValue];
            }
            else if ([value isKindOfClass:NSString.class]) valueIndex = [(NSString *)value integerValue];
            if (valueIndex != NSNotFound && valueIndex >= 0 && (NSUInteger)valueIndex < all.count) {
                selected = (NSUInteger)valueIndex;
                break;
            }
        }
        if (selected != NSNotFound) break;
#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
        if ([object isKindOfClass:UIViewController.class]) {
            UIViewController *vc = object;
            for (UIView *view in vc.viewIfLoaded.subviews) [pending addObject:view];
        }
        if ([object isKindOfClass:UIView.class]) {
            for (UIView *child in ((UIView *)object).subviews) [pending addObject:child];
        }
        if ([object isKindOfClass:UIPageViewController.class]) {
            id current = ((UIPageViewController *)object).viewControllers.firstObject;
            if (current) [pending insertObject:current atIndex:0];
        }
        if ([object isKindOfClass:UICollectionView.class]) {
            NSArray<NSIndexPath *> *visible = [((UICollectionView *)object) indexPathsForVisibleItems];
            NSIndexPath *path = nil;
            for (NSIndexPath *candidate in visible) {
                if (!path || candidate.item < path.item) path = candidate;
            }
            if (path && (NSUInteger)path.item < all.count) selected = (NSUInteger)path.item;
        }
        if ([object isKindOfClass:UIScrollView.class]) {
            UIScrollView *scroll = (UIScrollView *)object;
            CGFloat pageWidth = scroll.bounds.size.width;
            CGFloat pageHeight = scroll.bounds.size.height;
            if (scroll.pagingEnabled && pageWidth > 1 && scroll.contentSize.width > pageWidth * 1.5) {
                NSInteger page = (NSInteger)llround(scroll.contentOffset.x / pageWidth);
                if (page >= 0 && (NSUInteger)page < all.count) selected = (NSUInteger)page;
            } else if (scroll.pagingEnabled && pageHeight > 1 && scroll.contentSize.height > pageHeight * 1.5) {
                NSInteger page = (NSInteger)llround(scroll.contentOffset.y / pageHeight);
                if (page >= 0 && (NSUInteger)page < all.count) selected = (NSUInteger)page;
            }
        }
#endif
        if (pending.count < 64) {
            for (Class cls = object_getClass(object); cls && cls != NSObject.class; cls = class_getSuperclass(cls)) {
                unsigned int count = 0;
                Ivar *ivars = class_copyIvarList(cls, &count);
                for (unsigned int i = 0; i < count && pending.count < 64; i++) {
                    const char *encoding = ivar_getTypeEncoding(ivars[i]);
                    if (!encoding || encoding[0] != '@') continue;
                    id child = object_getIvar(object, ivars[i]);
                    if (child && child != object && ![child isKindOfClass:NSNull.class] &&
                        ![child isKindOfClass:NSString.class] && ![child isKindOfClass:NSNumber.class])
                        [pending addObject:child];
                }
                free(ivars);
            }
        }
    }
    if (selected == NSNotFound) selected = 0;
    return @[all[MIN(selected, all.count - 1)]];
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
