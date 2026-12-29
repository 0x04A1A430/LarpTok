#import "../Runtime.h"
#import "Translate.h"

@protocol LTTranslationPresenter
+ (void)presentFrom:(UIViewController *)parent text:(NSString *)text source:(UIButton *)source;
@end

// The Objective-C-only build has no SwiftUI translation sheet.
static Class<LTTranslationPresenter> presenter;
static char translationKey;

static CGRect translationFrame(UIView *cell) {
    // Both 48.3.0 implementations expose storyAvatarView. Replies are indented.
    for (NSString *key in @[@"storyAvatarView", @"avatarView2", @"avatar"]) {
        UIView *avatar = LTObject(cell, key);
        if (![avatar isKindOfClass:UIView.class] || avatar.hidden || ![avatar isDescendantOfView:cell] ||
            CGRectIsEmpty(avatar.bounds)) continue;
        CGRect rect = [avatar convertRect:avatar.bounds toView:cell];
        CGFloat side = MIN(40, CGRectGetHeight(cell.bounds) - CGRectGetMaxY(rect));
        if (side < 28) continue;
        CGRect frame = CGRectMake(CGRectGetMidX(rect) - side / 2, CGRectGetMaxY(rect), side, side);
        if (!CGRectContainsRect(cell.bounds, frame)) continue;
        UIView *name = LTObject(cell, @"nameLabel");
        if ([name isKindOfClass:UIView.class] && [name isDescendantOfView:cell] && !name.hidden) {
            CGRect label = [name convertRect:name.bounds toView:cell];
            if (CGRectGetMaxX(frame) > CGRectGetMinX(label) && CGRectGetMinX(frame) < CGRectGetMaxX(label)) continue;
        }
        return frame;
    }
    return CGRectNull;
}

static void updateTranslation(UIView *cell) {
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    if (!LTEnabled(@"comments.translate") || !LTCommentTranslationSource(cell)) {
        button.hidden = YES;
        return;
    }
    CGRect frame = translationFrame(cell);
    if (CGRectIsNull(frame)) { button.hidden = YES; return; }
    if (!button) {
        __weak UIView *weakCell = cell;
        UIAction *translate = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"character.bubble"]
            identifier:nil handler:^(UIAction *action) {
                UIView *source = weakCell;
                if (!source.window || !LTEnabled(@"comments.translate")) return;
                NSString *text = LTCommentTranslationSource(source);
                UIViewController *top = LTTopController(source.window);
                if (!text.length || !top || top.isBeingDismissed || top.isBeingPresented) return;
                [presenter presentFrom:top text:text source:objc_getAssociatedObject(source, &translationKey)];
                LTRecord(@"comments.translate", 1);
            }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:translate];
        button.tintColor = UIColor.secondaryLabelColor;
        [cell addSubview:button];
        objc_setAssociatedObject(cell, &translationKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.accessibilityLabel = LTTitle(@"Перевести комментарий", @"Translate comment");
    button.frame = frame;
    button.hidden = NO;
}

BOOL LTInstallSystemCommentTranslation(Class cls) {
    Class bridge = NSClassFromString(@"LTCommentTranslationPresenter");
    if (![bridge respondsToSelector:@selector(presentFrom:text:source:)]) return NO;
    presenter = bridge;
    NSHashTable *cells = NSHashTable.weakObjectsHashTable;
    Class swift = NSClassFromString(@"_TtC17TikTokCommentImpl23TTKCommentTableViewCell");
    BOOL installed = NO;
    for (Class type in @[cls ?: NSNull.class, swift ?: NSNull.class]) {
        if (![type isSubclassOfClass:UITableViewCell.class] ||
            (type != cls && cls && [type isSubclassOfClass:cls]) ||
            !LTMethod(type, NSSelectorFromString(@"commentModel"), "@16@0:8")) continue;
        installed = YES;
        LTAfter(NSStringFromClass(type), @"layoutSubviews", ^(id cell) {
            [cells addObject:cell];
            updateTranslation(cell);
        });
        LTAfter(NSStringFromClass(type), @"prepareForReuse", ^(id cell) {
            UIButton *button = objc_getAssociatedObject(cell, &translationKey);
            button.hidden = YES;
            [cells removeObject:cell];
        });
    }
    if (!installed) return NO;
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"comments.translate"])
                for (UIView *cell in cells.allObjects) [cell setNeedsLayout];
        }];
    return YES;
}
