#import "../Runtime.h"
#import "Accent.h"
#import <string.h>

static UIColor *heartColor;
static NSHashTable<UIImageView *> *icons;
static NSSet<NSString *> *containers;
static char redKey, originalKey, appliedKey;

// Only inspect small bitmaps under like controls. A recycled white outline
// must stay white even when the previous item in that cell was liked.
static BOOL redHeart(UIImage *image) {
    if (!image || image.size.width > 64 || image.size.height > 64 ||
        image.renderingMode == UIImageRenderingModeAlwaysTemplate || image.images.count) return NO;
    NSNumber *cached = objc_getAssociatedObject(image, &redKey);
    if (cached) return cached.boolValue;
    CGImageRef source = image.CGImage;
    if (!source) return NO;
    unsigned char pixels[64][4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(pixels, 8, 8, 8, 32, space,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!ctx) return NO;
    CGContextDrawImage(ctx, CGRectMake(0, 0, 8, 8), source);
    CGContextRelease(ctx);
    unsigned visible = 0, red = 0;
    for (unsigned i = 0; i < 64; ++i) {
        unsigned char *p = pixels[i];
        if (p[3] >= 96) ++visible;
        if (LTHeartPixel(p[0], p[1], p[2], p[3])) ++red;
    }
    BOOL result = red >= 3 && red * 2 >= visible;
    objc_setAssociatedObject(image, &redKey, @(result), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static char animSourceKey, animMappedKey;

// The like burst swaps a red frame sequence into animationImages. Repaint the
// frames themselves so the heart is accent-colored during the animation too.
static void paintAnimationFrames(UIImageView *icon) {
    if (!heartColor || !NSThread.isMainThread) return;
    NSArray<UIImage *> *frames = icon.animationImages;
    if (!frames.count) return;
    if (frames == objc_getAssociatedObject(icon, &animSourceKey) ||
        frames == objc_getAssociatedObject(icon, &animMappedKey)) return;
    NSMutableArray<UIImage *> *mapped = nil;
    NSUInteger index = 0;
    for (UIImage *frame in frames) {
        UIImage *tinted = redHeart(frame)
            ? [frame imageWithTintColor:heartColor renderingMode:UIImageRenderingModeAlwaysOriginal] : nil;
        if (tinted) {
            if (!mapped) mapped = [frames mutableCopy];
            mapped[index] = tinted;
        }
        index++;
    }
    objc_setAssociatedObject(icon, &animSourceKey, frames, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (mapped) {
        NSArray<UIImage *> *copy = [mapped copy];
        objc_setAssociatedObject(icon, &animMappedKey, copy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        icon.animationImages = copy;
    }
}

static void paint(UIImageView *icon, BOOL refresh) {
    paintAnimationFrames(icon);
    UIImage *current = icon.image;
    UIImage *last = objc_getAssociatedObject(icon, &appliedKey);
    if (!refresh && current == last) return;
    UIImage *source = last && current == last ? objc_getAssociatedObject(icon, &originalKey) : current;
    BOOL tinted = source.renderingMode == UIImageRenderingModeAlwaysTemplate;
    CGFloat tr = 0, tg = 0, tb = 0, ta = 0;
    BOOL redTint = [icon.tintColor getRed:&tr green:&tg blue:&tb alpha:&ta] &&
        ta > 0.2 && tr > 0.65 && tg < 0.45 && tb < 0.55;
    UIImage *mapped = heartColor && (redHeart(source) || (tinted && redTint))
        ? [source imageWithTintColor:heartColor renderingMode:UIImageRenderingModeAlwaysOriginal] : nil;
    if (!mapped && !last) return;
    objc_setAssociatedObject(icon, &originalKey, mapped ? source : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(icon, &appliedKey, mapped, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (mapped) [icons addObject:icon];
    else [icons removeObject:icon];
    if (current != (mapped ?: source)) icon.image = mapped ?: source;
}

static void visit(UIView *root, unsigned depth) {
    if (!heartColor || ![root isKindOfClass:UIView.class]) return;
    if ([root isKindOfClass:UIImageView.class]) paint((UIImageView *)root, NO);
    if (depth) for (UIView *child in root.subviews) visit(child, depth - 1);
}

void LTCaptureHeart(UIView *view) {
    if ([containers containsObject:NSStringFromClass(view.class)]) visit(view, 6);
    else if ([view isKindOfClass:UITableViewCell.class]) visit(LTObject(view, @"likeButton"), 4);
}

static void syncLike(id element) {
    if (!heartColor || !NSThread.isMainThread) return;
    visit(LTObject(element, @"i18nTitleButton"), 3);
    visit(LTObject(element, @"standardPortraitButtonView"), 4);
}

static UIView *findLikeControl(UIView *root, unsigned depth) {
    if (![root isKindOfClass:UIView.class]) return nil;
    static NSMapTable<Class, NSNumber *> *likeClasses;
    if (!likeClasses) likeClasses = [NSMapTable weakToStrongObjectsMapTable];
    NSNumber *cached = [likeClasses objectForKey:root.class];
    BOOL isLike = cached ? cached.boolValue :
        [NSStringFromClass(root.class).lowercaseString containsString:@"like"];
    if (!cached) [likeClasses setObject:@(isLike) forKey:root.class];
    if (isLike) return root;
    if (!depth) return nil;
    for (UIView *child in root.subviews) {
        UIView *found = findLikeControl(child, depth - 1);
        if (found) return found;
    }
    return nil;
}

static void syncCommentLike(id cell) {
    UIView *like = LTObject(cell, @"likeButton");
    if (!like) like = findLikeControl(cell, 4);
    if (like) visit(like, 6);
}

static void installLikeViews(void) {
    icons = [NSHashTable weakObjectsHashTable];
    containers = [NSSet setWithArray:@[
        @"_TtC24TikTokFeedInteractionBiz23PlayInteractionLikeView",
        @"TTKStoryLikeButton", @"TTKCommentInteractionLikeView",
        @"TTKNearbyFeedCellInteractionLikeView", @"TTKPOIDetailVideoListCellInteractionLikeView"
    ]];
    for (NSString *name in containers) {
        if ([NSClassFromString(name) isSubclassOfClass:UIView.class])
            LTAfter(name, @"layoutSubviews", ^(id view) { visit(view, 6); });
    }
    for (NSString *name in @[@"AWECommentPanelBaseCell", @"_TtC17TikTokCommentImpl23TTKCommentTableViewCell",
                             @"_TtC17TikTokCommentImpl28TTKCommentCollectionViewCell"]) {
        LTAfter(name, @"layoutSubviews", ^(id cell) {
            if (!heartColor) return;
            syncCommentLike(cell);
        });
    }
    // Comment like buttons change image inside updateLikeState, not layout.
    for (NSString *name in @[@"AWECommentPanelBaseCell", @"_TtC17TikTokCommentImpl23TTKCommentTableViewCell",
                             @"_TtC17TikTokCommentImpl28TTKCommentCollectionViewCell"]) {
        Class cellClass = NSClassFromString(name);
        SEL state = NSSelectorFromString(@"updateLikeStateWithAnimation:animated:");
        Method method = cellClass ? class_getInstanceMethod(cellClass, state) : NULL;
        const char *encoding = method ? method_getTypeEncoding(method) : NULL;
        if (!method || (strcmp(encoding, "v24@0:8B16B20") && strcmp(encoding, "v24@0:8c16c20"))) continue;
        void (*prior)(id, SEL, BOOL, BOOL) = (void *)method_getImplementation(method);
        class_replaceMethod(cellClass, state, imp_implementationWithBlock(^(id cell, BOOL animated, BOOL animate) {
            (void)animated;
            (void)animate;
            prior(cell, state, animated, animate);
            if (!heartColor || !NSThread.isMainThread) return;
            syncCommentLike(cell);
            __weak id weakCell = cell;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{ syncCommentLike(weakCell); });
        }), encoding);
    }
    for (NSString *event in @[@"containerWillDisplay", @"componentViewDidLoad", @"mountStateDidUpdate"]) {
        LTAfter(@"TTKPlayInteractionLikeElement", event, ^(id element) { syncLike(element); });
    }
    LTAfter(@"TTKStoryLikeButton", @"refreshButtonImage", ^(id button) { visit(button, 2); });
    LTAfter(@"TTKLikeAnimationHelper", @"stopLikeAnimation", ^(id helper) {
        if (heartColor) visit(LTObject(helper, @"iconView"), 2);
    });
    Class cls = NSClassFromString(@"TTKLikeAnimationHelper");
    SEL sel = NSSelectorFromString(@"playLikeAnimationWithIconView:");
    Method m = LTMethod(cls, sel, "v24@0:8@16");
    if (!m) return;
    void (*original)(id, SEL, id) = (void *)method_getImplementation(m);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id helper, UIView *icon) {
        visit(icon, 6);
        original(helper, sel, icon);
        if (!heartColor || !NSThread.isMainThread) return;
        visit(icon, 6);
        __weak UIView *weakIcon = icon;
        for (NSNumber *delay in @[@0.08, @0.25, @0.4, @0.65]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{ visit(weakIcon, 6); });
        }
    }), method_getTypeEncoding(m));
}

void LTRefreshHearts(UIColor *color) {
    heartColor = color;
    if (color && !icons) installLikeViews();
    for (UIImageView *icon in icons.allObjects) paint(icon, YES);
}
