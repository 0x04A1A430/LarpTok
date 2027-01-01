#import "../Runtime.h"
#import "Translate.h"

static char translationKey, nativeAlphaKey, translatedStateKey;

static NSString *translationLanguage(void) {
    NSString *preferred = NSLocale.preferredLanguages.firstObject ?: @"en";
    NSString *code = [[preferred componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@"-_"]] firstObject].lowercaseString;
    if (!code.length) return @"en";
    if ([code isEqual:@"zh"]) {
        return ([preferred rangeOfString:@"TW" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [preferred rangeOfString:@"HK" options:NSCaseInsensitiveSearch].location != NSNotFound) ? @"zh-TW" : @"zh-CN";
    }
    return code;
}

static NSString *translationSourceLanguage(NSString *text) {
    NSUInteger length = MIN(text.length, (NSUInteger)400);
    BOOL cyrillic = NO, kana = NO, hangul = NO, han = NO, arabic = NO, hebrew = NO, devanagari = NO, thai = NO;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [text characterAtIndex:i];
        if ((c >= 0x0400 && c <= 0x052F)) cyrillic = YES;
        else if (c >= 0x3040 && c <= 0x30FF) kana = YES;
        else if (c >= 0xAC00 && c <= 0xD7AF) hangul = YES;
        else if (c >= 0x4E00 && c <= 0x9FFF) han = YES;
        else if (c >= 0x0600 && c <= 0x06FF) arabic = YES;
        else if (c >= 0x0590 && c <= 0x05FF) hebrew = YES;
        else if (c >= 0x0900 && c <= 0x097F) devanagari = YES;
        else if (c >= 0x0E00 && c <= 0x0E7F) thai = YES;
    }
    if (kana) return @"ja";
    if (hangul) return @"ko";
    if (han) return @"zh-CN";
    if (arabic) return @"ar";
    if (hebrew) return @"he";
    if (devanagari) return @"hi";
    if (thai) return @"th";
    if (cyrillic) return @"ru";
    return @"en";
}

static NSString *decodeHTMLEntities(NSString *text) {
    if (!text.length) return text;
    NSDictionary *entities = @{
        @"&amp;": @"&", @"&quot;": @"\"", @"&#39;": @"'", @"&apos;": @"'",
        @"&lt;": @"<", @"&gt;": @">", @"&nbsp;": @" "
    };
    NSString *result = text;
    for (NSString *key in entities)
        result = [result stringByReplacingOccurrencesOfString:key withString:entities[key]];
    return result;
}

static void translateTextMyMemory(NSString *text, void (^completion)(NSString *)) {
    NSString *source = translationSourceLanguage(text);
    NSString *target = translationLanguage();
    if ([source isEqualToString:target]) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(text); });
        return;
    }
    NSURLComponents *parts = [NSURLComponents componentsWithString:@"https://api.mymemory.translated.net/get"];
    parts.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"q" value:text],
        [NSURLQueryItem queryItemWithName:@"langpair" value:[NSString stringWithFormat:@"%@|%@", source, target]]
    ];
    NSURL *url = parts.URL;
    if (!url) { completion(nil); return; }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"GET";
    request.timeoutInterval = 8;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 8;
    config.timeoutIntervalForResource = 12;
    config.URLCache = nil;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSString *result = nil;
            if (!error && data.length && [response isKindOfClass:NSHTTPURLResponse.class] &&
                ((NSHTTPURLResponse *)response).statusCode == 200) {
                id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([root isKindOfClass:NSDictionary.class]) {
                    id status = root[@"responseStatus"];
                    id info = root[@"responseData"];
                    id translated = [info isKindOfClass:NSDictionary.class] ? info[@"translatedText"] : nil;
                    BOOL ok = status == nil || ([status isKindOfClass:NSNumber.class] && [status integerValue] == 200);
                    if (ok && [translated isKindOfClass:NSString.class] && [translated length] &&
                        [translated rangeOfString:@"MYMEMORY WARNING"].location == NSNotFound &&
                        ![translated isEqualToString:text]) {
                        result = decodeHTMLEntities(translated);
                    }
                }
            }
            [session finishTasksAndInvalidate];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(result); });
        }];
    [task resume];
}

static void translateTextGoogle(NSString *text, void (^completion)(NSString *)) {
    NSURLComponents *parts = [NSURLComponents componentsWithString:@"https://translate.googleapis.com/translate_a/single"];
    parts.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"client" value:@"gtx"],
        [NSURLQueryItem queryItemWithName:@"sl" value:@"auto"],
        [NSURLQueryItem queryItemWithName:@"tl" value:translationLanguage()],
        [NSURLQueryItem queryItemWithName:@"dt" value:@"t"],
        [NSURLQueryItem queryItemWithName:@"q" value:text]
    ];
    NSURL *url = parts.URL;
    if (!url) { completion(nil); return; }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"GET";
    request.timeoutInterval = 10;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 10;
    config.timeoutIntervalForResource = 15;
    config.URLCache = nil;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSString *result = nil;
            if (!error && data.length && [response isKindOfClass:NSHTTPURLResponse.class] &&
                ((NSHTTPURLResponse *)response).statusCode == 200) {
                id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([root isKindOfClass:NSArray.class] && [root count] && [root[0] isKindOfClass:NSArray.class]) {
                    NSMutableString *joined = [NSMutableString string];
                    for (id part in (NSArray *)root[0]) {
                        if ([part isKindOfClass:NSArray.class] && [part count] &&
                            [part[0] isKindOfClass:NSString.class]) [joined appendString:part[0]];
                    }
                    if (joined.length) result = joined.copy;
                }
            }
            [session finishTasksAndInvalidate];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(result); });
        }];
    [task resume];
}

static void translateTextHTTP(NSString *text, void (^completion)(NSString *)) {
    translateTextMyMemory(text, ^(NSString *result) {
        if (result.length) { completion(result); return; }
        translateTextGoogle(text, completion);
    });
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
        NSAttributedString *attributed = state[@"attributed"];
        if (label && original) {
            if (attributed && [label isKindOfClass:UILabel.class])
                ((UILabel *)label).attributedText = attributed;
            else if (attributed && [label isKindOfClass:UITextView.class])
                ((UITextView *)label).attributedText = attributed;
            else if ([label isKindOfClass:UILabel.class]) ((UILabel *)label).text = original;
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
    __weak UITableViewCell *weakCell = cell;
    translateTextHTTP(text, ^(NSString *result) {
        UITableViewCell *target = weakCell;
        if (!target || !result.length) return;
        // Cell reuse while the network request is in flight must not rewrite a different comment.
        if (![LTCommentTranslationSource(target) isEqualToString:text]) return;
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
            (((UILabel *)label).attributedText.string ?: ((UILabel *)label).text) :
            ([label isKindOfClass:UITextView.class] ? (((UITextView *)label).attributedText.string ?: ((UITextView *)label).text) : nil);
        if (!original.length) return;
        NSAttributedString *attributed = nil;
        if ([label isKindOfClass:UILabel.class]) attributed = ((UILabel *)label).attributedText.copy;
        else if ([label isKindOfClass:UITextView.class]) attributed = ((UITextView *)label).attributedText.copy;
        if ([label isKindOfClass:UILabel.class]) ((UILabel *)label).text = result;
        else if ([label isKindOfClass:UITextView.class]) ((UITextView *)label).text = result;
        else [label setValue:result forKey:@"text"];
        [label invalidateIntrinsicContentSize];
        NSMutableDictionary *saved = [@{@"label": label, @"original": original} mutableCopy];
        if (attributed) saved[@"attributed"] = attributed;
        objc_setAssociatedObject(target, &translatedStateKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [target setNeedsLayout];
        LTRecord(@"comments.translate", 1);
    });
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

static BOOL looksLikeNativeTranslate(UIView *view, UIButton *custom) {
    if (!view || view == custom || view.accessibilityElementsHidden) return NO;
    NSString *cls = NSStringFromClass(view.class) ?: @"";
    NSRange range = [cls rangeOfString:@"translate" options:NSCaseInsensitiveSearch];
    if (range.location != NSNotFound && ![cls containsString:@"LTTranslation"]) return YES;
    NSString *label = view.accessibilityLabel ?: @"";
    NSString *lower = label.lowercaseString;
    if (([lower containsString:@"translate"] || [lower containsString:@"перевест"] ||
         [lower containsString:@"перевод"]) &&
        ([view isKindOfClass:UIControl.class] || [view isKindOfClass:UIImageView.class])) return YES;
    if ([view isKindOfClass:UIButton.class]) {
        UIButton *button = (UIButton *)view;
        NSString *title = [button titleForState:UIControlStateNormal] ?: @"";
        if ([title.lowercaseString containsString:@"translate"] ||
            [title.lowercaseString containsString:@"перевест"]) return YES;
    }
    return NO;
}

static void maskNative(UITableViewCell *cell, BOOL mask) {
    NSMapTable<UIView *, NSNumber *> *saved = objc_getAssociatedObject(cell, &nativeAlphaKey);
    if (!mask) {
        for (UIView *view in saved) {
            if (view.alpha == 0) view.alpha = [saved objectForKey:view].doubleValue;
            view.userInteractionEnabled = YES;
            view.accessibilityElementsHidden = NO;
        }
        if (saved) objc_setAssociatedObject(cell, &nativeAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    UIButton *custom = objc_getAssociatedObject(cell, &translationKey);
    NSMutableArray<UIView *> *targets = [NSMutableArray array];
    for (NSString *key in @[@"translateButton", @"translateNewLineButton", @"audioTranslateButton",
                            @"translateBtn", @"translateIcon", @"translationButton"]) {
        UIView *view = LTObject(cell, key);
        if ([view isKindOfClass:UIView.class] && [view isDescendantOfView:cell]) [targets addObject:view];
    }
    // Swift cells expose the native control under different property names and
    // sometimes only in the view tree. Scan bounded subviews as well.
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:cell];
    NSUInteger visited = 0;
    while (pending.count && visited++ < 220) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        if (looksLikeNativeTranslate(view, custom)) [targets addObject:view];
        for (UIView *child in view.subviews) [pending addObject:child];
    }
    for (UIView *view in targets) {
        if (view == custom || view == cell || ![view isDescendantOfView:cell]) continue;
        if (!saved) {
            saved = NSMapTable.weakToStrongObjectsMapTable;
            objc_setAssociatedObject(cell, &nativeAlphaKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (view.alpha > 0.01) [saved setObject:@(view.alpha) forKey:view];
        if (view.alpha != 0) view.alpha = 0;
        view.userInteractionEnabled = NO;
        view.accessibilityElementsHidden = YES;
    }
}

static void detachTranslation(UITableViewCell *cell) {
    if (!LTEnabled(@"comments.translate")) maskNative(cell, NO);
    setShortcut(cell, NO);
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    if (button.superview) [button removeFromSuperview];
    objc_setAssociatedObject(cell, &translatedStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL cellEditing(UIView *cell) {
    return [cell isKindOfClass:UITableViewCell.class] && ((UITableViewCell *)cell).isEditing;
}

static void updateTranslation(UITableViewCell *cell) {
    if (!LTEnabled(@"comments.translate") || cellEditing(cell)) { detachTranslation(cell); return; }
    // TikTok's native control is suppressed while this option is on, even when
    // no custom button can be placed on this cell.
    maskNative(cell, YES);
    BOOL bridge = LTCommentTranslationSource(cell).length > 0;
    if (!bridge) {
        detachTranslation(cell);
        return;
    }
    UIButton *button = objc_getAssociatedObject(cell, &translationKey);
    CGRect frame = translationFrame(cell, button);
    if (CGRectIsNull(frame)) {
        setShortcut(cell, NO);
        if (button.superview) [button removeFromSuperview];
        return;
    }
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
    static NSHashTable *cells;
    static NSMutableSet<NSString *> *hooked;
    if (!cells) cells = NSHashTable.weakObjectsHashTable;
    if (!hooked) hooked = [NSMutableSet set];
    Class swift = NSClassFromString(@"_TtC17TikTokCommentImpl23TTKCommentTableViewCell");
    Class collection = NSClassFromString(@"_TtC17TikTokCommentImpl28TTKCommentCollectionViewCell");
    BOOL installed = NO;
    NSMutableArray<Class> *types = [NSMutableArray array];
    for (Class type in @[cls ?: NSNull.class, swift ?: NSNull.class, collection ?: NSNull.class]) {
        if (![type isSubclassOfClass:UITableViewCell.class] && ![type isSubclassOfClass:UICollectionViewCell.class]) continue;
        if ([types containsObject:type]) continue;
        [types addObject:type];
    }
    for (Class type in types) {
        NSString *name = NSStringFromClass(type);
        if ([hooked containsObject:name]) { installed = YES; continue; }
        [hooked addObject:name];
        // Suppress TikTok's own translate flags on every concrete cell class,
        // including Swift subclasses that do not inherit the ObjC base cell.
        LTInstallTranslateButton(type, NSUserDefaults.standardUserDefaults, NO);
        LTInstallTranslateButton(type, NSUserDefaults.standardUserDefaults, YES);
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
