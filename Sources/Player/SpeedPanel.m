#import "../Runtime.h"
#import "SpeedPanel.h"

extern id LTActivePlayer(void);
extern UIViewController *LTActiveFeed(void);

// Keep TikTok's own row indexes and its persistent-speed footer intact.
@interface LTExtraSpeedFooter : UIView
@property(nonatomic, strong) UIView *original;
@property(nonatomic) BOOL originalScrolling;
@property(nonatomic) CGRect originalFrame;
@end
@implementation LTExtraSpeedFooter
@end

static id panelPlayer(id panel) {
    id model = LTObject(panel, @"model");
    id player = LTActivePlayer();
    UIViewController *feed = LTActiveFeed();
    if (!model || !feed.viewIfLoaded.window || LTObject(feed, @"currentAweme") != model ||
        LTObject(player, @"model") != model) return nil;
    return player;
}

static void selectTripleSpeed(id panel, UIButton *sender) {
    if (!LTEnabled(@"player.speed3x") || !LTChangeSpeed(panelPlayer(panel), 3.0)) {
        LTRecord(@"player.speed3xUnavailable", 1);
        return;
    }
    LTRecord(@"player.speed3x", 1);
    SEL toast = NSSelectorFromString(@"showSpeedToast:");
    Method show = LTMethod(object_getClass(panel), toast, "v24@0:8d16");
    if (show) ((void(*)(id,SEL,double))method_getImplementation(show))(panel, toast, 3.0);
    SEL close = NSSelectorFromString(@"closeButtonTapped:");
    Method action = LTMethod(object_getClass(panel), close, "v24@0:8@16");
    if (action) ((void(*)(id,SEL,id))method_getImplementation(action))(panel, close, sender);
}

static void updatePanel(UIViewController *panel) {
    UITableView *table = LTObject(panel, @"tableView");
    if (![table isKindOfClass:UITableView.class]) return;
    UIView *old = table.tableFooterView;
    LTExtraSpeedFooter *existing = [old isKindOfClass:LTExtraSpeedFooter.class] ? (LTExtraSpeedFooter *)old : nil;
    if (existing && LTEnabled(@"player.speed3x")) return;
    if (!LTEnabled(@"player.speed3x") || !panelPlayer(panel) || !LTNeedsTripleSpeed(LTObject(panel, @"choiceValues"))) {
        if (existing) {
            [existing.original removeFromSuperview];
            existing.original.frame = existing.originalFrame;
            table.tableFooterView = existing.original;
            table.scrollEnabled = existing.originalScrolling;
        }
        return;
    }
    if (existing || CGRectGetWidth(table.bounds) <= 0) return;
    CGRect frame = old ? old.frame : CGRectZero;
    CGFloat width = CGRectGetWidth(table.bounds);
    LTExtraSpeedFooter *footer = [[LTExtraSpeedFooter alloc] initWithFrame:CGRectMake(0, 0, width, 48 + frame.size.height)];
    footer.original = old;
    footer.originalFrame = frame;
    footer.originalScrolling = table.scrollEnabled;
    __weak UIViewController *weakPanel = panel;
    UIAction *choose = [UIAction actionWithHandler:^(UIAction *action) {
        selectTripleSpeed(weakPanel, action.sender);
    }];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:choose];
    button.frame = CGRectMake(0, 0, width, 48);
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    [button setTitle:LTTitle(@"3,0×", @"3.0×") forState:UIControlStateNormal];
    [footer addSubview:button];
    table.tableFooterView = footer;
    if (old) {
        old.frame = CGRectMake(frame.origin.x, 48, frame.size.width, frame.size.height);
        [footer addSubview:old];
    }
    table.scrollEnabled = YES;
    LTRecord(@"player.speed3xShown", 1);
}

// Long-press fast-forward shows side chevrons (AFDFastSpeedView). Keep the
// speedup itself, but never show the hint view.
static void hideFastSpeedView(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return;
    if (!view.hidden) view.hidden = YES;
    if (view.alpha != 0) view.alpha = 0;
}

static void installFastSpeedHint(void) {
    Class hint = NSClassFromString(@"AFDFastSpeedView");
    if ([hint isSubclassOfClass:UIView.class]) {
        SEL hide = @selector(setHidden:);
        Method method = LTMethod(hint, hide, "v20@0:8B16");
        LTRecord(@"player.fastSpeedHint", method ? 0 : -1);
        if (method) {
            void (*original)(id, SEL, BOOL) = (void *)method_getImplementation(method);
            class_replaceMethod(hint, hide, imp_implementationWithBlock(^(UIView *view, BOOL flag) {
                (void)flag;
                original(view, hide, YES);
                if (view.alpha != 0) view.alpha = 0;
            }), method_getTypeEncoding(method));
        }
        LTAfter(@"AFDFastSpeedView", @"layoutSubviews", ^(id view) { hideFastSpeedView(view); });
        LTAfter(@"AFDFastSpeedView", @"didMoveToWindow", ^(id view) {
            if (((UIView *)view).window) hideFastSpeedView(view);
        });
    }
    Class portrait = NSClassFromString(@"AWEDSpeedPortraitContainer");
    SEL refresh = NSSelectorFromString(@"updateFastSpeedView:");
    Method method = LTMethod(portrait, refresh, "v24@0:8d16");
    if (method) {
        void (*original)(id, SEL, double) = (void *)method_getImplementation(method);
        class_replaceMethod(portrait, refresh, imp_implementationWithBlock(^(id owner, double rate) {
            original(owner, refresh, rate);
            hideFastSpeedView(LTObject(owner, @"longPressFastSpeedView"));
        }), method_getTypeEncoding(method));
    }
}

void LTInstallSpeedPanel(void) {
    installFastSpeedHint();
    NSString *name = @"TTKFeedSpeedControlViewController";
    Class cls = NSClassFromString(name);
    BOOL available = LTMethod(cls, @selector(viewDidLayoutSubviews), "v16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"choiceValues"), "@16@0:8") &&
        LTMethod(cls, NSSelectorFromString(@"tableView"), "@16@0:8");
    LTRecord(@"player.speed3x", available ? 0 : -1);
    if (available) LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) { updatePanel(owner); });
}
