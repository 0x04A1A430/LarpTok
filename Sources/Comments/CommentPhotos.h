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
    NSUInteger selected = NSNotFound;
#if __has_include(<UIKit/UIKit.h>)
    // Prefer the paging view actually on screen. Model indexes can belong to
    // unrelated fields on the detail controller and must not win over geometry.
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    NSMutableArray<NSNumber *> *viewDepths = [NSMutableArray array];
    if ([controller isKindOfClass:UIViewController.class]) {
        UIView *view = [(UIViewController *)controller viewIfLoaded];
        if (view) { [views addObject:view]; [viewDepths addObject:@0]; }
    }
    if ([controller isKindOfClass:UIView.class]) {
        [views addObject:controller]; [viewDepths addObject:@0];
    }
    for (NSUInteger head = 0; head < views.count && head < 360 && selected == NSNotFound; head++) {
        UIView *view = views[head];
        NSUInteger depth = viewDepths[head].unsignedIntegerValue;
        if ([view isKindOfClass:UICollectionView.class]) {
            UICollectionView *collection = (UICollectionView *)view;
            CGFloat mid = CGRectGetMidX(collection.contentOffset) + CGRectGetWidth(collection.bounds) / 2;
            for (NSIndexPath *path in collection.indexPathsForVisibleItems) {
                if ((NSUInteger)path.item >= all.count) continue;
                CGRect frame = [collection layoutAttributesForItemAtIndexPath:path].frame;
                if (selected == NSNotFound || fabs(CGRectGetMidX(frame) - mid) <
                    fabs(CGRectGetMidX([collection layoutAttributesForItemAtIndexPath:
                        [NSIndexPath indexPathForItem:(NSInteger)selected inSection:path.section]].frame) - mid))
                    selected = (NSUInteger)path.item;
            }
            if (selected != NSNotFound) break;
        }
        if ([view isKindOfClass:UIPageViewController.class]) {
            UIPageViewController *pages = (UIPageViewController *)view;
            for (UIView *child in pages.view.subviews) {
                if (depth < 10) { [views addObject:child]; [viewDepths addObject:@(depth + 1)]; }
            }
        }
        if ([view isKindOfClass:UIScrollView.class]) {
            UIScrollView *scroll = (UIScrollView *)view;
            if (scroll.pagingEnabled && scroll.bounds.size.width > 1 && scroll.contentSize.width > scroll.bounds.size.width * 1.5) {
                NSInteger page = (NSInteger)llround(scroll.contentOffset.x / scroll.bounds.size.width);
                if (page >= 0 && (NSUInteger)page < all.count) { selected = (NSUInteger)page; break; }
            } else if (scroll.pagingEnabled && scroll.bounds.size.height > 1 && scroll.contentSize.height > scroll.bounds.size.height * 1.5) {
                NSInteger page = (NSInteger)llround(scroll.contentOffset.y / scroll.bounds.size.height);
                if (page >= 0 && (NSUInteger)page < all.count) { selected = (NSUInteger)page; break; }
            }
        }
        if (depth < 10) for (UIView *child in view.subviews) {
            if (views.count >= 360) break;
            [views addObject:child]; [viewDepths addObject:@(depth + 1)];
        }
    }
#endif
    if (selected == NSNotFound) {
        NSMutableArray *pending = [NSMutableArray arrayWithObject:controller ?: NSNull.null];
        NSMutableSet *seen = [NSMutableSet set];
        NSArray<NSString *> *indexGetters = @[@"currentIndex", @"currentImageIndex", @"currentPage",
            @"pageIndex", @"currentPhotoIndex", @"selectedIndexPath"];
        for (NSUInteger head = 0; head < pending.count && head < 120 && selected == NSNotFound; head++) {
            id object = pending[head];
            if (!object || [object isKindOfClass:NSNull.class] ||
                [object isKindOfClass:NSString.class] || [object isKindOfClass:NSNumber.class]) continue;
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
                if (valueIndex != NSNotFound && valueIndex >= 0 && (NSUInteger)valueIndex < all.count) {
                    selected = (NSUInteger)valueIndex; break;
                }
            }
            if (selected != NSNotFound) break;
            NSMutableArray *children = [NSMutableArray array];
            for (Class cls = object_getClass(object); cls && cls != NSObject.class; cls = class_getSuperclass(cls)) {
                unsigned int count = 0;
                Ivar *ivars = class_copyIvarList(cls, &count);
                for (unsigned int i = 0; i < count && children.count < 48; i++) {
                    const char *raw = ivar_getName(ivars[i]);
                    const char *encoding = ivar_getTypeEncoding(ivars[i]);
                    if (!raw || !encoding || encoding[0] != '@') continue;
                    NSString *name = [NSString stringWithUTF8String:raw].lowercaseString;
                    id child = object_getIvar(object, ivars[i]);
                    if (!child || child == object || [child isKindOfClass:NSNull.class]) continue;
                    if ([name containsString:@"index"] || [name containsString:@"page"] ||
                        [name containsString:@"current"] || [name containsString:@"selected"]) {
                        if ([child isKindOfClass:NSNumber.class]) {
                            NSInteger value = [child integerValue];
                            if (value >= 0 && (NSUInteger)value < all.count &&
                                ![name containsString:@"count"] && ![name containsString:@"total"]) {
                                selected = (NSUInteger)value; break;
                            }
                        }
                    }
                    if (![child isKindOfClass:NSString.class] && ![child isKindOfClass:NSNumber.class])
                        [children addObject:child];
                }
                free(ivars);
            }
            if (selected != NSNotFound) break;
            for (id child in children) if (pending.count < 120) [pending addObject:child];
        }
    }
    if (selected == NSNotFound) selected = 0;
    return @[all[MIN(selected, all.count - 1)]];
}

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
