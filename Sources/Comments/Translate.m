#import "../Runtime.h"
#import "Translate.h"

@protocol LTTranslationPresenter
+ (void)presentFrom:(UIViewController *)parent text:(NSString *)text source:(UIView *)source;
@end

// The Objective-C-only build has no SwiftUI translation sheet.
static Class<LTTranslationPresenter> presenter;
static char translationKey, nativeAlphaKey, maskedDotKey;

static BOOL translateCell(UITableViewCell *cell, UIView *sender) {
    if (!cell.window.isKeyWindow || cell.isEditing || !sender.window || sender.hidden ||
        (sender != cell && ![sender isDescendantOfView:cell]) || !LTEnabled(@"comments.translate")) return NO;
    UIViewController *top = LTTopController(cell.window);
    if (!top || top.isBeingDismissed || top.isBeingPresented ||
        ![cell isDescendantOfView:top.viewIfLoaded]) return NO;
    if (LTNativeTranslationAvailable(cell)) {
        SEL action = NSSelectorFromString(@"didTapTranslateButton");
        Method method = LTMethod(cell.class, action, "v16@0:8");
        if (!method) return NO;
        ((void (*)(id, SEL))method_getImplementation(method))(cell, action);
    } else {
        NSString *text = LTCommentTranslationSource(cell);
        if (!presenter || !text.length) return NO;
        [presenter presentFrom:top text:text source:sender];
    }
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

static BOOL visibleInCell(UIView *view, UITableViewCell *cell) {
    if (![view isKindOfClass:UIView.class] || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *node = view; node; node = node.superview) {
        if (node == cell) return YES;
        if (node.hidden || node.alpha < 0.01) return NO;
    }
    return NO;
}

static BOOL dotVisibleInCell(UIView *view, UITableViewCell *cell) {
    if (![view isKindOfClass:UIView.class] || CGRectIsEmpty(view.bounds)) return NO;
    NSNumber *saved = objc_getAssociatedObject(cell, &maskedDotKey);
    for (UIView *node = view; node; node = node.superview) {
        if (node == cell) return YES;
        if (node.hidden) return NO;
        if (node.alpha < 0.01 && !(node == view && saved)) return NO;
    }
    return NO;
}

static void maskDot(UITableViewCell *cell, BOOL mask) {
    UIView *dot = LTObject(cell, @"currentReplyLineLastView");
    if (![dot isKindOfClass:UIView.class] || ![dot isDescendantOfView:cell]) return;
    NSNumber *saved = objc_getAssociatedObject(cell, &maskedDotKey);
    if (mask) {
        if (!saved)
            objc_setAssociatedObject(cell, &maskedDotKey, @(dot.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (dot.alpha != 0) dot.alpha = 0;
    } else if (saved) {
        if (dot.alpha == 0) dot.alpha = saved.doubleValue;
        objc_setAssociatedObject(cell, &maskedDotKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static BOOL collisions(UITableViewCell *cell, CGRect frame, NSArray<NSString *> *keys, UIView *ignore) {
    CGRect padded = CGRectInset(frame, -3, 0);
    for (NSString *key in keys) {
        UIView *neighbor = LTObject(cell, key);
        if (!visibleInCell(neighbor, cell) || neighbor == ignore || [ignore isDescendantOfView:neighbor]) continue;
        if (CGRectIntersectsRect(padded, [neighbor convertRect:neighbor.bounds toView:cell])) return YES;
    }
    return NO;
}

static CGRect translationFrame(UITableViewCell *cell, UIButton *button, BOOL *usesDot) {
    if (usesDot) *usesDot = NO;
    CGRect content = [cell.contentView convertRect:cell.contentView.bounds toView:cell];
    UIView *dot = LTObject(cell, @"currentReplyLineLastView");
    if (dotVisibleInCell(dot, cell)) {
        CGRect anchor = [dot convertRect:dot.bounds toView:cell];
        if (!CGRectIsEmpty(anchor)) {
            CGRect frame = CGRectMake(CGRectGetMidX(anchor) - LTTranslationWidth / 2.0,
                                      CGRectGetMidY(anchor) - LTTranslationHeight / 2.0,
                                      LTTranslationWidth, LTTranslationHeight);
            if (CGRectContainsRect(content, frame) && CGRectContainsRect(cell.bounds, frame) &&
                !collisions(cell, frame, @[@"likeButton", @"dislikeButton", @"timeLabel"], nil)) {
                if (usesDot) *usesDot = YES;
                return frame;
            }
        }
    }
    UIView *reply = LTObject(cell, @"replyLabel");
    if (!visibleInCell(reply, cell)) reply = LTObject(cell, @"replyButton");
    if (!visibleInCell(reply, cell)) return CGRectNull;
    CGRect anchor = [reply convertRect:reply.bounds toView:cell];
    BOOL rtl = reply.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat x = LTTranslationOrigin(CGRectGetMinX(anchor), CGRectGetMaxX(anchor),
                                     CGRectGetMinX(content) + 4, CGRectGetMaxX(content) - 4, rtl);
    if (!isfinite(x)) return CGRectNull;
    CGRect frame = CGRectMake(x, CGRectGetMidY(anchor) - LTTranslationHeight / 2.0,
                              LTTranslationWidth, LTTranslationHeight);
    if (!CGRectContainsRect(content, frame) || !CGRectContainsRect(cell.bounds, frame)) return CGRectNull;
    if (collisions(cell, frame, @[@"likeButton", @"dislikeButton", @"currentReplyLineLastView", @"timeLabel"], reply))
        return CGRectNull;
    NSArray *nativeButtons = @[LTObject(cell, @"translateButton") ?: NSNull.null,
                               LTObject(cell, @"translateNewLineButton") ?: NSNull.null,
                               LTObject(cell, @"audioTranslateButton") ?: NSNull.null];
    for (UIView *neighbor in reply.superview.subviews) {
        if (neighbor == reply || neighbor == button || neighbor == dot || neighbor.hidden ||
            neighbor.alpha < 0.01 || [nativeButtons containsObject:neighbor]) continue;
        // Decorative cards and non-interactive wrappers should not hide the button.
        if (![neighbor isKindOfClass:UIControl.class] && ![neighbor isKindOfClass:UILabel.class]) continue;
        if (CGRectIntersectsRect(CGRectInset(frame, -3, 0), [neighbor convertRect:neighbor.bounds toView:cell]))
            return CGRectNull;
    }
    return frame;
}

// Leave TikTok's layout constraints and original target/actions intact. A cell can
// switch between the inline, newline and audio controls without being recycled.
static void maskNative(UITableViewCell *cell, BOOL mask) {
    NSMapTable<UIView *, NSNumber *> *saved = objc_getAssociatedObject(cell, &nativeAlphaKey);
    if (!mask) {
        for (UIView *view in saved) {
            if (view.alpha == 0) view.alpha = [saved objectForKey:view].doubleValue;
        }
        if (saved) objc_setAssociatedObject(cell, &nativeAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    for (NSString *key in @[@"translateButton", @"translateNewLineButton", @"audioTranslateButton"]) {
        UIView *view = LTObject(cell, key);
        if (![view isKindOfClass:UIView.class] || ![view isDescendantOfView:cell] || view.alpha == 0) continue;
        if (!saved) {
            saved = NSMapTable.weakToStrongObjectsMapTable;
            objc_setAssociatedObject(cell, &nativeAlphaKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [saved setObject:@(view.alpha) forKey:view];
        view.alpha = 0;
    }
}

static void detachTranslation(UITableViewCell *cell) {
    maskNative(cell, NO);
    maskDot(cell, NO);
    setShortcut(cell, NO);
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    if (button.superview) [button removeFromSuperview];
}

static void updateTranslation(UITableViewCell *cell) {
    if (!LTEnabled(@"comments.translate") || cell.isEditing) { detachTranslation(cell); return; }
    BOOL native = LTNativeTranslationAvailable(cell);
    if (!native && (!presenter || !LTCommentTranslationSource(cell).length)) {
        detachTranslation(cell);
        return;
    }
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    BOOL usesDot = NO;
    CGRect frame = translationFrame(cell, button, &usesDot);
    if (CGRectIsNull(frame)) {
        maskNative(cell, NO);
        maskDot(cell, NO);
        setShortcut(cell, NO);
        if (button.superview) [button removeFromSuperview];
        return;
    }
    maskNative(cell, native);
    maskDot(cell, usesDot);
    setShortcut(cell, YES);
    if (!button) {
        __weak UITableViewCell *weakCell = cell;
        UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:13
            weight:UIImageSymbolWeightMedium];
        UIImage *icon = [UIImage systemImageNamed:@"character.bubble" withConfiguration:size];
        UIAction *translate = [UIAction actionWithTitle:@"" image:icon identifier:nil handler:^(UIAction *action) {
            translateCell(weakCell, action.sender);
        }];
        button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:translate];
        button.tintColor = UIColor.secondaryLabelColor;
        objc_setAssociatedObject(cell, &translationKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    button.accessibilityLabel = LTTitle(@"Перевести комментарий", @"Translate comment");
    if (!CGRectEqualToRect(button.frame, frame)) button.frame = frame;
    if (button.superview != cell) [cell addSubview:button];
}

BOOL LTInstallSystemCommentTranslation(Class cls) {
    if (@available(iOS 17.4, *)) {
        Class bridge = NSClassFromString(@"LTCommentTranslationPresenter");
        if ([bridge respondsToSelector:@selector(presentFrom:text:source:)]) presenter = bridge;
    }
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
            detachTranslation(cell);
            [cells removeObject:cell];
        });
    }
    if (!installed) return NO;
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (![note.object isEqual:@"comments.translate"]) return;
            BOOL enabled = LTEnabled(@"comments.translate");
            for (UITableViewCell *cell in cells.allObjects) {
                if (!enabled) detachTranslation(cell);
                [cell setNeedsLayout];
            }
        }];
    return YES;
}
