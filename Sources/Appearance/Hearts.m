#import "../Runtime.h"
#import "Accent.h"

static UIColor *heartColor;
static NSHashTable<UIImageView *> *icons;
static NSHashTable<UILabel *> *counts;
static NSSet<NSString *> *containers;
static char redKey, originalKey, appliedKey, originalTextColorKey;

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
    BOOL result = red >= 4 && red * 4 >= visible * 3;
    objc_setAssociatedObject(image, &redKey, @(result), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static void paint(UIImageView *icon, BOOL refresh) {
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

static void paintCount(UILabel *label) {
    if (!label || !heartColor) return;
    UIColor *saved = objc_getAssociatedObject(label, &originalTextColorKey);
    if (!saved) {
        saved = label.textColor ?: UIColor.secondaryLabelColor;
        objc_setAssociatedObject(label, &originalTextColorKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [counts addObject:label];
    }
    if (![label.textColor isEqual:heartColor]) label.textColor = heartColor;
}

static void visit(UIView *root, unsigned depth) {
    if (!heartColor || ![root isKindOfClass:UIView.class]) return;
    if ([root isKindOfClass:UIImageView.class]) paint((UIImageView *)root, NO);
    if ([root isKindOfClass:UILabel.class]) paintCount((UILabel *)root);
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
    NSString *name = NSStringFromClass(root.class).lowercaseString;
    if ([name containsString:@"like"]) return root;
    if (!depth) return nil;
    for (UIView *child in root.subviews) {
        UIView *found = findLikeControl(child, depth - 1);
        if (found) return found;
    }
    return nil;
}

static void installLikeViews(void) {
    icons = [NSHashTable weakObjectsHashTable];
    counts = [NSHashTable weakObjectsHashTable];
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
            UIView *like = LTObject(cell, @"likeButton");
            if (!like) like = findLikeControl(cell, 4);
            if (like) visit(like, 6);
        });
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
        original(helper, sel, icon);
        if (!heartColor || !NSThread.isMainThread) return;
        visit(icon, 2);
        __weak UIView *weakIcon = icon;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 650 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            visit(weakIcon, 2);
        });
    }), method_getTypeEncoding(m));
}

void LTRefreshHearts(UIColor *color) {
    heartColor = color;
    if (color && !icons) installLikeViews();
    for (UIImageView *icon in icons.allObjects) paint(icon, YES);
    for (UILabel *label in counts.allObjects) {
        UIColor *saved = objc_getAssociatedObject(label, &originalTextColorKey);
        if (saved) {
            label.textColor = color ?: saved;
            if (!color) objc_setAssociatedObject(label, &originalTextColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}
