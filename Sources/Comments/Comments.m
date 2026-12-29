#import "../Runtime.h"
#import "../Region.h"
#import "../Runtime/Visibility.h"
#import "VideoPosition.h"
#import "Translate.h"
#import "Input.h"
#import "CommentPhotos.h"
#import "Style.h"
#import "../Post/Formats.h"

extern NSURL *LTStickerURL(id comment);
extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);

static char stickerKey;
static void stickerButton(UIView *cell) {
    UIButton *button = objc_getAssociatedObject(cell, &stickerKey);
    if (!LTEnabled(@"comments.sticker") || !LTStickerURL(LTObject(cell, @"commentModel"))) {
        button.hidden = YES;
        return;
    }
    if (!button) {
        __weak UIView *weakCell = cell;
        UIAction *save = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"square.and.arrow.down"]
            identifier:nil handler:^(UIAction *action) {
                UIView *source = weakCell;
                NSURL *url = LTStickerURL(LTObject(source, @"commentModel"));
                if (!url || !source.window) return;
                LTExportFiles(LTTopController(source.window), @[url], @"Sticker", LTImage);
            }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
        button.accessibilityLabel = LTTitle(@"Сохранить стикер", @"Save sticker");
        [cell addSubview:button];
        objc_setAssociatedObject(cell, &stickerKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.frame = CGRectMake(CGRectGetWidth(cell.bounds) - 96, CGRectGetHeight(cell.bounds) - 44, 44, 44);
    button.hidden = CGRectGetHeight(cell.bounds) < 70;
}

static char photoKey;
static NSHashTable<UIView *> *commentCells;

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
        rail.backgroundColor = [UIColor colorWithRed:254/255.0 green:44/255.0 blue:85/255.0 alpha:0.55];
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

static void photoButton(UIView *cell) {
    UIButton *button = objc_getAssociatedObject(cell, &photoKey);
    if (!LTEnabled(@"comments.photo")) { button.hidden = YES; return; }
    id model = LTObject(cell, @"commentModel");
    NSArray *photos = LTCommentPhotos(model);
    if (!photos.count) { button.hidden = YES; return; }
    CGRect preview = CGRectZero;
    for (NSString *name in @[@"multiPhotoPanelView", @"photoPreview"]) {
        UIView *view = LTObject(cell, name);
        if (![view isKindOfClass:UIView.class] || view.hidden || view.alpha < 0.01 || ![view isDescendantOfView:cell]) continue;
        preview = CGRectIntersection(cell.bounds, [view convertRect:view.bounds toView:cell]);
        if (CGRectGetWidth(preview) >= 44 && CGRectGetHeight(preview) >= 44) break;
    }
    if (CGRectGetWidth(preview) < 44 || CGRectGetHeight(preview) < 44) { button.hidden = YES; return; }
    if (!button) {
        __weak UIView *weakCell = cell;
        UIAction *save = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"square.and.arrow.down"]
            identifier:nil handler:^(UIAction *action) {
                UIView *source = weakCell;
                if (!source.window.isKeyWindow || !LTEnabled(@"comments.photo")) return;
                // Re-read the current model because the list recycles cells.
                NSArray *urls = LTCommentPhotos(LTObject(source, @"commentModel"));
                if (!urls.count) { [source setNeedsLayout]; return; }
                LTRecord(@"comments.photo", urls.count);
                LTExportFiles(LTTopController(source.window), urls, @"Comment", LTImage);
            }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:save];
        button.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.5];
        button.tintColor = UIColor.whiteColor;
        button.layer.cornerRadius = 22;
        [cell addSubview:button];
        objc_setAssociatedObject(cell, &photoKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.accessibilityLabel = photos.count == 1 ? LTTitle(@"Сохранить фото", @"Save photo") :
        [NSString stringWithFormat:LTTitle(@"Сохранить все фото (%lu)", @"Save all photos (%lu)"), (unsigned long)photos.count];
    button.frame = CGRectMake(CGRectGetMaxX(preview) - 44, CGRectGetMinY(preview), 44, 44);
    if (cell.subviews.lastObject != button) [cell bringSubviewToFront:button];
    button.hidden = NO;
}

static char flagKey, colorKey;

static NSString *countryFlag(id author) {
    for (NSString *name in @[@"region", @"countryCode", @"accountRegion", @"country"]) {
        NSString *flag = LTRegionFlag(LTObject(author, name));
        if (flag) return flag;
    }
    return nil;
}

static void flagForCell(id cell) {
    UILabel *label = objc_getAssociatedObject(cell, &flagKey);
    UIView *name = LTObject(cell, @"nameLabel");
    NSString *flag = LTEnabled(@"comments.flags") ?
        countryFlag(LTObject(LTObject(cell, @"commentModel"), @"author")) : nil;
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
    label.text = flag;
    CGFloat x = CGRectGetMaxX(name.frame) + 4;
    label.frame = CGRectMake(x, CGRectGetMidY(name.frame) - 9, 20, 18);
    label.hidden = x + 20 > CGRectGetWidth(name.superview.bounds);
}

static NSHashTable<UIView *> *panels;
static void background(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    [panels addObject:view];
    UIColor *prior = objc_getAssociatedObject(view, &colorKey);
    if (!LTEnabled(@"comments.transparent")) {
        if (prior) {
            view.backgroundColor = prior;
            objc_setAssociatedObject(view, &colorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!prior) {
        prior = view.backgroundColor;
        if (!prior || CGColorGetAlpha(prior.CGColor) < 0.6) return;
        objc_setAssociatedObject(view, &colorKey, prior, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    double percent = [NSUserDefaults.standardUserDefaults doubleForKey:@"larptok.comments.transparency"];
    UIColor *color = [prior colorWithAlphaComponent:1 - MIN(100, MAX(0, percent)) / 100.0];
    if (![color isEqual:view.backgroundColor]) view.backgroundColor = color;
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
    // Both renderers use the same style, so no renderer switch is needed.
    LTRecord(@"comments.spacing", LTCommentSpacing(cells, prefs) ? 0 : -1);
    LTOverrideFlag(cells, @"commentPanelEnableNewFont", @"comments.typography", YES, prefs);
    LTOverrideFlag(cells, @"commentEnableMoreSpaceBetweenParagraph", @"comments.typography", YES, prefs);
    LTOverrideFlag(cells, @"usesLegacyDisplayEfficiencyPadding", @"comments.typography", NO, prefs);
    LTOverrideFlag(cells, @"commentAutoTranslationButtonAvoidLikeButton", @"comments.typography", YES, prefs);
    LTOverrideFlag(cells, @"longCommentShowAllEnable", @"comments.expand", YES, prefs);
    BOOL post = LTOverrideFlag(replies, @"isAddAsPostOn", @"comments.replyPost", YES, prefs);
    BOOL story = LTOverrideFlag(replies, @"isAddAsStoryOn", @"comments.replyStory", YES, prefs);
    LTRecord(@"comments.replyPost", post ? 0 : -1);
    LTRecord(@"comments.replyStory", story ? 0 : -1);
    // Keep availability checks and submission in TikTok's own input controller.
    LTOverrideFlag(input, @"showPhotoButton", @"comments.photoInput", YES, prefs);
    LTOverrideFlag(input, @"showAudioButton", @"comments.voice", YES, prefs);
    LTOverrideFlag(NSClassFromString(@"TTKPhotoModeCommentEntranceView"), @"shouldShowPhotoButton", @"comments.photoInput", YES, prefs);
    LTOverrideFlag(input, @"showStickerIcon", @"comments.stickerInput", YES, prefs);
    LTOverrideFlag(input, @"showEmojiOrStickerButton", @"comments.stickerInput", YES, prefs);
    LTOverrideFlag(object_getClass(NSClassFromString(@"TTKCommentStickerConfig")), @"enableStickerBoard", @"comments.stickerInput", YES, prefs);
    Class model = NSClassFromString(@"AWECommentModel");
    Class tako = NSClassFromString(@"TTKCommentTakoGateHelper");
    BOOL roots = LTFilterTakoReplies(NSClassFromString(@"AWECommentResponseModel"), @"commentArray", model, tako, prefs);
    BOOL nested = LTFilterTakoReplies(model, @"replyComments", model, tako, prefs);
    LTFilterTakoReplies(NSClassFromString(@"TTKRepostCommentInfo"), @"replies", model, tako, prefs);
    LTFilterTakoReplies(NSClassFromString(@"_TtC17TikTokRepostModel23RepostReplyListResponse"), @"replies", model, tako, prefs);
    LTRecord(@"comments.hideAI", roots && nested ? 0 : -1);
    Class ideas = object_getClass(NSClassFromString(@"TTKCommentInspirationHelper"));
    LTOverrideFlag(ideas, @"enableInspirationCard", @"comments.hideAI", NO, prefs);
    LTOverrideFlag(ideas, @"shouldShowInputInspirationGuide", @"comments.hideAI", NO, prefs);
    LTOverrideFlag(NSClassFromString(@"AWECommentListHeaderView"), @"shouldShowTakoSuggestText", @"comments.hideAI", NO, prefs);
    LTOverrideFlag(object_getClass(NSClassFromString(@"TTKABTest")), @"enableCommentTakoPrompt", @"comments.hideAI", NO, prefs);
    LTOverrideFlag(NSClassFromString(@"ABTestCodeGen"), @"enableCommentTakoPrompt", @"comments.hideAI", NO, prefs);
    panels = NSHashTable.weakObjectsHashTable;
    commentCells = NSHashTable.weakObjectsHashTable;
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"larptok.comments.transparency": @38}];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"comments.typography"]) {
                BOOL enabled = LTEnabled(@"comments.typography");
                for (UIView *cell in commentCells.allObjects) {
                    if (!enabled) styleCell(cell, NO);
                    [cell setNeedsLayout];
                }
                return;
            }
            if ([note.object isEqual:@"comments.photo"] || [note.object isEqual:@"comments.sticker"]) {
                for (UIView *cell in commentCells.allObjects) [cell setNeedsLayout];
                return;
            }
            if (![note.object isEqual:@"comments.transparent"] && ![note.object isEqual:@"comments.transparency"]) return;
            for (UIView *view in panels.allObjects) background(view);
        }];
    BOOL translation = LTInstallCommentTranslation(NSClassFromString(@"AWECommentPanelBaseCell"), NSUserDefaults.standardUserDefaults);
    LTRecord(@"comments.translate", translation ? 0 : -1);
    Class manager = NSClassFromString(@"TTKPlayInteractionVideoTransformManager");
    BOOL installed = LTInstallVideoPosition(manager, ^BOOL{
        if (!LTEnabled(@"comments.transparent") || !LTEnabled(@"comments.keepVideo")) return NO;
        LTRecord(@"comments.keepVideo", 1);
        return YES;
    });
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
        LTAfter(swiftCell, @"layoutSubviews", ^(id cell) {
            [commentCells addObject:cell];
            styleCell(cell, LTEnabled(@"comments.typography"));
        });
        LTAfter(swiftCell, @"prepareForReuse", ^(id cell) { styleCell(cell, NO); });
    }
    LTAfter(@"AWECommentPanelBaseCell", @"layoutSubviews", ^(id cell) {
        [commentCells addObject:cell];
        styleCell(cell, LTEnabled(@"comments.typography"));
        flagForCell(cell);
        stickerButton(cell);
        photoButton(cell);
    });
    LTAfter(@"AWECommentPanelBaseCell", @"prepareForReuse", ^(id cell) {
        styleCell(cell, NO);
        UILabel *label = objc_getAssociatedObject(cell, &flagKey);
        label.hidden = YES;
        UIButton *button = objc_getAssociatedObject(cell, &stickerKey);
        button.hidden = YES;
        UIButton *photo = objc_getAssociatedObject(cell, &photoKey);
        photo.hidden = YES;
    });
    LTAfter(@"TTKCommentPanelViewController", @"viewDidLayoutSubviews", ^(id controller) {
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
