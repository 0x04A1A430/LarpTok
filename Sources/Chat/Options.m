#import "../Runtime.h"
#import "../Runtime/Visibility.h"
#import "Activity.h"
#import "Emoji.h"
#import "../Feed/Author.h"

static char recallKey;
static BOOL showRecalled;

static id chatPeer(id owner) {
    id conversation = LTObject(owner, @"conversation") ?: LTObject(owner, @"chatModel");
    for (NSString *key in @[@"peerUser", @"otherUser", @"user", @"sender", @"contact"])
        if (LTObject(conversation, key)) return LTObject(conversation, key);
    for (NSString *key in @[@"peerUser", @"otherUser", @"user", @"contact"])
        if (LTObject(owner, key)) return LTObject(owner, key);
    return nil;
}

static void rewriteChatIdentity(id owner) {
    if (!NSThread.isMainThread || !LTEnabled(@"display.handle")) return;
    UIViewController *page = [owner isKindOfClass:UIViewController.class] ? owner : nil;
    id peer = chatPeer(owner);
    NSString *handle = LTAuthorHandle(peer);
    if (!handle.length || !page) return;
    NSString *title = [@"@" stringByAppendingString:handle];
    UINavigationItem *item = page.navigationItem;
    if (item.title.length && ![item.title isEqual:title]) item.title = title;
    UINavigationBar *bar = page.navigationController.navigationBar;
    if (!bar) return;
    NSMutableArray<UIView *> *pending = bar.subviews.mutableCopy;
    while (pending.count) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        if ([view isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)view;
            NSString *old = LTObject(peer, @"displayName") ?: LTObject(peer, @"nickname");
            if ([label.text isKindOfClass:NSString.class] &&
                ((old.length && [label.text isEqual:old]) || [label.text hasPrefix:@"@"] || label == bar.topItem.titleView))
                label.text = title;
        }
        [pending addObjectsFromArray:view.subviews];
    }
}

static void installChatIdentity(void) {
    for (NSString *name in @[@"AWEIMChatRoomViewController", @"AWEIMChatRoomV2ViewController",
                             @"AWEIMChatRoomBaseViewController", @"AWEIMChatRoomDMMediaDetailCellController"]) {
        LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) { rewriteChatIdentity(owner); });
        LTAfter(name, @"viewWillAppear:", ^(id owner) { rewriteChatIdentity(owner); });
    }
}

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
    installChatIdentity();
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
        @"chat.voice": @"isVoiceMessageEntranceEnabled"
    };
    for (NSString *key in options) {
        BOOL installed = LTOverrideFlag(config, options[key], key, YES, prefs);
        LTRecord(key, installed ? 0 : -1);
    }
}
