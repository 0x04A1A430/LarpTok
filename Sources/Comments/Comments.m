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

extern NSURL *LTStickerURL(id comment);
extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);

static char stickerKey, stickerOpenedKey, stickerTapKey, stickerTargetKey;
static BOOL showStickers, showPhotos, showFlags, styleEnabled;

@interface LTStickerTap : NSObject
@property(nonatomic, copy) dispatch_block_t fire;
- (void)tapped;
@end
@implementation LTStickerTap
- (void)tapped { if (self.fire) self.fire(); }
@end

static void readCellOptions(void) {
    showStickers = LTEnabled(@"comments.sticker");
    showPhotos = LTEnabled(@"comments.photo");
    showFlags = LTEnabled(@"comments.flags");
    styleEnabled = LTEnabled(@"comments.typography");
}
static CGRect mediaRect(UIView *cell, NSString *getter) {
    UIView *view = LTObject(cell, getter);
    if (![view isKindOfClass:UIView.class] || ![view isDescendantOfView:cell]) return CGRectZero;
    for (UIView *node = view; node && node != cell; node = node.superview)
        if (node.hidden || node.alpha < 0.01) return CGRectZero;
    return CGRectIntersection(cell.bounds, [view convertRect:view.bounds toView:cell]);
}

static char detailButtonKey, detailPhotosKey;
static NSHashTable<UIView *> *commentCells;
static NSHashTable<UIViewController *> *detailControllers;

static char styleKey;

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

static void stickerButton(UIView *cell, id model) {
    UIButton *button = objc_getAssociatedObject(cell, &stickerKey);
    if (!model || !showStickers) { button.hidden = YES; return; }
    NSURL *url = LTStickerURL(model);
    if (!url) { button.hidden = YES; return; }
    UIView *previewView = LTObject(cell, @"stickerPreview");
    CGRect preview = mediaRect(cell, @"stickerPreview");
    if (CGRectIsNull(preview) || CGRectGetWidth(preview) < 32 || CGRectGetHeight(preview) < 32) {
        button.hidden = YES;
        return;
    }
    // Keep the save control out of the comment until the user taps the sticker
    // to open it. A plain tap on the preview reveals the button in place.
    if ([previewView isKindOfClass:UIView.class] &&
        !objc_getAssociatedObject(previewView, &stickerTapKey)) {
        __weak UIView *weakCell = cell;
        LTStickerTap *target = [LTStickerTap new];
        target.fire = ^{
            UIView *source = weakCell;
            if (!source) return;
            objc_setAssociatedObject(source, &stickerOpenedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [source setNeedsLayout];
        };
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:target action:@selector(tapped)];
        tap.cancelsTouchesInView = NO;
        tap.delaysTouchesEnded = NO;
        [previewView addGestureRecognizer:tap];
        objc_setAssociatedObject(previewView, &stickerTapKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(tap, &stickerTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!objc_getAssociatedObject(cell, &stickerOpenedKey)) { button.hidden = YES; return; }
    if (!button) {
        __weak UIView *weakCell = cell;
        UIAction *save = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.down.to.line"]
            identifier:nil handler:^(UIAction *action) {
                UIView *source = weakCell;
                UIButton *sender = action.sender;
                if (!source.window.isKeyWindow || sender.hidden || sender.superview != source || !LTEnabled(@"comments.sticker")) return;
                NSURL *current = LTStickerURL(LTCellComment(source));
                if (!current) { [source setNeedsLayout]; return; }
                LTRecord(@"comments.sticker", 1);
                LTExportFiles(LTTopController(source.window), @[current], @"Sticker", LTImage);
            }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
        LTStyleDownloadButton(button);
        objc_setAssociatedObject(cell, &stickerKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (button.superview != cell) [cell addSubview:button];
    NSString *label = LTTitle(@"Сохранить стикер", @"Save sticker");
    if (![button.accessibilityLabel isEqual:label]) button.accessibilityLabel = label;
    CGFloat size = MIN(44, MIN(CGRectGetWidth(preview), CGRectGetHeight(preview)));
    CGRect frame = CGRectMake(CGRectGetMaxX(preview) - size, CGRectGetMinY(preview), size, size);
    if (!CGRectEqualToRect(button.frame, frame)) button.frame = frame;
    UIView *front = cell.subviews.lastObject;
    if (front != button && front != objc_getAssociatedObject(cell, &stickerKey)) [cell bringSubviewToFront:button];
    if (button.hidden) button.hidden = NO;
}

static void resetButton(UIButton *button) {
    if (button.tracking) [button cancelTrackingWithEvent:nil];
    if (button && !button.hidden) button.hidden = YES;
}

static void resetMedia(UIView *cell) {
    objc_setAssociatedObject(cell, &stickerOpenedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    resetButton(objc_getAssociatedObject(cell, &stickerKey));
}

static void updateDetailButton(UIViewController *controller, BOOL rescan) {
    if (![controller isKindOfClass:UIViewController.class] || !NSThread.isMainThread) return;
    UIView *view = controller.viewIfLoaded;
    if (![view isKindOfClass:UIView.class]) return;
    [detailControllers addObject:controller];
    NSArray<NSURL *> *urls = objc_getAssociatedObject(view, &detailPhotosKey);
    if (rescan || !urls.count) {
        urls = LTCommentPhotoURLsInObject(controller);
        if (urls.count) objc_setAssociatedObject(view, &detailPhotosKey, urls, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
                if (!all.count) all = objc_getAssociatedObject(host, &detailPhotosKey);
                NSArray<NSURL *> *current = LTCommentCurrentPhoto(owner, all);
                if (!current.count) { [host setNeedsLayout]; return; }
                LTRecord(@"comments.photo", 1);
                LTExportFiles(LTTopController(host.window), current, @"Comment", LTImage);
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
static char blurKey;

static UIVisualEffectView *ensureBlur(UIView *view) {
    UIVisualEffectView *blur = objc_getAssociatedObject(view, &blurKey);
    if (!blur || blur.superview != view) {
        if (blur) [blur removeFromSuperview];
        blur = [[UIVisualEffectView alloc] initWithEffect:
            [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
        blur.userInteractionEnabled = NO;
        blur.accessibilityElementsHidden = YES;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        blur.frame = view.bounds;
        [view insertSubview:blur atIndex:0];
        objc_setAssociatedObject(view, &blurKey, blur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return blur;
}

static void applySurface(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    UIColor *prior = objc_getAssociatedObject(view, &colorKey);
    UIColor *applied = objc_getAssociatedObject(view, &appliedColorKey);
    // A renderer or theme change can replace the panel's native color while
    // transparency is active. Never restore the previous theme over it.
    if (prior && ![applied isEqual:view.backgroundColor]) {
        objc_setAssociatedObject(view, &colorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(view, &appliedColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        prior = nil;
        applied = nil;
    }
    if (!LTEnabled(@"comments.transparent")) {
        UIVisualEffectView *blur = objc_getAssociatedObject(view, &blurKey);
        if (blur) {
            [blur removeFromSuperview];
            objc_setAssociatedObject(view, &blurKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (prior) {
            view.backgroundColor = prior;
            objc_setAssociatedObject(view, &colorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, &appliedColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!prior) {
        prior = view.backgroundColor;
        if (!prior || CGColorGetAlpha(prior.CGColor) < 0.6) return;
        objc_setAssociatedObject(view, &colorKey, prior, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    double percent = [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.comments.transparency"];
    CGFloat alpha = CGColorGetAlpha(prior.CGColor) * (1 - MIN(100, MAX(0, percent)) / 100.0);
    UIColor *color = [prior colorWithAlphaComponent:alpha];
    if (![color isEqual:view.backgroundColor]) view.backgroundColor = color;
    UIVisualEffectView *blur = ensureBlur(view);
    if (!CGRectEqualToRect(blur.frame, view.bounds)) blur.frame = view.bounds;
    if (![applied isEqual:color])
        objc_setAssociatedObject(view, &appliedColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void walkBackgrounds(UIView *view, UIView *root, NSUInteger depth) {
    if (![view isKindOfClass:UIView.class] || depth > 10) return;
    if ([view isKindOfClass:UIControl.class] || [view isKindOfClass:UILabel.class] ||
        [view isKindOfClass:UIImageView.class]) return;
    UIColor *color = view.backgroundColor;
    CGFloat alpha = color ? CGColorGetAlpha(color.CGColor) : 0;
    CGRect rect = [view convertRect:view.bounds toView:root];
    NSString *name = NSStringFromClass(view.class) ?: @"";
    BOOL keyword = [name containsString:@"Background"] || [name containsString:@"Panel"] ||
                   [name containsString:@"Container"] || [name containsString:@"Sheet"] ||
                   [name containsString:@"Blur"] || [name containsString:@"InputBar"];
    BOOL surface = view == root || keyword ||
        (alpha >= 0.6 && root.bounds.size.width > 0 && rect.size.width >= root.bounds.size.width * 0.5);
    if (surface) applySurface(view);
    if ([view isKindOfClass:UITableView.class]) {
        UITableView *table = (UITableView *)view;
        if ([table.backgroundView isKindOfClass:UIView.class]) applySurface(table.backgroundView);
        for (UITableViewCell *cell in table.visibleCells) {
            applySurface(cell);
            applySurface(cell.contentView);
        }
        return;
    }
    if ([view isKindOfClass:UICollectionView.class]) {
        UICollectionView *collection = (UICollectionView *)view;
        if ([collection.backgroundView isKindOfClass:UIView.class]) applySurface(collection.backgroundView);
        for (UICollectionViewCell *cell in collection.visibleCells) {
            applySurface(cell);
            applySurface(cell.contentView);
        }
        return;
    }
    for (UIView *child in view.subviews) walkBackgrounds(child, root, depth + 1);
}

static void background(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    [panels addObject:view];
    if (LTEnabled(@"comments.transparent")) {
        UIVisualEffectView *blur = ensureBlur(view);
        if (!CGRectEqualToRect(blur.frame, view.bounds)) blur.frame = view.bounds;
    }
    walkBackgrounds(view, view, 0);
}

static BOOL installCommentCell(NSString *name, BOOL mediaOnly) {
    Class cls = NSClassFromString(name);
    if (![cls isSubclassOfClass:UIView.class] || !LTMethod(cls, @selector(layoutSubviews), "v16@0:8") ||
        !LTMethod(cls, @selector(prepareForReuse), "v16@0:8")) return NO;
    BOOL binding = LTWatchCommentBinding(cls, NSClassFromString(@"AWECommentModel"), ^(UIView *cell) {
        resetMedia(cell);
        if (showStickers) [cell setNeedsLayout];
    });
    if (!binding && !LTMethod(cls, NSSelectorFromString(@"commentModel"), "@16@0:8")) return NO;
    LTAfter(name, @"layoutSubviews", ^(UIView *cell) {
        if (!cell.window) return;
        [commentCells addObject:cell];
        if (!mediaOnly) {
            commentHandleForCell(cell);
            styleCell(cell, styleEnabled);
            flagForCell(cell);
        }
        stickerButton(cell, showStickers ? LTCellComment(cell) : nil);
    });
    LTAfter(name, @"didMoveToWindow", ^(UIView *cell) {
        if (cell.window) [cell setNeedsLayout];
        else {
            [commentCells removeObject:cell];
            resetMedia(cell);
        }
    });
    LTAfter(name, @"prepareForReuse", ^(UIView *cell) {
        LTClearCellComment(cell);
        resetMedia(cell);
        if (!mediaOnly) {
            resetCommentHandle(cell);
            styleCell(cell, NO);
            [(UIView *)objc_getAssociatedObject(cell, &flagKey) setHidden:YES];
        }
    });
    return YES;
}

static void refreshPreview(UIView *view) {
    if (!showStickers || !view.window) return;
    for (UIView *parent = view.superview; parent; parent = parent.superview) {
        if ([commentCells containsObject:parent]) { [parent setNeedsLayout]; break; }
    }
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
    LTRecord(@"comments.spacing", 0);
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
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        @"larptok.comments.transparency": @38, @"larptok.comments.keepVideo": @YES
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
                [note.object isEqual:@"comments.photo"] || [note.object isEqual:@"comments.sticker"] ||
                [note.object isEqual:@"comments.flags"]) {
                readCellOptions();
                for (UIView *cell in commentCells.allObjects) {
                    if (!styleEnabled) styleCell(cell, NO);
                    if (!showStickers) resetButton(objc_getAssociatedObject(cell, &stickerKey));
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
    LTAfter(@"TTKCommentStickerPreviewView", @"didMoveToWindow", ^(UIView *view) { refreshPreview(view); });
    LTAfter(@"TTKCommentPanelViewController", @"viewDidLayoutSubviews", ^(id controller) {
        {
            LTScanCommentVideoHooks(^BOOL{ return LTEnabled(@"comments.keepVideo"); });
        }
        background(LTObject(controller, @"viewIfLoaded"));
    });
    LTAfter(@"TTKCommentAdaptiveContainerViewController", @"viewDidLayoutSubviews", ^(id controller) {
        background(LTObject(controller, @"contentView"));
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
