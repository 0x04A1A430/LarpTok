#import "Runtime.h"
#import "Runtime/Host.h"
#import "Runtime/Launch.h"

extern void LTPresentMenu(UIWindow *window);
extern void LTInstallAccountRow(void);
extern void LTInstallDeveloperMenu(void);
extern void LTInstallDiagnostics(void);
extern void LTInstallFeed(void);
extern void LTInstallAppLock(void);
extern void LTInstallProfileLocks(void);
extern void LTInstallGlass(void);
extern void LTInstallGlassAreas(void);
extern void LTInstallElements(void);
extern void LTInstallCaptionLabels(void);
extern void LTInstallTako(void);
extern void LTInstallTopTabs(void);
extern void LTInstallInboxDot(void);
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
extern void LTInstallLimit(void);
extern void LTInstallProfile(void);
extern void LTInstallVisitSettings(void);
extern void LTInstallFollowSearch(void);
extern void LTInstallComments(void);
extern void LTInstallStories(void);
extern void LTInstallDisplay(void);
extern void LTInstallUpdates(void);
extern void LTInstallShortLinkPasteboard(void);
extern void LTInstallStreak(void);
extern void LTInstallChatOptions(void);
extern void LTInstallChatLocks(void);
extern void LTInstallReceipts(void);
extern void LTInstallVoiceEditor(void);
extern void LTInstallLayouts(void);
extern void LTInstallAccent(void);
extern void LTInstallFont(void);
extern void LTInstallSearchHistory(void);
extern void LTInstallRegion(void);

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

typedef enum {
    BootPlayer,
    BootGlass,
    BootElements,
    BootPost,
    BootRing,
    BootAccent,
    BootFont,
    BootSearchHistory,
    BootProfile,
    BootVisitSettings,
    BootConfirmations,
    BootRefresh,
    BootChatOptions,
    BootExpand,
    BootDisplay,
    BootFeedNotices,
    BootGlassAreas,
    BootLayouts,
    BootComments,
    BootPhotoPosition,
    BootReadAll,
    BootFolders,
    BootChatMedia,
    BootFollowSearch,
    BootStreak,
    BootVoiceEditor,
    BootDraftExport,
    BootPublishQuality,
    BootExternalLinks,
    BootCount
} BootModule;
_Static_assert(BootCount <= 64, "launch mask capacity");

static LTLaunch launch;
static BOOL inboxReady, commentsReady;

static void startModule(BootModule module) {
    // Claim before calling UIKit, which may synchronously trigger another request.
    if (!LTClaim(&launch, module)) return;
    NSString *milestone;
    switch (module) {
        case BootPlayer: LTInstallPlayer(); milestone = @"startup.Player"; break;
        case BootGlass: LTInstallGlass(); milestone = @"startup.Glass"; break;
        case BootElements: LTInstallElements(); milestone = @"startup.Elements"; break;
        case BootPost: LTInstallPost(); milestone = @"startup.Post"; break;
        case BootRing: LTInstallRing(); milestone = @"startup.Ring"; break;
        case BootAccent: LTInstallAccent(); milestone = @"startup.Accent"; break;
        case BootFont: LTInstallFont(); milestone = @"startup.Font"; break;
        case BootSearchHistory: LTInstallSearchHistory(); milestone = @"startup.SearchHistory"; break;
        case BootProfile: LTInstallProfile(); milestone = @"startup.Profile"; break;
        case BootVisitSettings: LTInstallVisitSettings(); milestone = @"startup.VisitSettings"; break;
        case BootConfirmations: LTInstallConfirmations(); milestone = @"startup.Confirmations"; break;
        case BootRefresh: LTInstallRefresh(); milestone = @"startup.Refresh"; break;
        case BootChatOptions: LTInstallChatOptions(); milestone = @"startup.ChatOptions"; break;
        case BootExpand: LTInstallExpand(); milestone = @"startup.Expand"; break;
        case BootDisplay: LTInstallDisplay(); milestone = @"startup.Display"; break;
        case BootFeedNotices: LTInstallFeedNotices(); milestone = @"startup.FeedNotices"; break;
        case BootGlassAreas: LTInstallGlassAreas(); milestone = @"startup.GlassAreas"; break;
        case BootLayouts: LTInstallLayouts(); milestone = @"startup.Layouts"; break;
        case BootComments: LTInstallComments(); milestone = @"startup.Comments"; break;
        case BootPhotoPosition: LTInstallPhotoPosition(); milestone = @"startup.PhotoPosition"; break;
        case BootReadAll: LTInstallReadAll(); milestone = @"startup.ReadAll"; break;
        case BootFolders: LTInstallFolders(); milestone = @"startup.Folders"; break;
        case BootChatMedia: LTInstallChatMedia(); milestone = @"startup.ChatMedia"; break;
        case BootFollowSearch: LTInstallFollowSearch(); milestone = @"startup.FollowSearch"; break;
        case BootStreak: LTInstallStreak(); milestone = @"startup.Streak"; break;
        case BootVoiceEditor: LTInstallVoiceEditor(); milestone = @"startup.VoiceEditor"; break;
        case BootDraftExport: LTInstallDraftExport(); milestone = @"startup.DraftExport"; break;
        case BootPublishQuality: LTInstallPublishQuality(); milestone = @"startup.PublishQuality"; break;
        case BootExternalLinks: LTInstallExternalLinks(); milestone = @"startup.ExternalLinks"; break;
        case BootCount: return;
    }
    LTRecord(milestone, 1);
}

static BOOL appActive(void) {
    return UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
}

static void scheduleNext(void) {
    if (!appActive()) return;
    // Drain pending modules on the next main-queue turn. Do not depend on
    // an extra armed flag or a delayed block that can be missed during launch.
    dispatch_async(dispatch_get_main_queue(), ^{
        for (int i = 0; i < 64; i++) {
            int next = LTNext(&launch, appActive());
            if (next < 0) return;
            startModule((BootModule)next);
        }
    });
}

static void updateOptions(NSString *changed) {
    static NSDictionary<NSNumber *, NSArray<NSString *> *> *groups;
    if (!groups) groups = @{
        @(BootConfirmations): @[@"confirm.call", @"confirm.commentDislike", @"confirm.commentLike",
            @"confirm.favorite", @"confirm.follow", @"confirm.like",
            @"confirm.quick", @"confirm.repost", @"confirm.send",
            @"story.confirm"],
        @(BootRefresh): @[@"confirm.refreshFeed", @"confirm.refreshHome", @"confirm.refreshInbox"],
        @(BootChatOptions): @[@"chat.noTyping", @"chat.pin", @"chat.voice",
            @"chat.fullLastSeen", @"chat.recalled", @"chat.smallEmoji"],
        @(BootExpand): @[@"comments.expand", @"comments.expandAll", @"chat.smallEmoji"],
        @(BootDisplay): @[@"display.following", @"display.handle",
            @"display.likes", @"display.region", @"display.timestamp"],
        @(BootFeedNotices): @[@"hide.feedWarnings", @"hide.sensitiveNotice", @"hide.stuntNotice"],
        @(BootGlassAreas): @[@"glass.overrideAreas"],
        @(BootLayouts): @[@"tabs.defer", @"tabs.scale"],
        @(BootComments): @[@"comments.copy", @"comments.flags",
            @"comments.hideEmoji", @"comments.keepVideo", @"comments.longInput",
            @"comments.multi", @"comments.photo", @"comments.photoInput",
            @"comments.replyPost", @"comments.replyStory",
            @"comments.stickerInput", @"comments.tooltip", @"comments.translate",
            @"comments.transparent", @"comments.typography", @"comments.voice"],
        @(BootPhotoPosition): @[@"display.photoPosition"],
        @(BootReadAll): @[@"chat.readAll"],
        @(BootFolders): @[@"chat.folders"],
        @(BootChatMedia): @[@"chat.saveMedia"],
        @(BootFollowSearch): @[@"profile.followSearch"],
        @(BootStreak): @[@"chat.streak", @"chat.showStreak", @"chat.streakReminder", @"chat.streakAuto"],
        @(BootVoiceEditor): @[@"chat.voiceFile", @"comments.voiceFile"],
        @(BootDraftExport): @[@"media.draftSource"],
        @(BootPublishQuality): @[@"media.hdPublish", @"media.repostText"],
        @(BootExternalLinks): @[@"media.externalBrowser"],
    };
    for (NSNumber *number in groups) {
        BootModule module = (BootModule)number.unsignedIntValue;
        NSArray *keys = groups[number];
        if (changed && ![keys containsObject:changed]) continue;
        if ((module == BootFolders || module == BootReadAll) && !inboxReady) continue;
        if (module == BootComments && !commentsReady && !changed) continue;
        BOOL wanted = NO;
        for (NSString *key in keys) {
            if (LTEnabled(key)) { wanted = YES; break; }
        }
        // Register these callbacks before the first post, media viewer or user interaction.
        // A direct option change or reapply must install the module immediately.
        if (wanted && (changed || module == BootConfirmations || module == BootRefresh ||
                       (module == BootChatOptions && LTEnabled(@"chat.noTyping")) ||
                       module == BootDisplay || module == BootChatMedia || (module == BootComments && changed) ||
                       (module == BootStreak && LTEnabled(@"chat.streakAuto")))) {
            startModule(module);
        } else {
            LTRequest(&launch, module, wanted);
        }
    }
}

// Only attach to known screens. Fall back to the paced queue if a class is missing.
static BOOL onLoad(NSString *name, dispatch_block_t prepare) {
    Class cls = NSClassFromString(name);
    if (![cls isSubclassOfClass:UIViewController.class] || !LTMethod(cls, @selector(loadView), "v16@0:8")) return NO;
    LTAfter(name, @"loadView", ^(id owner) {
        // prepare blocks are idempotent (ready flags); never drop one off-main.
        if (NSThread.isMainThread) prepare();
        else dispatch_async(dispatch_get_main_queue(), prepare);
    });
    return YES;
}

// Coalesce bursts of option changes into one layout pass per window.
static void layoutAllWindowsSoon(void) {
    static BOOL pending;
    if (pending) return;
    pending = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        pending = NO;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                UIView *root = window.rootViewController.viewIfLoaded;
                [root setNeedsLayout];
                [root layoutIfNeeded];
            }
        }
    });
}

static void planLaunch(void) {
    for (unsigned module = BootPlayer; module <= BootSearchHistory; module++) LTRequest(&launch, module, true);
    inboxReady = !onLoad(@"TTKInboxWidgetViewController", ^{
        if (inboxReady) return;
        inboxReady = YES;
        if (LTEnabled(@"chat.folders")) startModule(BootFolders);
        if (LTEnabled(@"chat.readAll")) startModule(BootReadAll);
    });
    dispatch_block_t prepareComments = ^{
        if (commentsReady) return;
        commentsReady = YES;
        updateOptions(nil);
        if (launch.pending & (UINT64_C(1) << BootComments)) startModule(BootComments);
        scheduleNext();
    };
    BOOL panel = onLoad(@"TTKCommentPanelViewController", prepareComments);
    BOOL container = onLoad(@"TTKCommentAdaptiveContainerViewController", prepareComments);
    commentsReady = !panel || !container;
    for (NSString *name in @[@"TTKProfileHomeViewController", @"TTKProfileOtherViewController",
                             @"TIKTOKProfileEditMainViewController"]) {
        if (!onLoad(name, ^{ startModule(BootProfile); })) LTRequest(&launch, BootProfile, true);
    }
    if (!onLoad(@"TTKProfileViewsViewController", ^{ startModule(BootVisitSettings); }))
        LTRequest(&launch, BootVisitSettings, true);
    updateOptions(nil);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSString *event in @[@"LTOptionChanged", @"LarpTokGlassChanged", @"LTPrepareRoute",
                              UIApplicationDidBecomeActiveNotification]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.name isEqual:@"LTPrepareRoute"]) {
                NSArray *keys = note.object;
                if (![keys isKindOfClass:NSArray.class]) return;
                if ([keys containsObject:@"elements.visitSettings"]) startModule(BootVisitSettings);
                if ([keys containsObject:@"feed.profile"]) startModule(BootProfile);
                if ([keys containsObject:@"elements.voiceEditor"]) startModule(BootVoiceEditor);
                if ([keys containsObject:@"elements.streakHub"]) startModule(BootStreak);
                if ([keys containsObject:@"elements.expandLoaded"]) startModule(BootExpand);
                if ([keys containsObject:@"feed.post"] || [keys containsObject:@"elements.menuEditor"])
                    startModule(BootPost);
            } else if ([note.name isEqual:@"LTOptionChanged"]) {
                updateOptions(note.object);
            } else if ([note.name isEqual:@"LarpTokGlassChanged"]) {
                updateOptions(@"glass.overrideAreas");
            }
            scheduleNext();
            if ([note.name isEqual:@"LTOptionChanged"] || [note.name isEqual:@"LarpTokGlassChanged"])
                layoutAllWindowsSoon();
        }];
    }
    scheduleNext();
}

extern void LTStartVault(void);

static void LTLaunchModAuthorized(void) {
    LTInstallDiagnostics();
    LTInstallShortLinkPasteboard();
    LTInstallAppLock();
    LTInstallFeed();
    LTInstallUpdates();
    LTInstallDeveloperMenu();
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        @"larptok.display.post": @YES, @"larptok.chat.saveMedia": @YES, @"larptok.display.handle": @YES,
        @"larptok.tabs.inboxDot": @YES, @"larptok.hide.userSuggestions": @YES,
        @"larptok.hide.interestFeedback": @YES,
        @"larptok.display.timestamp": @YES, @"larptok.comments.photo": @YES,
        @"larptok.media.clipboard": @YES
    }];
    LTInstallRegion();
    LTInstallTako();
    LTInstallCaptionLabels();
    LTInstallTopTabs();
    LTInstallInboxDot();
    LTInstallLimit();
    LTInstallProfileLocks();
    LTInstallStories();
    LTInstallChatLocks();
    LTInstallReceipts();
    LTInstallAccountRow();
    planLaunch();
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
}

static void LTBootWhenActive(void) {
    static BOOL started, waiting;
    static id activationToken;
    if (started || waiting) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        waiting = YES;
        activationToken = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                waiting = NO;
                if (activationToken) {
                    [NSNotificationCenter.defaultCenter removeObserver:activationToken];
                    activationToken = nil;
                }
                LTBootWhenActive();
            }];
        return;
    }
    started = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 600 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        LTLaunchModAuthorized();
        for (int i = 0; i < 3; i++) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (1 + i) * 1000 * NSEC_PER_MSEC),
                dispatch_get_main_queue(), ^{
                for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                    if (![scene isKindOfClass:UIWindowScene.class]) continue;
                    for (UIWindow *window in ((UIWindowScene *)scene).windows) LTAttach(window);
                }
            });
        }
    });
}

__attribute__((constructor))
static void LTStart(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSBundle *bundle = NSBundle.mainBundle;
        if (!LTIsTikTokHost(bundle.bundlePath, bundle.infoDictionary)) return;
        LTBootWhenActive();
        LTStartVault();
    });
}
