#import "../Runtime.h"
#import "../Runtime/Visibility.h"
#import "Activity.h"
#import "Emoji.h"

static char recallKey;
static BOOL showRecalled;

static void markRecalled(UIView *cell, BOOL reuse) {
    UIImageView *badge = objc_getAssociatedObject(cell, &recallKey);
    if (reuse || !showRecalled || !LTFlag(LTObject(cell, @"message"), @"recalled") ||
        cell.bounds.size.width < 100 || cell.bounds.size.height < 22) {
        badge.hidden = YES;
        return;
    }
    if (!badge) {
        UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:12];
        badge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"trash" withConfiguration:size]];
        badge.contentMode = UIViewContentModeCenter;
        badge.backgroundColor = UIColor.secondarySystemBackgroundColor;
        badge.tintColor = UIColor.secondaryLabelColor;
        badge.layer.cornerRadius = 10;
        badge.clipsToBounds = YES;
        badge.isAccessibilityElement = YES;
        objc_setAssociatedObject(cell, &recallKey, badge, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell addSubview:badge];
    }
    badge.accessibilityLabel = LTTitle(@"Отозвано", @"Recalled");
    CGRect bounds = cell.bounds;
    CGFloat x = CGRectGetMaxX(bounds) - 24, y = CGRectGetMidY(bounds) - 10;
    UIView *bubble = LTObject(cell, @"gestureBubbleView") ?: LTObject(cell, @"mainContentView");
    if ([bubble isKindOfClass:UIView.class] && [bubble isDescendantOfView:cell] && !CGRectIsEmpty(bubble.bounds)) {
        CGRect rect = [bubble convertRect:bubble.bounds toView:cell];
        if (CGRectGetMaxX(rect) + 24 <= CGRectGetMaxX(bounds)) x = CGRectGetMaxX(rect) + 4;
        else if (CGRectGetMinX(rect) - 24 >= CGRectGetMinX(bounds)) x = CGRectGetMinX(rect) - 24;
        y = MIN(CGRectGetMaxY(bounds) - 20, MAX(CGRectGetMinY(bounds), CGRectGetMidY(rect) - 10));
    }
    badge.frame = CGRectMake(round(x), round(y), 20, 20);
    badge.hidden = NO;
    if (cell.subviews.lastObject != badge) [cell bringSubviewToFront:badge];
}

void LTInstallChatOptions(void) {
    NSString *cell = @"AWEIMMessageBaseCellView";
    showRecalled = LTEnabled(@"chat.recalled");
    NSHashTable<UIView *> *attached = [NSHashTable weakObjectsHashTable];
    LTAfter(cell, @"didMoveToWindow", ^(UIView *view) {
        if (view.window) {
            [attached addObject:view];
            markRecalled(view, NO);
        } else {
            [attached removeObject:view];
        }
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (![note.object isEqual:@"chat.recalled"]) return;
            showRecalled = LTEnabled(@"chat.recalled");
            for (UIView *view in attached.allObjects) {
                if (view.window) markRecalled(view, NO);
            }
        }];
    LTAfter(cell, @"layoutSubviews", ^(id view) { markRecalled(view, NO); });
    LTAfter(cell, @"prepareForReuse", ^(id view) { markRecalled(view, YES); });
    Class config = NSClassFromString(@"AWEIMConfigManager");
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    Class emoji = NSClassFromString(@"AWEIMCoreMessageUtil");
    BOOL traits = LTInstallEmojiTraits(emoji, prefs);
    BOOL layout = LTInstallEmojiLayout(emoji, NSClassFromString(@"AWEIMMessageUI"), prefs);
    LTRecord(@"chat.emojiLayout", layout ? 0 : -1);
    LTRecord(@"chat.emojiTraits", traits ? 0 : -1);
    BOOL typing = LTOverrideFlag(config, @"enableReportTypingIndicator", @"chat.noTyping", NO, prefs);
    LTRecord(@"chat.noTyping", typing ? 0 : -1);
    BOOL dates = LTInstallActivityLabelsForClass(NSClassFromString(@"AWEIMActivityStatusModel"), prefs);
    LTRecord(@"chat.fullLastSeen", dates ? 0 : -1);
    NSDictionary *options = @{
        @"chat.pin": @"enableSingleChatPinTop",
        @"chat.voice": @"isVoiceMessageEntranceEnabled",
        @"chat.showStreak": @"enableStreak"
    };
    for (NSString *key in options) {
        BOOL installed = LTOverrideFlag(config, options[key], key, YES, prefs);
        LTRecord(key, installed ? 0 : -1);
    }
}
