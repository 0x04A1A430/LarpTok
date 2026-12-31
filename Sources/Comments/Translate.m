#import "../Runtime.h"
#import "Translate.h"

@protocol LTTranslationPresenter
+ (void)translateText:(NSString *)text from:(UIViewController *)parent completion:(void (^)(NSString *))completion;
@end

static Class<LTTranslationPresenter> presenter;
static char translationKey, nativeAlphaKey, translatedStateKey;

static BOOL hasTranslator(void) {
    return presenter && class_getClassMethod(presenter,
        NSSelectorFromString(@"translateText:from:completion:")) != NULL;
}

static BOOL translateCell(UITableViewCell *cell, UIView *sender) {
    if (!cell.window.isKeyWindow || cell.isEditing || !sender.window || sender.hidden ||
        (sender != cell && ![sender isDescendantOfView:cell]) || !LTEnabled(@"comments.translate")) return NO;
    UIViewController *top = LTTopController(cell.window);
    if (!top || top.isBeingDismissed || top.isBeingPresented ||
        ![cell isDescendantOfView:top.viewIfLoaded]) return NO;
    NSMutableDictionary *state = objc_getAssociatedObject(cell, &translatedStateKey);
    if (state) {
        UIView *label = state[@"label"];
        NSString *original = state[@"original"];
        if (label && original) {
            if ([label isKindOfClass:UILabel.class]) ((UILabel *)label).text = original;
            else if ([label isKindOfClass:UITextView.class]) ((UITextView *)label).text = original;
            else [label setValue:original forKey:@"text"];
            [label invalidateIntrinsicContentSize];
            [cell setNeedsLayout];
            objc_setAssociatedObject(cell, &translatedStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            LTRecord(@"comments.translate", 2);
            return YES;
        }
    }
    NSString *text = LTCommentTranslationSource(cell);
    if (!text.length) return NO;
    if (!hasTranslator()) {
        if (LTNativeTranslationAvailable(cell)) {
            SEL action = NSSelectorFromString(@"didTapTranslateButton");
            Method method = LTMethod(cell.class, action, "v16@0:8");
            if (!method) return NO;
            ((void (*)(id, SEL))method_getImplementation(method))(cell, action);
            LTRecord(@"comments.translate", 1);
            return YES;
        }
        return NO;
    }
    __weak UITableViewCell *weakCell = cell;
    [presenter translateText:text from:top completion:^(NSString *result) {
        UITableViewCell *target = weakCell;
        if (!target || !result.length) return;
        UIView *label = nil;
        NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:target.contentView];
        NSUInteger visited = 0;
        while (pending.count && visited++ < 160 && !label) {
            UIView *view = pending.firstObject;
            [pending removeObjectAtIndex:0];
            NSString *value = nil;
            if ([view isKindOfClass:UILabel.class]) value = ((UILabel *)view).attributedText.string ?: ((UILabel *)view).text;
            else if ([view isKindOfClass:UITextView.class]) value = ((UITextView *)view).text;
            if (value.length && ([value isEqual:text] || [value containsString:text])) {
                label = view;
                break;
            }
            [pending addObjectsFromArray:view.subviews];
        }
        if (!label) return;
        NSString *original = [label isKindOfClass:UILabel.class] ?
            (((UILabel *)label).text ?: ((UILabel *)label).attributedText.string) :
            ([label isKindOfClass:UITextView.class] ? ((UITextView *)label).text : nil);
        if (!original.length) return;
        if ([label isKindOfClass:UILabel.class]) ((UILabel *)label).text = result;
        else if ([label isKindOfClass:UITextView.class]) ((UITextView *)label).text = result;
        else [label setValue:result forKey:@"text"];
        [label invalidateIntrinsicContentSize];
        objc_setAssociatedObject(target, &translatedStateKey,
            [@{@"label": label, @"original": original} mutableCopy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [target setNeedsLayout];
        LTRecord(@"comments.translate", 1);
    }];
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
            if (other.state == UIGestureRecognizerStateBegan || other.state == UIGestureRecognizerStateChanged) return NO;
            if ([other isKindOfClass:UITapGestureRecognizer.class] &&
                ((UITapGestureRecognizer *)other).numberOfTouchesRequired == 2) return NO;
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

static BOOL collision(UITableViewCell *cell, CGRect frame, UIView *ignore) {
    CGRect padded = CGRectInset(frame, -2, -1);
    static NSArray<NSString *> *keys;
    if (!keys) keys = @[@"likeButton", @"dislikeButton", @"timeLabel", @"currentReplyLineLastView"];
    for (NSString *key in keys) {
        UIView *neighbor = LTObject(cell, key);
        if (!visibleInCell(neighbor, cell) || neighbor == ignore || [ignore isDescendantOfView:neighbor]) continue;
        if (CGRectIntersectsRect(padded, [neighbor convertRect:neighbor.bounds toView:cell])) return YES;
    }
    return NO;
}

static CGRect translationFrame(UITableViewCell *cell, UIButton *button) {
    CGRect content = [cell.contentView convertRect:cell.contentView.bounds toView:cell];
    UIView *reply = LTObject(cell, @"replyLabel");
    if (!visibleInCell(reply, cell)) reply = LTObject(cell, @"replyButton");
    if (!visibleInCell(reply, cell)) return CGRectNull;
    CGRect anchor = [reply convertRect:reply.bounds toView:cell];
    BOOL rtl = reply.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat x = LTTranslationOrigin(CGRectGetMinX(anchor), CGRectGetMaxX(anchor),
                                     CGRectGetMinX(content) + 2, CGRectGetMaxX(content) - 2, rtl);
    if (!isfinite(x)) return CGRectNull;
    CGFloat y = CGRectGetMidY(anchor) - LTTranslationHeight / 2.0;
    CGRect frame = CGRectMake(x, y, LTTranslationWidth, LTTranslationHeight);
    // Slide past nearby metadata instead of drawing over Reply/time or controls.
    for (int pass = 0; pass < 6 && !CGRectContainsRect(content, frame); pass++) {
        x = rtl ? x + 4 : x - 4;
        frame.origin.x = x;
    }
    for (int pass = 0; pass < 8; pass++) {
        if (CGRectContainsRect(content, frame) && CGRectContainsRect(cell.bounds, frame) &&
            !collision(cell, frame, reply)) return frame;
        UIView *hits = nil;
        for (NSString *key in @[@"timeLabel", @"likeButton", @"dislikeButton", @"currentReplyLineLastView"]) {
            UIView *neighbor = LTObject(cell, key);
            if (!visibleInCell(neighbor, cell) || neighbor == reply) continue;
            CGRect rect = [neighbor convertRect:neighbor.bounds toView:cell];
            if (CGRectIntersectsRect(CGRectInset(frame, -2, -1), rect)) { hits = neighbor; break; }
        }
        if (!hits) break;
        CGRect rect = [hits convertRect:hits.bounds toView:cell];
        frame.origin.x = rtl ? CGRectGetMinX(rect) - LTTranslationGap - LTTranslationWidth :
                               CGRectGetMaxX(rect) + LTTranslationGap;
    }
    return CGRectNull;
}

static void maskNative(UITableViewCell *cell, BOOL mask) {
    NSMapTable<UIView *, NSNumber *> *saved = objc_getAssociatedObject(cell, &nativeAlphaKey);
    if (!mask) {
        for (UIView *view in saved)
            if (view.alpha == 0) view.alpha = [saved objectForKey:view].doubleValue;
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
    setShortcut(cell, NO);
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    if (button.superview) [button removeFromSuperview];
    objc_setAssociatedObject(cell, &translatedStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void updateTranslation(UITableViewCell *cell) {
    if (!LTEnabled(@"comments.translate") || cell.isEditing) { detachTranslation(cell); return; }
    BOOL bridge = hasTranslator() && LTCommentTranslationSource(cell).length;
    BOOL native = !bridge && LTNativeTranslationAvailable(cell);
    if (!bridge && !native) {
        detachTranslation(cell);
        return;
    }
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    CGRect frame = translationFrame(cell, button);
    if (CGRectIsNull(frame)) {
        maskNative(cell, NO);
        setShortcut(cell, NO);
        if (button.superview) [button removeFromSuperview];
        return;
    }
    maskNative(cell, YES);
    setShortcut(cell, YES);
    if (!button) {
        __weak UITableViewCell *weakCell = cell;
        UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:11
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
    if (cell.subviews.lastObject != button) [cell bringSubviewToFront:button];
}

BOOL LTInstallSystemCommentTranslation(Class cls) {
    if (@available(iOS 17.4, *)) {
        Class bridge = NSClassFromString(@"LTCommentTranslationPresenter");
        if ([bridge respondsToSelector:@selector(translateText:from:completion:)]) presenter = bridge;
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
