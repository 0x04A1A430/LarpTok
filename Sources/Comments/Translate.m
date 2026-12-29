#import "../Runtime.h"
#import "Translate.h"

@protocol LTTranslationPresenter
+ (void)presentFrom:(UIViewController *)parent text:(NSString *)text source:(UIView *)source;
@end

// The Objective-C-only build has no SwiftUI translation sheet.
static Class<LTTranslationPresenter> presenter;
static char translationKey;

static BOOL translateCell(UITableViewCell *cell, UIView *sender) {
    if (!cell.window.isKeyWindow || cell.isEditing || !sender.window || sender.hidden ||
        (sender != cell && ![sender isDescendantOfView:cell]) || !LTEnabled(@"comments.translate")) return NO;
    NSString *text = LTCommentTranslationSource(cell);
    UIViewController *top = LTTopController(cell.window);
    if (!text.length || !top || top.isBeingDismissed || top.isBeingPresented ||
        ![cell isDescendantOfView:top.viewIfLoaded]) return NO;
    [presenter presentFrom:top text:text source:sender];
    LTRecord(@"comments.translate", 1);
    return YES;
}

@interface LTTranslationTap : UITapGestureRecognizer <UIGestureRecognizerDelegate>
@property(nonatomic, strong) UIAccessibilityCustomAction *translateAction;
@end

@implementation LTTranslationTap
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (UIAccessibilityIsVoiceOverRunning() || !LTEnabled(@"comments.translate")) return NO;
    for (UIView *node = touch.view; node; node = node.superview) {
        if ([node isKindOfClass:UIControl.class] || [node isKindOfClass:UITextView.class]) return NO;
        for (UIGestureRecognizer *other in node.gestureRecognizers) {
            if (other == self || !other.enabled) continue;
            if (other.state == UIGestureRecognizerStateBegan || other.state == UIGestureRecognizerStateChanged ||
                ([other isKindOfClass:UITapGestureRecognizer.class] &&
                 ((UITapGestureRecognizer *)other).numberOfTouchesRequired == 2)) return NO;
        }
    }
    return YES;
}

- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other { return NO; }

- (void)translate {
    if (self.state == UIGestureRecognizerStateRecognized && [self.view isKindOfClass:UITableViewCell.class])
        translateCell((UITableViewCell *)self.view, self.view);
}
@end

static void setShortcut(UITableViewCell *cell, BOOL enabled) {
    static char shortcutKey;
    LTTranslationTap *tap = objc_getAssociatedObject(cell, &shortcutKey);
    if (!tap && !enabled) return;
    if (!tap) {
        tap = [LTTranslationTap new];
        tap.numberOfTouchesRequired = 2;
        tap.delegate = tap;
        tap.cancelsTouchesInView = NO;
        tap.delaysTouchesBegan = NO;
        tap.delaysTouchesEnded = NO;
        [tap addTarget:tap action:@selector(translate)];
        __weak LTTranslationTap *weak = tap;
        tap.translateAction = [[UIAccessibilityCustomAction alloc] initWithName:LTTitle(@"Перевести", @"Translate")
            actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
                UITableViewCell *source = (UITableViewCell *)weak.view;
                return source && translateCell(source, source);
            }];
        objc_setAssociatedObject(cell, &shortcutKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (enabled && tap.view != cell) [cell addGestureRecognizer:tap];
    if (!enabled && tap.view == cell) [cell removeGestureRecognizer:tap];
    NSArray *current = cell.accessibilityCustomActions;
    NSArray *actions = LTTranslationActions(current, tap.translateAction, enabled);
    if (actions != current) cell.accessibilityCustomActions = actions;
    if (!enabled) objc_setAssociatedObject(cell, &shortcutKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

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

static void detachTranslation(UITableViewCell *cell, UIButton *button) {
    if (!button) return;
    button.hidden = YES;
    if (cell.accessoryView == button) cell.accessoryView = nil;
    [button removeFromSuperview];
}

static void updateTranslation(UITableViewCell *cell) {
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    BOOL eligible = LTEnabled(@"comments.translate") && LTCommentTranslationSource(cell).length > 0;
    // Adding an accessory can wrap the text onto another line. Keep that
    // placement until reuse to avoid alternating between two row heights.
    BOOL accessory = button && cell.accessoryView == button;
    CGRect frame = eligible && !accessory ? translationFrame(cell) : CGRectNull;
    BOOL reserved = cell.accessoryType != UITableViewCellAccessoryNone ||
        (cell.accessoryView && cell.accessoryView != button);
    LTTranslationPlacement placement = LTTranslationPosition(eligible, cell.isEditing, !CGRectIsNull(frame), reserved);
    setShortcut(cell, placement == LTTranslationShortcut);
    if (placement == LTTranslationHidden || placement == LTTranslationShortcut) {
        detachTranslation(cell, button);
        return;
    }
    if (!button) {
        __weak UITableViewCell *weakCell = cell;
        UIAction *translate = [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"character.bubble"]
            identifier:nil handler:^(UIAction *action) {
                UITableViewCell *source = weakCell;
                translateCell(source, objc_getAssociatedObject(source, &translationKey));
            }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:translate];
        button.tintColor = UIColor.secondaryLabelColor;
        objc_setAssociatedObject(cell, &translationKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.accessibilityLabel = LTTitle(@"Перевести комментарий", @"Translate comment");
    if (placement == LTTranslationAccessory) {
        // Let UIKit reserve space on short rows instead of covering Reply or Like.
        if (cell.accessoryView != button) {
            [button removeFromSuperview];
            button.frame = CGRectMake(0, 0, 36, 36);
            cell.accessoryView = button;
        }
    } else {
        if (cell.accessoryView == button) cell.accessoryView = nil;
        if (button.superview != cell) [cell addSubview:button];
        button.frame = frame;
    }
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
            setShortcut(cell, NO);
            UIButton *button = objc_getAssociatedObject(cell, &translationKey);
            detachTranslation(cell, button);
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
