#import "../Runtime.h"
#import "../Region.h"
#import "../Runtime/Visibility.h"
#import "VideoPosition.h"
#import "Translate.h"
#import "Input.h"
#import "CommentPhotos.h"
#import "Style.h"
#import "../Feed/Author.h"
#import "../Post/Formats.h"

extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);
extern void LTExportFilesSilent(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);

static BOOL showPhotos, showFlags, styleEnabled;

static void readCellOptions(void) {
    showPhotos = LTEnabled(@"comments.photo");
    showFlags = LTEnabled(@"comments.flags");
    styleEnabled = LTEnabled(@"comments.typography");
}
static char detailButtonKey, detailPhotosKey;
static NSHashTable<UIView *> *commentCells;
static NSHashTable<UIViewController *> *detailControllers;

static char styleKey;

static char reviewTabKey;

// Hide the Reviews header tab ("Reviews 5,135" next to "Comments 43"). Runs
// on every panel layout beside styleCommentHeader: find any label/button
// whose text starts with a review word and hide its tab container. Unconditional.
static void hideReviewsTab(UIView *root) {
    if (![root isKindOfClass:UIView.class] || !root.window) return;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (pending.count && visited++ < 400) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        NSString *text = nil;
        if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
        else if ([view isKindOfClass:UIButton.class]) text = [((UIButton *)view) titleForState:UIControlStateNormal];
        NSString *lower = [text.lowercaseString ?: @"" stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        BOOL review = lower.length && lower.length <= 48 &&
            ([lower hasPrefix:@"review"] || [lower hasPrefix:@"отзыв"] ||
             [lower rangeOfString:@" reviews"].location != NSNotFound ||
             [lower rangeOfString:@" отзыв"].location != NSNotFound);
        if (review) {
            // Hide the matched control and any tight wrappers around it, then
            // thin same-row siblings (the tab underline indicator).
            UIView *target = view;
            for (int i = 0; i < 3; i++) {
                UIView *parent = target.superview;
                if (!parent || parent == root) break;
                BOOL tight = CGRectGetWidth(parent.bounds) <= CGRectGetWidth(target.bounds) + 16 &&
                             CGRectGetHeight(parent.bounds) <= CGRectGetHeight(target.bounds) + 16;
                if (!tight) break;
                target = parent;
            }
            if (!target.hidden) {
                target.hidden = YES;
                objc_setAssociatedObject(target, &reviewTabKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                LTRecord(@"comments.reviewsTab", 1);
            }
            UIView *row = target.superview;
            if (row && row != root) for (UIView *sibling in row.subviews) {
                if (sibling == target || sibling.hidden) continue;
                if (CGRectGetHeight(sibling.bounds) <= 6 && CGRectGetWidth(sibling.bounds) > 0) {
                    sibling.hidden = YES;
                    objc_setAssociatedObject(sibling, &reviewTabKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
        }
        for (UIView *child in view.subviews) {
            if (pending.count >= 400) break;
            [pending addObject:child];
        }
    }
}

static void styleCell(UIView *cell, BOOL enabled) {
    UIView *card = objc_getAssociatedObject(cell, &styleKey);
    if (!enabled && !card) return;
    LTCommentStyle style = LTCommentStyleForCell(cell, enabled);
    UIView *content = enabled ? LTObject(cell, @"contentView") : nil;
    if (style == LTCommentPlain || ![content isKindOfClass:UIView.class] ||
        ![content isDescendantOfView:cell] || content.bounds.size.width < 160 || content.bounds.size.height < 32) {
        if (card) {
            [card removeFromSuperview];
            objc_setAssociatedObject(cell, &styleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!card) {
        card = [UIView new];
        card.userInteractionEnabled = NO;
        card.accessibilityElementsHidden = YES;
        UIView *rail = [UIView new];
        rail.layer.cornerRadius = 1;
        UIColor *railColor = LTObject(NSClassFromString(@"LTMenuColors"), @"accent") ?: [UIColor colorWithRed:254/255.0 green:44/255.0 blue:85/255.0 alpha:1];
        rail.backgroundColor = [railColor colorWithAlphaComponent:0.55];
        [card addSubview:rail];
        objc_setAssociatedObject(cell, &styleKey, card, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"comments.style", 1);
    }
    // Leave TikTok's text, media, gestures and accessibility ordering untouched.
    if (card.superview != content) [content insertSubview:card atIndex:0];
    BOOL reply = style == LTCommentReply;
    BOOL rtl = content.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat inset = reply ? 32 : 6;
    card.frame = UIEdgeInsetsInsetRect(content.bounds, UIEdgeInsetsMake(2, rtl ? 6 : inset, 2, rtl ? inset : 6));
    card.layer.cornerRadius = reply ? 10 : 14;
    card.backgroundColor = reply ? UIColor.quaternarySystemFillColor : UIColor.tertiarySystemFillColor;
    UIView *rail = card.subviews.firstObject;
    rail.hidden = !reply;
    if (reply) rail.frame = CGRectMake(rtl ? card.bounds.size.width - 6 : 4, 8, 2, card.bounds.size.height - 16);
}

static void resetButton(UIButton *button) {
    if (button.tracking) [button cancelTrackingWithEvent:nil];
    if (button && !button.hidden) button.hidden = YES;
}

static void updateDetailButton(UIViewController *controller, BOOL rescan) {
    if (![controller isKindOfClass:UIViewController.class] || !NSThread.isMainThread) return;
    UIView *view = controller.viewIfLoaded;
    if (![view isKindOfClass:UIView.class]) return;
    [detailControllers addObject:controller];
    NSArray<NSURL *> *urls = objc_getAssociatedObject(controller, &detailPhotosKey);
    if (rescan || !urls.count) {
        urls = LTCommentPhotoURLsInObject(controller);
        objc_setAssociatedObject(controller, &detailPhotosKey, urls.count ? urls : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIButton *button = objc_getAssociatedObject(view, &detailButtonKey);
    CGRect safe = view.safeAreaLayoutGuide.layoutFrame;
    if (!showPhotos || !urls.count || !view.window || CGRectGetWidth(safe) < 56 || CGRectGetHeight(safe) < 120) {
        resetButton(button);
        return;
    }
    if (!button) {
        __weak UIViewController *weakOwner = controller;
        UIAction *save = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.down.to.line"]
            identifier:nil handler:^(UIAction *action) {
                UIViewController *owner = weakOwner;
                UIView *host = owner.viewIfLoaded;
                UIButton *sender = action.sender;
                if (!host || !host.window.isKeyWindow || sender.hidden || sender.superview != host ||
                    !LTEnabled(@"comments.photo")) return;
                NSArray<NSURL *> *all = LTCommentPhotoURLsInObject(owner);
                if (!all.count) all = objc_getAssociatedObject(owner, &detailPhotosKey);
                NSArray<NSURL *> *current = LTCommentCurrentPhoto(owner, all);
                if (!current.count) { [host setNeedsLayout]; return; }
                LTRecord(@"comments.photo", 1);
                LTExportFilesSilent(LTTopController(host.window), current, @"Comment", LTImage);
            }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
        LTStyleDownloadButton(button);
        objc_setAssociatedObject(view, &detailButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (button.superview != view) [view addSubview:button];
    NSString *label = LTTitle(@"Сохранить фото", @"Save photo");
    if (![button.accessibilityLabel isEqual:label]) button.accessibilityLabel = label;
    CGRect frame = CGRectMake(CGRectGetMaxX(safe) - 16 - 44, CGRectGetMinY(safe) + 54, 44, 44);
    if (!CGRectEqualToRect(button.frame, frame)) button.frame = frame;
    if (view.subviews.lastObject != button) [view bringSubviewToFront:button];
    if (button.hidden) button.hidden = NO;
}

static void installDetailPhotoButton(void) {
    NSString *name = @"TTKCommentPhotoDetailContainerViewController";
    Class cls = NSClassFromString(name);
    if (![cls isSubclassOfClass:UIViewController.class]) return;
    LTAfter(name, @"viewDidLayoutSubviews", ^(UIViewController *controller) {
        updateDetailButton(controller, NO);
    });
    SEL appear = @selector(viewDidAppear:);
    Method method = LTMethod(cls, appear, "v20@0:8B16");
    if (method) {
        void (*original)(id, SEL, BOOL) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, appear, imp_implementationWithBlock(^(UIViewController *controller, BOOL animated) {
            original(controller, appear, animated);
            updateDetailButton(controller, YES);
        }), method_getTypeEncoding(method));
    }
}

static char flagKey, colorKey, appliedColorKey, nameHandleKey, originalNameKey;

static UILabel *commentNameLabel(id cell) {
    UIView *name = LTObject(cell, @"nameLabel");
    if ([name isKindOfClass:UILabel.class]) return (UILabel *)name;
    if (![name isKindOfClass:UIView.class]) return nil;
    NSMutableArray<UIView *> *pending = name.subviews.mutableCopy;
    while (pending.count) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        if ([view isKindOfClass:UILabel.class]) return (UILabel *)view;
        [pending addObjectsFromArray:view.subviews];
    }
    return nil;
}

static void resetCommentHandle(id cell) {
    UILabel *label = commentNameLabel(cell);
    NSString *applied = objc_getAssociatedObject(cell, &nameHandleKey);
    NSString *original = objc_getAssociatedObject(cell, &originalNameKey);
    if (label && applied && original && [label.text isEqual:applied]) {
        label.text = original.length ? original : nil;
        [label invalidateIntrinsicContentSize];
    }
    objc_setAssociatedObject(cell, &nameHandleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(cell, &originalNameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void commentHandleForCell(id cell) {
    if (!LTEnabled(@"display.handle")) { resetCommentHandle(cell); return; }
    UILabel *label = commentNameLabel(cell);
    if (!label) return;
    id comment = LTCellComment(cell);
    NSString *handle = LTAuthorHandle(LTObject(comment, @"author"));
    NSString *applied = objc_getAssociatedObject(cell, &nameHandleKey);
    if (!handle.length) {
        NSString *original = objc_getAssociatedObject(cell, &originalNameKey);
        if (applied && original && [label.text isEqual:applied]) {
            label.text = original.length ? original : nil;
            [label invalidateIntrinsicContentSize];
        }
        objc_setAssociatedObject(cell, &nameHandleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(cell, &originalNameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    NSString *text = [@"@" stringByAppendingString:handle];
    if (!applied) {
        objc_setAssociatedObject(cell, &originalNameKey, label.text ?: @"",
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL changed = ![label.text isEqual:text];
    if (changed) {
        label.text = text;
        [label invalidateIntrinsicContentSize];
    }
    if (![text isEqual:applied]) {
        objc_setAssociatedObject(cell, &nameHandleKey, text, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (changed) [cell setNeedsLayout];
    }
}

static NSString *countryFlag(id author) {
    for (NSString *name in @[@"region", @"countryCode", @"accountRegion", @"country"]) {
        NSString *flag = LTRegionFlag(LTObject(author, name));
        if (flag) return flag;
    }
    return nil;
}

static void flagForCell(id cell) {
    UILabel *label = objc_getAssociatedObject(cell, &flagKey);
    if (!showFlags) { label.hidden = YES; return; }
    UIView *name = LTObject(cell, @"nameLabel");
    NSString *flag = countryFlag(LTObject(LTCellComment(cell), @"author"));
    if (!flag || ![name isKindOfClass:UIView.class] || !name.superview || name.hidden) {
        label.hidden = YES;
        return;
    }
    if (!label) {
        label = [UILabel new];
        label.font = [UIFont systemFontOfSize:13];
        label.userInteractionEnabled = NO;
        objc_setAssociatedObject(cell, &flagKey, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        LTRecord(@"comments.flags", 1);
    }
    if (label.superview != name.superview) [name.superview addSubview:label];
    if (![label.text isEqual:flag]) label.text = flag;
    CGFloat x = CGRectGetMaxX(name.frame) + 4;
    label.frame = CGRectMake(x, CGRectGetMidY(name.frame) - 9, 20, 18);
    label.hidden = x + 20 > CGRectGetWidth(name.superview.bounds);
}

static NSHashTable<UIView *> *panels;
static char blurKey, backgroundBoundsKey, backgroundModeKey, backgroundPercentKey;
static char whitenSavedKey;

static CGFloat safeColorAlpha(UIColor *color) {
    if (![color isKindOfClass:UIColor.class]) return 0;
    CGColorRef cg = color.CGColor;
    return cg ? CGColorGetAlpha(cg) : 0;
}

static UIVisualEffectView *ensureBlur(UIView *view) {
    UIVisualEffectView *blur = objc_getAssociatedObject(view, &blurKey);
    if (!blur || blur.superview != view) {
        if (blur) [blur removeFromSuperview];
        blur = [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        blur.userInteractionEnabled = NO;
        blur.accessibilityElementsHidden = YES;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        blur.frame = view.bounds;
        [view insertSubview:blur atIndex:0];
        objc_setAssociatedObject(view, &blurKey, blur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return blur;
}

static UIColor *ltSurfacePrior(UIView *view, BOOL *captured, BOOL *fresh) {
    UIColor *prior = objc_getAssociatedObject(view, &colorKey);
    UIColor *applied = objc_getAssociatedObject(view, &appliedColorKey);
    // A renderer or theme change can replace the native color while
    // transparency is active. Never restore the previous theme over it.
    if (prior && ![applied isEqual:view.backgroundColor]) {
        objc_setAssociatedObject(view, &colorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view, &appliedColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        prior = nil;
    }
    *captured = prior != nil;
    *fresh = NO;
    if (prior) return prior;
    // A surface already tinted by applySurface must not be re-captured as its
    // own prior on a later clearSurface pass; only capture virgin colors.
    if (applied) return nil;
    return view.backgroundColor;
}

static void applySurface(UIView *view, BOOL addBlur) {
    if (![view isKindOfClass:UIView.class]) return;
    BOOL captured = NO, fresh = NO;
    UIColor *prior = ltSurfacePrior(view, &captured, &fresh);
    UIColor *applied = objc_getAssociatedObject(view, &appliedColorKey);
    if (!LTEnabled(@"comments.transparent")) {
        UIVisualEffectView *blur = objc_getAssociatedObject(view, &blurKey);
        if (blur) {
            [blur removeFromSuperview];
            objc_setAssociatedObject(view, &blurKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (captured) {
            view.backgroundColor = prior;
            objc_setAssociatedObject(view, &colorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, &appliedColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!prior || safeColorAlpha(prior) < 0.6) return;
    if (!captured) objc_setAssociatedObject(view, &colorKey, prior, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    double percent = [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.comments.transparency"];
    CGFloat alpha = safeColorAlpha(prior) * (1 - MIN(100, MAX(0, percent)) / 100.0);
    UIColor *color = [prior colorWithAlphaComponent:alpha];
    if (![color isEqual:view.backgroundColor]) view.backgroundColor = color;
    if (addBlur) {
        UIVisualEffectView *blur = ensureBlur(view);
        if (!CGRectEqualToRect(blur.frame, view.bounds)) blur.frame = view.bounds;
    } else {
        UIVisualEffectView *old = objc_getAssociatedObject(view, &blurKey);
        if (old) {
            [old removeFromSuperview];
            objc_setAssociatedObject(view, &blurKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    if (![applied isEqual:color])
        objc_setAssociatedObject(view, &appliedColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void clearSurface(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    if (!LTEnabled(@"comments.transparent")) {
        applySurface(view, NO);
        return;
    }
    BOOL captured = NO, fresh = NO;
    UIColor *prior = ltSurfacePrior(view, &captured, &fresh);
    UIColor *applied = objc_getAssociatedObject(view, &appliedColorKey);
    if (!prior || safeColorAlpha(prior) <= 0.01) return;
    if (!captured) objc_setAssociatedObject(view, &colorKey, prior, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIVisualEffectView *blur = objc_getAssociatedObject(view, &blurKey);
    if (blur) {
        [blur removeFromSuperview];
        objc_setAssociatedObject(view, &blurKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (![view.backgroundColor isEqual:UIColor.clearColor]) view.backgroundColor = UIColor.clearColor;
    if (![applied isEqual:UIColor.clearColor])
        objc_setAssociatedObject(view, &appliedColorKey, UIColor.clearColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL accentColor(UIColor *color) {
    if (![color isKindOfClass:UIColor.class]) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a] || a < 0.05) return NO;
    CGFloat hi = fmax(r, fmax(g, b)), lo = fmin(r, fmin(g, b));
    return hi - lo > 0.12 && hi > 0.25;
}

static BOOL accentImage(UIImage *image) {
    if (!image || image.size.width > 64 || image.size.height > 64 || image.images.count) return NO;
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
    unsigned visible = 0, colored = 0;
    for (unsigned i = 0; i < 64; ++i) {
        unsigned char *p = pixels[i];
        if (p[3] < 96) continue;
        ++visible;
        unsigned hi = MAX(p[0], MAX(p[1], p[2])), lo = MIN(p[0], MIN(p[1], p[2]));
        if (hi - lo > 32 && hi > 70) ++colored;
    }
    return colored >= 3 && colored * 2 >= visible;
}

static NSAttributedString *whiteAccentRuns(NSAttributedString *source) {
    if (!source.length) return source;
    __block NSMutableAttributedString *result = nil;
    [source enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, source.length)
                        options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        (void)stop;
        if (!accentColor(value)) return;
        if (!result) result = source.mutableCopy;
        [result addAttribute:NSForegroundColorAttributeName value:UIColor.whiteColor range:range];
    }];
    return result ?: source;
}

// Whitening is reversible: keep first-seen originals per view so disabling
// comments.transparent restores the native colors instead of leaving white.
static void saveWhitenOriginal(UIView *view, NSString *field, id value) {
    NSMutableDictionary *saved = objc_getAssociatedObject(view, &whitenSavedKey);
    if (!saved) {
        saved = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(view, &whitenSavedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!saved[field]) saved[field] = value ?: NSNull.null;
}

static void restoreWhitened(UIView *root) {
    if (![root isKindOfClass:UIView.class]) return;
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 260) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        NSDictionary *saved = objc_getAssociatedObject(view, &whitenSavedKey);
        if (saved) {
            id value;
            if ((value = saved[@"tintColor"]) && value != NSNull.null) view.tintColor = value;
            if ([view isKindOfClass:UILabel.class]) {
                UILabel *label = (UILabel *)view;
                if ((value = saved[@"textColor"]) && value != NSNull.null) label.textColor = value;
                if ((value = saved[@"attrText"])) label.attributedText = value == NSNull.null ? nil : value;
            }
            if ([view isKindOfClass:UIButton.class] && (value = saved[@"attrTitle"]))
                [(UIButton *)view setAttributedTitle:value == NSNull.null ? nil : value forState:UIControlStateNormal];
            if ([view isKindOfClass:UIImageView.class] && (value = saved[@"image"]))
                ((UIImageView *)view).image = value == NSNull.null ? nil : value;
            objc_setAssociatedObject(view, &whitenSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [stack addObjectsFromArray:view.subviews];
    }
}

static void whitenAccentText(UIView *root) {
    if (![root isKindOfClass:UIView.class]) return;
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 260) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)view;
            if (accentColor(label.textColor)) {
                saveWhitenOriginal(label, @"textColor", label.textColor);
                label.textColor = UIColor.whiteColor;
            }
            NSAttributedString *text = label.attributedText;
            if (text.length) {
                NSAttributedString *mapped = whiteAccentRuns(text);
                if (mapped != text) {
                    saveWhitenOriginal(label, @"attrText", text);
                    label.attributedText = mapped;
                }
            }
        }
        if (accentColor(view.tintColor) && ![view isKindOfClass:UIImageView.class]) {
            saveWhitenOriginal(view, @"tintColor", view.tintColor);
            view.tintColor = UIColor.whiteColor;
        }
        if ([view isKindOfClass:UIButton.class]) {
            UIButton *button = (UIButton *)view;
            NSAttributedString *title = [button attributedTitleForState:UIControlStateNormal];
            if (title.length) {
                NSAttributedString *mapped = whiteAccentRuns(title);
                if (mapped != title) {
                    saveWhitenOriginal(button, @"attrTitle", title);
                    [button setAttributedTitle:mapped forState:UIControlStateNormal];
                }
            }
        }
        [stack addObjectsFromArray:view.subviews];
    }
}

static void whitenLikeImages(UIView *root) {
    if (![root isKindOfClass:UIView.class]) return;
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 80) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:UIImageView.class]) {
            UIImageView *icon = (UIImageView *)view;
            if (accentImage(icon.image)) {
                saveWhitenOriginal(icon, @"image", icon.image);
                icon.image = [icon.image imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
            }
            if (accentColor(icon.tintColor)) {
                saveWhitenOriginal(icon, @"tintColor", icon.tintColor);
                icon.tintColor = UIColor.whiteColor;
            }
        }
        if ([view isKindOfClass:UIButton.class] && accentColor(view.tintColor)) {
            saveWhitenOriginal(view, @"tintColor", view.tintColor);
            view.tintColor = UIColor.whiteColor;
        }
        for (UIView *child in view.subviews) [stack addObject:child];
    }
}

static void whitenCommentAccents(UIView *cell) {
    if (![cell isKindOfClass:UIView.class]) return;
    whitenAccentText(cell);
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:cell];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 200) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        NSString *name = NSStringFromClass(view.class).lowercaseString;
        if ([name containsString:@"like"] || [name containsString:@"heart"]) whitenLikeImages(view);
        for (UIView *child in view.subviews) [stack addObject:child];
    }
}

static void walkBackgrounds(UIView *view, UIView *root, NSUInteger depth) {
    if (![view isKindOfClass:UIView.class] || depth > 10) return;
    if ([view isKindOfClass:UIControl.class] || [view isKindOfClass:UILabel.class] ||
        [view isKindOfClass:UIImageView.class]) return;
    UIColor *color = view.backgroundColor;
    CGFloat alpha = safeColorAlpha(color);
    CGRect rect = [view convertRect:view.bounds toView:root];
    NSString *name = NSStringFromClass(view.class) ?: @"";
    BOOL keyword = [name containsString:@"Background"] || [name containsString:@"Panel"] ||
                   [name containsString:@"Container"] || [name containsString:@"Sheet"] ||
                   [name containsString:@"Blur"] || [name containsString:@"InputBar"];
    BOOL surface = view == root || keyword ||
        (alpha >= 0.6 && root.bounds.size.width > 0 && rect.size.width >= root.bounds.size.width * 0.5);
    BOOL list = [view isKindOfClass:UITableView.class] || [view isKindOfClass:UICollectionView.class];
    if (surface) {
        if (list && view != root) clearSurface(view);
        else applySurface(view, view == root);
    }
    if ([view isKindOfClass:UITableView.class]) {
        UITableView *table = (UITableView *)view;
        if ([table.backgroundView isKindOfClass:UIView.class]) clearSurface(table.backgroundView);
        for (UITableViewCell *cell in table.visibleCells) {
            clearSurface(cell);
            clearSurface(cell.contentView);
        }
        return;
    }
    if ([view isKindOfClass:UICollectionView.class]) {
        UICollectionView *collection = (UICollectionView *)view;
        if ([collection.backgroundView isKindOfClass:UIView.class]) clearSurface(collection.backgroundView);
        for (UICollectionViewCell *cell in collection.visibleCells) {
            clearSurface(cell);
            clearSurface(cell.contentView);
        }
        return;
    }
    for (UIView *child in view.subviews) walkBackgrounds(child, root, depth + 1);
}

static UIView *commentsSheetSurface(UIView *root) {
    if (![root isKindOfClass:UIView.class] || !root.window) return nil;
    CGFloat fullWidth = CGRectGetWidth(root.window.bounds);
    CGFloat fullHeight = CGRectGetHeight(root.window.bounds);
    BOOL fullScreen = CGRectGetWidth(root.bounds) >= fullWidth * 0.95 &&
                      CGRectGetHeight(root.bounds) >= fullHeight * 0.75;
    if (!fullScreen) return root;
    NSMutableArray<UIView *> *pending = root.subviews.mutableCopy;
    NSUInteger visited = 0;
    while (pending.count && visited++ < 300) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        if (([view isKindOfClass:UITableView.class] || [view isKindOfClass:UICollectionView.class] ||
             [view isKindOfClass:UIScrollView.class]) && !view.hidden && view.window &&
            CGRectGetHeight(view.bounds) >= 80) {
            UIView *surface = view;
            while (surface.superview && surface.superview != root) {
                UIView *parent = surface.superview;
                BOOL parentFullScreen = CGRectGetWidth(parent.bounds) >= fullWidth * 0.97 &&
                                        CGRectGetHeight(parent.bounds) >= fullHeight * 0.97;
                if (parentFullScreen) break;
                surface = parent;
            }
            return surface;
        }
        [pending addObjectsFromArray:view.subviews];
    }
    return nil;
}

static char sheetSurfaceKey;

static void hideCommentFeedback(UIView *root) {
    if (![root isKindOfClass:UIView.class] || !root.window) return;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:root];
    NSMutableArray<NSNumber *> *depths = [NSMutableArray arrayWithObject:@0];
    NSUInteger visited = 0;
    while (pending.count && visited++ < 260) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        NSUInteger depth = depths.firstObject.unsignedIntegerValue;
        [depths removeObjectAtIndex:0];
        NSString *text = nil;
        if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
        else if ([view isKindOfClass:UIButton.class]) text = [((UIButton *)view) titleForState:UIControlStateNormal];
        if (text.length && ([text containsString:@"feel about these comments"] ||
                            [text containsString:@"How do you feel about these comments"] ||
                            [text containsString:@"как вы относитесь к этим комментариям"])) {
            UIView *target = view;
            for (int i = 0; i < 3 && target.superview && target.superview != root; i++) target = target.superview;
            if (!target.hidden) { target.hidden = YES; target.alpha = 0; }
        }
        if (depth >= 8) continue;
        for (UIView *child in view.subviews) {
            if (pending.count >= 260) break;
            [pending addObject:child]; [depths addObject:@(depth + 1)];
        }
    }
}

static void clearAncestorColor(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    BOOL captured = NO, fresh = NO;
    UIColor *prior = ltSurfacePrior(view, &captured, &fresh);
    if (!prior || safeColorAlpha(prior) < 0.6) return;
    if (!captured) objc_setAssociatedObject(view, &colorKey, prior, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    double percent = [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.comments.transparency"];
    CGFloat alpha = safeColorAlpha(prior) * (1 - MIN(100, MAX(0, percent)) / 100.0);
    UIColor *color = [prior colorWithAlphaComponent:alpha];
    if (![color isEqual:view.backgroundColor]) view.backgroundColor = color;
    objc_setAssociatedObject(view, &appliedColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL clearHeaderNode(UIView *node, UIView *skipped) {
    if (![node isKindOfClass:UIView.class] || node == skipped || node.hidden) return NO;
    if ([node isKindOfClass:UIVisualEffectView.class]) {
        if (objc_getAssociatedObject(node.superview, &blurKey) != node) node.hidden = YES;
        return YES;
    }
    if ([node isKindOfClass:UIControl.class] || [node isKindOfClass:UILabel.class] ||
        [node isKindOfClass:UIImageView.class]) return NO;
    BOOL changed = NO;
    if (node.layer.cornerRadius > 0) { node.layer.cornerRadius = 0; changed = YES; }
    if (node.layer.shadowOpacity > 0) { node.layer.shadowOpacity = 0; changed = YES; }
    return changed;
}

static void styleCommentHeader(UIView *root, UIView *surface, BOOL transparent) {
    if (![root isKindOfClass:UIView.class] || ![surface isKindOfClass:UIView.class] || !root.window) return;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:root];
    NSMutableArray<NSNumber *> *depths = [NSMutableArray arrayWithObject:@0];
    NSUInteger visited = 0;
    while (pending.count && visited++ < 400) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        NSUInteger depth = depths.firstObject.unsignedIntegerValue;
        [depths removeObjectAtIndex:0];
        NSString *text = nil;
        if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
        else if ([view isKindOfClass:UIButton.class]) text = [((UIButton *)view) titleForState:UIControlStateNormal];
        NSString *lower = text.lowercaseString ?: @"";
        BOOL headerText = text.length && text.length <= 48 &&
            ([lower containsString:@"comment"] || [lower containsString:@"коммент"]) &&
            (([lower rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].location != NSNotFound) ||
             [view convertRect:view.bounds toView:root].origin.y < 180);
        if (headerText) {
            UIView *panel = nil;
            UIView *cursor = view.superview;
            for (int i = 0; i < 6 && cursor && cursor != root && cursor != surface; i++, cursor = cursor.superview) {
                CGRect frame = [cursor convertRect:cursor.bounds toView:root];
                if (frame.size.height > 0 && frame.size.height < root.bounds.size.height * 0.48 &&
                    frame.size.width > 0 && frame.size.width <= root.bounds.size.width * 1.01)
                    panel = cursor;
                else if (panel) break;
            }
            if (!panel || panel == root) panel = view.superview;
            if (!panel || panel == root) continue;
            if (transparent) whitenAccentText(panel);
            else restoreWhitened(panel);
            // Clear the full chain from the title label to the header container,
            // then every background/blur wrapper inside that container.
            NSMutableArray<UIView *> *surfaceNodes = [NSMutableArray array];
            for (UIView *node = view.superview; node; node = node.superview) {
                clearHeaderNode(node, view);
                if (![surfaceNodes containsObject:node]) [surfaceNodes addObject:node];
                if (node == panel) break;
            }
            NSMutableArray<UIView *> *nodes = [NSMutableArray arrayWithObject:panel];
            NSMutableArray<NSNumber *> *nodeDepths = [NSMutableArray arrayWithObject:@0];
            NSUInteger scanned = 0;
            while (nodes.count && scanned++ < 220) {
                UIView *node = nodes.firstObject;
                [nodes removeObjectAtIndex:0];
                NSUInteger nodeDepth = nodeDepths.firstObject.unsignedIntegerValue;
                [nodeDepths removeObjectAtIndex:0];
                if (node != view) {
                    clearHeaderNode(node, view);
                    if (![surfaceNodes containsObject:node]) [surfaceNodes addObject:node];
                }
                if (nodeDepth >= 4) continue;
                for (UIView *child in node.subviews) {
                    if (child == view || nodes.count >= 220) continue;
                    [nodes addObject:child];
                    [nodeDepths addObject:@(nodeDepth + 1)];
                }
            }
            // Header and body share one treatment: same tinted alpha and blur,
            // and the panel itself gets the blur layer exactly like surface.
            BOOL blurred = NO;
            for (UIView *node in surfaceNodes) {
                if (node == root || node == view || [node isKindOfClass:UIVisualEffectView.class]) continue;
                if ([node isKindOfClass:UIControl.class] || [node isKindOfClass:UILabel.class] ||
                    [node isKindOfClass:UIImageView.class]) continue;
                BOOL isPanel = node == panel;
                if (transparent) {
                    if (!isPanel || [panel isDescendantOfView:surface]) {
                        applySurface(node, NO);
                        continue;
                    }
                    applySurface(node, YES);
                    blurred = YES;
                } else {
                    applySurface(node, NO);
                }
            }
            if (transparent && ![panel isDescendantOfView:surface]) {
                UIVisualEffectView *blur = ensureBlur(panel);
                if (blur.hidden) blur.hidden = NO;
                if (!CGRectEqualToRect(blur.frame, panel.bounds)) blur.frame = panel.bounds;
            } else if (!transparent || [panel isDescendantOfView:surface]) {
                UIVisualEffectView *blur = objc_getAssociatedObject(panel, &blurKey);
                if (blur) {
                    [blur removeFromSuperview];
                    objc_setAssociatedObject(panel, &blurKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
        }
        if (depth >= 10) continue;
        for (UIView *child in view.subviews) {
            if (pending.count >= 400) break;
            [pending addObject:child]; [depths addObject:@(depth + 1)];
        }
    }
}

static void background(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    UIView *surface = objc_getAssociatedObject(view, &sheetSurfaceKey);
    if (![surface isKindOfClass:UIView.class] || !surface.window)
        surface = commentsSheetSurface(view);
    if (![surface isKindOfClass:UIView.class]) return;
    if (surface != objc_getAssociatedObject(view, &sheetSurfaceKey))
        objc_setAssociatedObject(view, &sheetSurfaceKey, surface, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Never put the blur over the full-screen root: that covers the video too.
    [panels addObject:surface];
    // Ancestors between the sheet and its list are often opaque too; clear them
    // so the blur actually samples the video instead of a flat dark container.
    if (LTEnabled(@"comments.transparent")) {
        for (UIView *node = surface.superview; node && node != view; node = node.superview)
            clearAncestorColor(node);
    }
    BOOL transparent = LTEnabled(@"comments.transparent");
    NSNumber *percent = @([NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.comments.transparency"]);
    NSValue *bounds = [NSValue valueWithCGRect:surface.bounds];
    NSValue *lastBounds = objc_getAssociatedObject(surface, &backgroundBoundsKey);
    NSNumber *lastMode = objc_getAssociatedObject(surface, &backgroundModeKey);
    NSNumber *lastPercent = objc_getAssociatedObject(surface, &backgroundPercentKey);
    // Gate matches the last good build exactly: bounds/mode/percent only.
    // A trait-style term here skipped re-walks on relayouts after new cells
    // appeared, leaving the body opaque while the header (always styled)
    // looked correct.
    if (!(lastBounds && lastMode && lastPercent && [lastBounds isEqual:bounds] &&
        lastMode.boolValue == transparent && [lastPercent isEqualToNumber:percent])) {
        objc_setAssociatedObject(surface, &backgroundBoundsKey, bounds, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(surface, &backgroundModeKey, @(transparent), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(surface, &backgroundPercentKey, percent, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (transparent) {
            UIVisualEffectView *blur = ensureBlur(surface);
            if (!CGRectEqualToRect(blur.frame, surface.bounds)) blur.frame = surface.bounds;
        } else {
            UIVisualEffectView *blur = objc_getAssociatedObject(surface, &blurKey);
            if (blur) {
                [blur removeFromSuperview];
                objc_setAssociatedObject(surface, &blurKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        walkBackgrounds(surface, surface, 0);
    }
    // The header treatment must run on every layout: panel nodes appear and
    // are cleared only through this pass, bounds gate skips it otherwise.
    styleCommentHeader(view, surface, transparent);
    hideReviewsTab(view);
}

static BOOL installCommentCell(NSString *name, BOOL mediaOnly) {
    Class cls = NSClassFromString(name);
    if (![cls isSubclassOfClass:UIView.class] || !LTMethod(cls, @selector(layoutSubviews), "v16@0:8") ||
        !LTMethod(cls, @selector(prepareForReuse), "v16@0:8")) return NO;
    BOOL binding = LTWatchCommentBinding(cls, NSClassFromString(@"AWECommentModel"), ^(UIView *cell) {
        (void)cell;
    });
    if (!binding && !LTMethod(cls, NSSelectorFromString(@"commentModel"), "@16@0:8")) return NO;
    LTAfter(name, @"layoutSubviews", ^(UIView *cell) {
        if (!cell.window) return;
        [commentCells addObject:cell];
        if (!mediaOnly) {
            commentHandleForCell(cell);
            styleCell(cell, styleEnabled);
            if (LTEnabled(@"comments.transparent")) whitenCommentAccents(cell);
            else restoreWhitened(cell);
            flagForCell(cell);
        }
    });
    LTAfter(name, @"didMoveToWindow", ^(UIView *cell) {
        if (cell.window) [cell setNeedsLayout];
        else [commentCells removeObject:cell];
    });
    LTAfter(name, @"prepareForReuse", ^(UIView *cell) {
        LTClearCellComment(cell);
        if (!mediaOnly) {
            resetCommentHandle(cell);
            restoreWhitened(cell);
            styleCell(cell, NO);
            [(UIView *)objc_getAssociatedObject(cell, &flagKey) setHidden:YES];
        }
    });
    return YES;
}

void LTInstallTakoReplies(void) {
    Class model = NSClassFromString(@"AWECommentModel");
    Class tako = NSClassFromString(@"TTKCommentTakoGateHelper");
    BOOL roots = LTFilterTakoReplies(NSClassFromString(@"AWECommentResponseModel"), @"commentArray", model, tako);
    BOOL nested = LTFilterTakoReplies(model, @"replyComments", model, tako);
    LTFilterTakoReplies(NSClassFromString(@"TTKRepostCommentInfo"), @"replies", model, tako);
    LTFilterTakoReplies(NSClassFromString(@"_TtC17TikTokRepostModel23RepostReplyListResponse"), @"replies", model, tako);
    LTRecord(@"comments.hideAI", roots && nested ? 0 : -1);
}

void LTInstallComments(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    Class input = NSClassFromString(@"TTKCommentPanelFakeInputBarConfig");
    Class replies = object_getClass(NSClassFromString(@"TTKCommentABAddAsPost"));
    LTRecord(@"comments.replyButton", LTReplyButton(replies, prefs) ? 0 : -1);
    BOOL limit = LTLongCommentLimit(object_getClass(NSClassFromString(@"TTKCommentABCharacterLimit")),
                                    @"postCommentCharacterLimit", prefs);
    Class longInput = object_getClass(NSClassFromString(@"TTKCommentInputLongCommentOptConfig"));
    BOOL editor = LTLongCommentLimit(longInput, @"maxInputLimit", prefs);
    if (editor) LTRecord(@"comments.longEditor", LTConfigureLongEditor(longInput, prefs) ? 0 : -1);
    BOOL inputCount = LTLongCommentLimit(NSClassFromString(@"_TtC17TikTokCommentImpl25CommentInputDataViewModel"),
                                         @"maxInputCount", prefs);
    LTRecord(@"comments.longInput", limit && editor && inputCount ? 0 : -1);
    Class cells = object_getClass(NSClassFromString(@"TTKCommentNewCellABTestConfig"));
    // Keep TikTok's native comment metrics. Forcing the new font/spacing A/B
    // flags together mangles action rows and replies on 48.3.0.
    LTOverrideFlag(cells, @"commentAutoTranslationButtonAvoidLikeButton", @"comments.typography", YES, prefs);
    LTOverrideFlag(cells, @"longCommentShowAllEnable", @"comments.expand", YES, prefs);
    BOOL post = LTOverrideFlag(replies, @"isAddAsPostOn", @"comments.replyPost", YES, prefs);
    BOOL story = LTOverrideFlag(replies, @"isAddAsStoryOn", @"comments.replyStory", YES, prefs);
    LTRecord(@"comments.replyPost", post ? 0 : -1);
    LTRecord(@"comments.replyStory", story ? 0 : -1);
    // Keep availability checks and submission in TikTok's own input controller.
    BOOL photoInput = LTOverrideFlag(input, @"showPhotoButton", @"comments.photoInput", YES, prefs);
    BOOL voice = LTOverrideFlag(input, @"showAudioButton", @"comments.voice", YES, prefs);
    LTRecord(@"comments.voice", voice ? 0 : -1);
    LTRecord(@"comments.photoInput", photoInput ? 0 : -1);
    LTOverrideFlag(NSClassFromString(@"TTKPhotoModeCommentEntranceView"), @"shouldShowPhotoButton", @"comments.photoInput", YES, prefs);
    LTOverrideFlag(input, @"showStickerIcon", @"comments.stickerInput", YES, prefs);
    LTOverrideFlag(input, @"showEmojiOrStickerButton", @"comments.stickerInput", YES, prefs);
    LTOverrideFlag(object_getClass(NSClassFromString(@"TTKCommentStickerConfig")), @"enableStickerBoard", @"comments.stickerInput", YES, prefs);
    panels = NSHashTable.weakObjectsHashTable;
    commentCells = NSHashTable.weakObjectsHashTable;
    detailControllers = NSHashTable.weakObjectsHashTable;
    readCellOptions();
    NSHashTable<UIView *> *inputBars = NSHashTable.weakObjectsHashTable;
    LTAfter(@"TTKCommentPanelFakeInputBarView", @"didMoveToWindow", ^(UIView *bar) {
        if (bar.window) [inputBars addObject:bar];
        else [inputBars removeObject:bar];
    });
    // Rounded composer bar: the fake input bar is a square container; round
    // the bar itself (and its tinted field background, when present) so the
    // bottom "Add comment" pill matches the panel's rounded treatment.
    LTAfter(@"TTKCommentPanelFakeInputBarView", @"layoutSubviews", ^(UIView *bar) {
        if (bar.layer.cornerRadius != 16) bar.layer.cornerRadius = 16;
        if (!bar.layer.masksToBounds) bar.layer.masksToBounds = YES;
        for (UIView *child in bar.subviews) {
            if (child.layer.cornerRadius != 16) child.layer.cornerRadius = 16;
            if (!child.layer.masksToBounds) child.layer.masksToBounds = YES;
        }
    });
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        @"larptok.comments.transparency": @55, @"larptok.comments.keepVideo": @YES,
        @"larptok.comments.transparent": @YES
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"comments.voice"] || [note.object isEqual:@"comments.photoInput"] ||
                [note.object isEqual:@"comments.stickerInput"]) {
                SEL refresh = NSSelectorFromString(@"updateWithConfig:");
                for (UIView *bar in inputBars.allObjects) {
                    if (!bar.window) continue;
                    id config = LTObject(bar, @"currentConfig");
                    Method update = LTMethod(object_getClass(bar), refresh, "v24@0:8@16");
                    if (!update || ![config isKindOfClass:input]) continue;
                    ((void (*)(id, SEL, id))method_getImplementation(update))(bar, refresh, config);
                    [bar setNeedsLayout];
                }
                return;
            }
            if ([note.object isEqual:@"comments.typography"] ||
                [note.object isEqual:@"comments.photo"] ||
                [note.object isEqual:@"comments.flags"]) {
                readCellOptions();
                for (UIView *cell in commentCells.allObjects) {
                    if (!styleEnabled) styleCell(cell, NO);
                    [cell setNeedsLayout];
                }
                for (UIViewController *controller in detailControllers.allObjects)
                    updateDetailButton(controller, NO);
                return;
            }
            if (![note.object isEqual:@"comments.transparent"] && ![note.object isEqual:@"comments.transparency"]) return;
            for (UIView *view in panels.allObjects) background(view);
        }];
    BOOL translation = LTInstallCommentTranslation(NSClassFromString(@"AWECommentPanelBaseCell"), NSUserDefaults.standardUserDefaults);
    LTRecord(@"comments.translate", translation ? 0 : -1);
    Class manager = NSClassFromString(@"TTKPlayInteractionVideoTransformManager");
    BOOL (^keepVideo)(void) = ^BOOL{
        if (!LTEnabled(@"comments.keepVideo")) return NO;
        LTRecord(@"comments.keepVideo", 1);
        return YES;
    };
    BOOL installed = LTInstallVideoPosition(manager, keepVideo);
    LTScanCommentVideoHooks(keepVideo);
    for (NSNumber *delay in @[@0.5, @2.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            LTScanCommentVideoHooks(keepVideo);
        });
    }
    LTRecord(@"comments.keepVideo", installed ? 0 : -1);
    NSDictionary *guides = @{
        @"TTKCommentGuideComponent": @[@"shouldShowDoubleTapGestureGuide", @"p_shouldShowGestureGuide"],
        @"TTKCommentGestureGuideComponent": @[@"shouldShowGestureGuide"],
        @"TTKCommentGuideViewManager": @[@"shouldShowPollTooltip"],
        @"TTKCommentTipsCellComponent": @[@"p_shouldShowTips"]
    };
    BOOL tips = NO;
    for (NSString *name in guides) {
        for (NSString *getter in guides[name])
            tips |= LTOverrideFlag(NSClassFromString(name), getter, @"comments.tooltip", NO, NSUserDefaults.standardUserDefaults);
    }
    LTRecord(@"comments.tooltip", tips ? 0 : -1);
    NSString *swiftCell = @"_TtC17TikTokCommentImpl23TTKCommentTableViewCell";
    Class swift = NSClassFromString(swiftCell);
    if ([swift isSubclassOfClass:UITableViewCell.class] &&
        ![swift isSubclassOfClass:NSClassFromString(@"AWECommentPanelBaseCell")] &&
        LTMethod(swift, NSSelectorFromString(@"commentModel"), "@16@0:8")) {
        installCommentCell(swiftCell, NO);
    }
    BOOL table = installCommentCell(@"AWECommentPanelBaseCell", NO);
    BOOL collection = installCommentCell(@"_TtC17TikTokCommentImpl28TTKCommentCollectionViewCell", YES);
    LTRecord(@"comments.tableMedia", table ? 0 : -1);
    LTRecord(@"comments.collectionMedia", collection ? 0 : -1);
    installDetailPhotoButton();
    LTAfter(@"TTKCommentPanelViewController", @"viewDidLayoutSubviews", ^(id controller) {
        @try {
            UIView *root = LTObject(controller, @"viewIfLoaded");
            background(root);
            hideCommentFeedback(root);
            LTScanCommentVideoHooks(keepVideo);
        } @catch (__unused NSException *error) {}
    });
    LTAfter(@"TTKCommentAdaptiveContainerViewController", @"viewDidLayoutSubviews", ^(id controller) {
        @try {
            UIView *root = LTObject(controller, @"contentView");
            background(root);
            hideCommentFeedback(root);
            LTScanCommentVideoHooks(keepVideo);
        } @catch (__unused NSException *error) {}
    });
    Class cls = NSClassFromString(@"AWECommentEmoticonsBarPresenter");
    SEL sel = NSSelectorFromString(@"shouldShowMultiEmoji");
    Method method = LTMethod(cls, sel, "B16@0:8");
    LTRecord(@"comments.multi", method ? 0 : -1);
    if (method) {
        IMP prior = method_getImplementation(method);
        class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id owner) {
            if (LTEnabled(@"comments.multi") && !LTEnabled(@"comments.hideEmoji")) {
                LTRecord(@"comments.multi", 1);
                return YES;
            }
            return ((BOOL(*)(id,SEL))prior)(owner, sel);
        }), method_getTypeEncoding(method));
    }
    cls = NSClassFromString(@"TTKCommentListRowActionCopyHandler");
    SEL copy = NSSelectorFromString(@"handleAction");
    method = LTMethod(cls, copy, "v16@0:8");
    LTRecord(@"comments.copy", method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, copy, imp_implementationWithBlock(^(id owner) {
        if (LTEnabled(@"comments.copy")) {
            id context = LTObject(owner, @"context");
            id comment = LTObject(context, @"selectedComment") ?: LTObject(context, @"comment");
            NSString *text = LTObject(comment, @"content");
            if ([text isKindOfClass:NSString.class] && text.length) {
                UIPasteboard.generalPasteboard.string = text;
                LTRecord(@"comments.copy", 1);
                return;
            }
        }
        ((void(*)(id,SEL))prior)(owner, copy);
    }), method_getTypeEncoding(method));
}
