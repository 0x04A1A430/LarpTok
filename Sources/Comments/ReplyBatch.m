#import "../Runtime.h"
#import "Expand.h"

static __weak UIViewController *panel;

@interface LTReplyBatch : NSObject
@property(nonatomic, weak) UITableView *table;
@property(nonatomic, weak) UIViewController *page;
@property(nonatomic, copy) NSString *post, *account;
@property(nonatomic, strong) UIButton *stop;
@property(nonatomic, strong) NSIndexPath *anchor;
@property(nonatomic) CGFloat offset;
@property(nonatomic) NSInteger section, total, retries;
@property(nonatomic) NSUInteger missing;
@property(nonatomic) BOOL positioned;
@end

static LTReplyBatch *batch;

BOOL LTBatchRunning(id view) {
    return batch.table && [view isDescendantOfView:batch.table];
}

static NSString *accountID(void) {
    id account = LTObject(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
    return [account isKindOfClass:NSString.class] && [account length] && ![account isEqual:@"0"] ? account : nil;
}

static NSString *postID(id owner) {
    id item = LTObject(LTObject(owner, @"model"), @"itemID");
    return [item isKindOfClass:NSString.class] && [item length] && ![item isEqual:@"0"] ? item : nil;
}

static UIView *replyView(UIView *root, CGRect area) {
    if (root.hidden || root.alpha < 0.01) return nil;
    if ([root isKindOfClass:NSClassFromString(@"AWESubCommentFooterView")]) return root;
    for (UIView *child in root.subviews) {
        if (!CGRectIntersectsRect(area, child.frame)) continue;
        UIView *found = replyView(child, [root convertRect:area toView:child]);
        if (found) return found;
    }
    return nil;
}

@implementation LTReplyBatch
- (BOOL)active {
    UITableView *table = self.table;
    return self == batch && table.window.isKeyWindow && self.page == panel &&
        table == LTObject(self.page, @"listTableView") && [self.post isEqual:postID(self.page)] &&
        [self.account isEqual:accountID()] && !table.isTracking && !table.isDecelerating &&
        [table isDescendantOfView:LTTopController(table.window).viewIfLoaded] &&
        table.window.windowScene.activationState == UISceneActivationStateForegroundActive;
}

- (void)finish {
    if (self != batch) return;
    UITableView *table = self.table;
    [table.panGestureRecognizer removeTarget:self action:@selector(userScrolled:)];
    BOOL restore = self.active && self.anchor && self.anchor.section < table.numberOfSections &&
        self.anchor.row < [table numberOfRowsInSection:self.anchor.section];
    [self.stop removeFromSuperview];
    batch = nil;
    if (restore) {
        CGFloat y = CGRectGetMinY([table rectForRowAtIndexPath:self.anchor]) - self.offset;
        CGFloat end = table.contentSize.height - table.bounds.size.height + table.adjustedContentInset.bottom;
        table.contentOffset = CGPointMake(table.contentOffset.x, MAX(-table.adjustedContentInset.top, MIN(end, y)));
    }
}

- (void)userScrolled:(UIPanGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    self.anchor = nil;
    [self finish];
}

- (void)tick {
    UITableView *table = self.table;
    if (!self.active) { [self finish]; return; }
    NSInteger end = MIN(self.total, table.numberOfSections);
    if (self.section >= end) { [self finish]; return; }
    LTReplyResult result = LTReplyWaiting;
    CGRect rect = CGRectNull;
    for (int scanned = 0; scanned < LTReplyScanLimit && !table.hasUncommittedUpdates; ++scanned) {
        rect = [table rectForFooterInSection:self.section];
        if (CGRectIsNull(rect) || !LTReplySkipEmpty(rect.size.height, self.retries, self.positioned)) break;
        if (++self.section >= end) { [self finish]; return; }
        if (scanned + 1 == LTReplyScanLimit) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 16 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                [self tick];
            });
            return;
        }
        rect = CGRectNull;
    }
    if (!CGRectIsNull(rect)) {
        if (rect.size.height > 1 && (!self.positioned || !CGRectIntersectsRect(table.bounds, rect))) {
            self.positioned = YES;
            [table scrollRectToVisible:CGRectInset(rect, 0, -6) animated:NO];
        } else {
            UIView *footer = rect.size.height > 1 ? replyView(table, rect) : nil;
            if (footer) {
                self.missing = 0;
                result = LTStepReply(footer);
            } else {
                result = LTReplyMissingFooter(&_missing);
            }
        }
    }
    NSString *status = result == LTReplyLimited ? LTTitle(@"Ожидание · Стоп", @"Waiting · Stop") : LTTitle(@"Стоп", @"Stop");
    [self.stop setTitle:[NSString stringWithFormat:@"%@ · %ld/%ld", status, (long)self.section + 1,
                         (long)self.total] forState:UIControlStateNormal];
    NSUInteger retries = self.retries;
    BOOL advance = LTReplyAdvance(result, &retries);
    self.retries = retries;
    if (advance) {
        self.section++;
        self.positioned = NO;
        self.missing = 0;
    }
    NSTimeInterval delay = result == LTReplyLimited ? 1 : result == LTReplySent ? 0.6 : 0.2;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self tick];
    });
}

- (void)begin {
    if (!self.active) { [self finish]; return; }
    UITableView *table = self.table;
    self.total = table.numberOfSections;
    [table.panGestureRecognizer addTarget:self action:@selector(userScrolled:)];
    self.anchor = table.indexPathsForVisibleRows.firstObject;
    if (self.anchor) self.offset = CGRectGetMinY([table rectForRowAtIndexPath:self.anchor]) - table.contentOffset.y;
    UIButton *stop = [UIButton buttonWithType:UIButtonTypeSystem];
    self.stop = stop;
    stop.configuration = UIButtonConfiguration.filledButtonConfiguration;
    stop.accessibilityLabel = LTTitle(@"Остановить загрузку ответов", @"Stop loading replies");
    [stop addTarget:self action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    stop.translatesAutoresizingMaskIntoConstraints = NO;
    [table.superview addSubview:stop];
    [NSLayoutConstraint activateConstraints:@[
        [stop.centerXAnchor constraintEqualToAnchor:table.frameLayoutGuide.centerXAnchor],
        [stop.topAnchor constraintEqualToAnchor:table.frameLayoutGuide.topAnchor constant:4],
        [stop.heightAnchor constraintGreaterThanOrEqualToConstant:40]
    ]];
    [self tick];
}
@end

void LTInstallReplyBatch(void) {
    LTAfter(@"TTKCommentPanelViewController", @"viewDidLayoutSubviews", ^(UIViewController *owner) {
        if (owner.viewIfLoaded.window) panel = owner;
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTExpandLoadedReplies" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            UIViewController *menu = LTTopController(nil);
            if (!menu.presentingViewController || [menu isKindOfClass:UIAlertController.class]) return;
            UITableView *table = LTObject(panel, @"listTableView");
            NSString *post = postID(panel), *account = accountID();
            BOOL ready = [table isKindOfClass:UITableView.class] && table.window == menu.viewIfLoaded.window &&
                table.window.isKeyWindow && table.numberOfSections && post && account;
            NSString *message = ready ? LTTitle(@"Список прокрутится автоматически. Проведите по нему, чтобы остановить.",
                @"The list will scroll automatically. Swipe to stop.") :
                LTTitle(@"Откройте меню двумя пальцами поверх загруженных комментариев после входа в аккаунт.",
                        @"Sign in and open the menu with two fingers over loaded comments.");
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:LTTitle(@"Развернуть ответы", @"Expand replies")
                message:message preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
            if (ready) {
                LTReplyBatch *run = [LTReplyBatch new];
                run.table = table;
                run.page = panel;
                run.account = account;
                run.post = post;
                [alert addAction:[UIAlertAction actionWithTitle:LTTitle(@"Начать", @"Start")
                    style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                        [menu.presentingViewController dismissViewControllerAnimated:YES completion:^{
                            [batch finish];
                            batch = run;
                            [run begin];
                        }];
                    }]];
            }
            [menu presentViewController:alert animated:YES completion:nil];
        }];
}
