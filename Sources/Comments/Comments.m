#import "../Runtime.h"
#import "VideoPosition.h"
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

static char flagKey, colorKey;

static NSString *countryFlag(id author) {
    static NSSet *codes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ codes = [NSSet setWithArray:NSLocale.ISOCountryCodes]; });
    for (NSString *name in @[@"region", @"countryCode", @"accountRegion", @"country"]) {
        NSString *region = LTObject(author, name);
        if (![region isKindOfClass:NSString.class] || region.length != 2) continue;
        NSString *code = region.uppercaseString;
        if (![codes containsObject:code]) continue;
        uint32_t letters[] = {0x1f1e6 + [code characterAtIndex:0] - 'A',
                              0x1f1e6 + [code characterAtIndex:1] - 'A'};
        return [[NSString alloc] initWithBytes:letters length:sizeof(letters)
                                      encoding:NSUTF32LittleEndianStringEncoding];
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

static void background(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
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
    UIColor *color = [prior colorWithAlphaComponent:0.62];
    if (![color isEqual:view.backgroundColor]) view.backgroundColor = color;
}

void LTInstallComments(void) {
    Class manager = NSClassFromString(@"TTKPlayInteractionVideoTransformManager");
    BOOL installed = LTInstallVideoPosition(manager, ^BOOL{
        if (!LTEnabled(@"comments.transparent") || !LTEnabled(@"comments.keepVideo")) return NO;
        LTRecord(@"comments.keepVideo", 1);
        return YES;
    });
    LTRecord(@"comments.keepVideo", installed ? 0 : -1);
    Class guide = NSClassFromString(@"TTKCommentGuideComponent");
    SEL shouldShow = NSSelectorFromString(@"shouldShowDoubleTapGestureGuide");
    Method tip = LTMethod(guide, shouldShow, "B16@0:8");
    LTRecord(@"comments.tooltip", tip ? 0 : -1);
    if (tip) {
        IMP old = method_getImplementation(tip);
        class_replaceMethod(guide, shouldShow, imp_implementationWithBlock(^BOOL(id owner) {
            LTRecord(@"comments.tooltip", 1);
            return !LTEnabled(@"comments.tooltip") && ((BOOL(*)(id,SEL))old)(owner, shouldShow);
        }), method_getTypeEncoding(tip));
    }
    LTAfter(@"AWECommentPanelBaseCell", @"layoutSubviews", ^(id cell) {
        flagForCell(cell);
        stickerButton(cell);
    });
    LTAfter(@"AWECommentPanelBaseCell", @"prepareForReuse", ^(id cell) {
        UILabel *label = objc_getAssociatedObject(cell, &flagKey);
        label.hidden = YES;
        UIButton *button = objc_getAssociatedObject(cell, &stickerKey);
        button.hidden = YES;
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
