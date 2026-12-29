#import "Runtime.h"

extern void LTPresentMenu(UIWindow *window);
extern void LTInstallFeed(void);
extern void LTInstallAppLock(void);
extern void LTInstallProfileLocks(void);
extern void LTInstallGlass(void);
extern void LTInstallGlassAreas(void);
extern void LTInstallElements(void);
extern void LTInstallFeedNotices(void);
extern void LTInstallConfirmations(void);
extern void LTInstallRefresh(void);
extern void LTInstallExpand(void);
extern void LTInstallPlayer(void);
extern void LTInstallPhotoPosition(void);
extern void LTInstallPost(void);
extern void LTInstallDraftExport(void);
extern void LTInstallPublishQuality(void);
extern void LTInstallExternalLinks(void);
extern void LTInstallRing(void);
extern void LTInstallReadAll(void);
extern void LTInstallFolders(void);
extern void LTInstallChatMedia(void);
extern void LTInstallBatches(void);
extern void LTInstallLimit(void);
extern void LTInstallProfile(void);
extern void LTInstallVisitSettings(void);
extern void LTInstallFollowSearch(void);
extern void LTInstallComments(void);
extern void LTInstallStories(void);
extern void LTInstallDisplay(void);
extern void LTInstallUpdates(void);
extern void LTInstallStreak(void);
extern void LTInstallChatOptions(void);
extern void LTInstallChatLocks(void);
extern void LTInstallReceipts(void);
extern void LTInstallVoiceEditor(void);
extern void LTInstallLayouts(void);
extern void LTInstallFont(void);
extern void LTInstallKeyboard(void);
extern void LTInstallSearchHistory(void);

@interface LarpTokMenuTrigger : UILongPressGestureRecognizer <UIGestureRecognizerDelegate>
@end

@implementation LarpTokMenuTrigger
- (void)openMenu {
    if (self.state == UIGestureRecognizerStateBegan && self.view.window) {
        LTPresentMenu(self.view.window);
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static void LTAttach(UIWindow *window) {
    if (window.windowLevel != UIWindowLevelNormal || !window.rootViewController) return;
    for (UIGestureRecognizer *gesture in window.gestureRecognizers) {
        if ([gesture isKindOfClass:LarpTokMenuTrigger.class]) return;
    }
    LarpTokMenuTrigger *trigger = [[LarpTokMenuTrigger alloc] initWithTarget:nil action:nil];
    [trigger addTarget:trigger action:@selector(openMenu)];
    trigger.minimumPressDuration = 0.65;
    trigger.numberOfTouchesRequired = 2;
    trigger.cancelsTouchesInView = NO;
    trigger.delegate = trigger;
    [window addGestureRecognizer:trigger];
}

__attribute__((constructor))
static void LTStart(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LTInstallAppLock();
        LTInstallFeed();
        LTInstallUpdates();
        if ([[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] isEqual:@"48.3.0"]) {
            LTInstallGlass();
            LTInstallGlassAreas();
            LTInstallElements();
            LTInstallFeedNotices();
            LTInstallConfirmations();
            LTInstallRefresh();
            LTInstallExpand();
            LTInstallPlayer();
            LTInstallPhotoPosition();
            LTInstallPost();
            LTInstallDraftExport();
            LTInstallPublishQuality();
            LTInstallExternalLinks();
            LTInstallRing();
            LTInstallLimit();
            LTInstallProfile();
            LTInstallVisitSettings();
            LTInstallFollowSearch();
            LTInstallProfileLocks();
            LTInstallComments();
            LTInstallStories();
            LTInstallDisplay();
            LTInstallStreak();
            LTInstallChatOptions();
            LTInstallChatLocks();
            LTInstallReceipts();
            LTInstallVoiceEditor();
            LTInstallReadAll();
            LTInstallFolders();
            LTInstallChatMedia();
            LTInstallBatches();
            LTInstallLayouts();
            LTInstallFont();
            LTInstallKeyboard();
            LTInstallSearchHistory();
            LTAfter(@"TTKSettingsViewController", @"viewDidLoad", ^(id owner) {
                UIViewController *page = owner;
                __weak UIViewController *weakPage = page;
                UIAction *open = [UIAction actionWithTitle:@"LarpTok" image:nil identifier:nil handler:^(UIAction *action) {
                    if (weakPage.viewIfLoaded.window) LTPresentMenu(weakPage.view.window);
                }];
                UIBarButtonItem *button = [[UIBarButtonItem alloc] initWithPrimaryAction:open];
                NSArray *existing = page.navigationItem.rightBarButtonItems ?: @[];
                page.navigationItem.rightBarButtonItems = [existing arrayByAddingObject:button];
            });
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeKeyNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                LTAttach(note.object);
            }];
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) LTAttach(window);
            }
        }
        id<UIApplicationDelegate> delegate = UIApplication.sharedApplication.delegate;
        if ([delegate respondsToSelector:@selector(window)] && delegate.window.isKeyWindow) {
            LTAttach(delegate.window);
        }
    });
}
