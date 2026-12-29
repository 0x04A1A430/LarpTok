#import "../Runtime.h"

#import "Menu.h"
#import "Embed.h"
#import "SoundBlock.h"
#import "PostContext.h"
#import "../Feed/UploadDate.h"
extern void LTInstallSharePanel(void);
extern void LTInstallEmbedLinks(void);
extern void LTAddMediaActions(LTCommands *commands, NSMutableDictionary *titles, UIViewController *presenter, id post,
                              NSMutableDictionary *variants);

static NSString *textValue(id model, NSString *field) {
    id value = LTObject(model, field);
    if ([value isKindOfClass:NSString.class] && [value length]) return value;
    return [value isKindOfClass:NSNumber.class] ? [value stringValue] : nil;
}

static NSString *linkValue(id model) {
    NSString *url = textValue(model, @"shareURL") ?: textValue(LTObject(model, @"shareInfo"), @"shareUrl");
    NSURL *link = url ? [NSURL URLWithString:url] : nil;
    return [link.scheme.lowercaseString isEqual:@"https"] && link.host.length ? url : nil;
}

static void copyAction(LTCommands *commands, NSString *key, NSString *value) {
    if (value.length) commands[key] = ^{ UIPasteboard.generalPasteboard.string = value; };
}

static void sheetSource(UIPopoverPresentationController *popover, UIView *view) {
    popover.sourceView = view;
    popover.sourceRect = CGRectMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds), 1, 1);
    popover.permittedArrowDirections = 0;
}

static void presentSheet(UIViewController *presenter, UIAlertController *sheet) {
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close")
        style:UIAlertActionStyleCancel handler:nil]];
    sheetSource(sheet.popoverPresentationController, presenter.view);
    [presenter presentViewController:sheet animated:YES completion:nil];
}

static void addItems(UIAlertController *sheet, NSArray *keys, LTCommands *commands, NSDictionary *titles) {
    for (NSString *key in keys) {
        LTPostCommand command = commands[key];
        [sheet addAction:[UIAlertAction actionWithTitle:titles[key] ?: LTMenuTitle(key)
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { command(); }]];
    }
}

static LTCommands *buildActions(UIViewController *presenter, id post, NSMutableDictionary *titles,
                                NSMutableDictionary *variants) {
    BOOL en = [[NSUserDefaults.standardUserDefaults stringForKey:@"larptok.selected_language"] isEqual:@"en"];
    id author = LTObject(post, @"author"), music = LTObject(post, @"music");
    id stats = LTObject(post, @"statistics");
    NSString *videoURL = linkValue(post);
    NSString *caption = textValue(post, @"descriptionString");
    NSString *track = LTSoundID(LTObject(music, @"musicID"));
    NSMutableArray *details = [NSMutableArray array];
    NSString *name = textValue(author, @"nickname");
    if (name) [details addObject:name];
    NSString *posted = LTUploadLabel(LTUploadDate(LTObject(post, @"createTime")), NO);
    if (posted.length) [details addObject:posted];
    for (NSArray *pair in @[@[@"playCount", en ? @"Views" : @"Просмотры"],
                             @[@"diggCount", en ? @"Likes" : @"Лайки"],
                             @[@"commentCount", en ? @"Comments" : @"Комментарии"],
                             @[@"shareCount", en ? @"Shares" : @"Поделились"],
                             @[@"favoriteCount", en ? @"Favorites" : @"В избранном"]]) {
        NSString *count = textValue(stats, pair[0]);
        if (count) [details addObject:[NSString stringWithFormat:@"%@ · %@", pair[1], count]];
    }
    NSString *title = textValue(music, @"musicName");
    if (title) [details addObject:[@"♫ " stringByAppendingString:title]];
    LTCommands *commands = [NSMutableDictionary dictionary];
    if (post) LTAddMediaActions(commands, titles, presenter, post, variants);
    copyAction(commands, @"hideCaption", caption);
    NSDictionary *embed = LTEnabled(@"media.embedLinks") ? LTPlayerItem(videoURL, textValue(post, @"itemID")) : nil;
    if (embed) {
        titles[@"hideLink"] = LTTitle(@"Скопировать ссылку на плеер", @"Copy player link");
        commands[@"hideLink"] = ^{
            if (LTEnabled(@"media.embedLinks")) {
                UIPasteboard.generalPasteboard.items = @[embed];
                LTRecord(@"media.embedCopied", 1);
            } else UIPasteboard.generalPasteboard.string = videoURL;
        };
    } else copyAction(commands, @"hideLink", videoURL);
    copyAction(commands, @"hideMusic", linkValue(music));
    copyAction(commands, @"hideTrack", track);
    copyAction(commands, @"hideBio", textValue(author, @"signature"));
    NSString *reason = LTRecommendation(post);
    if (reason.length) commands[@"hideReason"] = ^{
        UIAlertController *info = [UIAlertController alertControllerWithTitle:LTMenuTitle(@"hideReason")
            message:reason preferredStyle:UIAlertControllerStyleAlert];
        presentSheet(presenter, info);
    };
    if (details.count) commands[@"hideInfo"] = ^{
        NSString *summary = [details componentsJoinedByString:@"\n"];
        UIAlertController *info = [UIAlertController alertControllerWithTitle:LTMenuTitle(@"hideInfo")
            message:summary preferredStyle:UIAlertControllerStyleAlert];
        [info addAction:[UIAlertAction actionWithTitle:LTTitle(@"Скопировать", @"Copy")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                UIPasteboard.generalPasteboard.string = summary;
            }]];
        presentSheet(presenter, info);
    };
    if (track) {
        BOOL blocked = LTSoundBlocked(track);
        NSString *actionName = blocked ? (en ? @"Unblock sound" : @"Разблокировать звук")
                                       : (en ? @"Add sound to filters" : @"Добавить звук в фильтры");
        titles[@"hideFilter"] = actionName;
        commands[@"hideFilter"] = ^{ LTSetSoundBlocked(track, !blocked); };
    }
    if (videoURL) commands[@"hideShareLink"] = ^{
        UIActivityViewController *share = [[UIActivityViewController alloc]
            initWithActivityItems:@[[NSURL URLWithString:videoURL]] applicationActivities:nil];
        sheetSource(share.popoverPresentationController, presenter.view);
        [presenter presentViewController:share animated:YES completion:nil];
    };
    return commands;
}

static LTCommands *postActions(UIViewController *presenter, id post, NSMutableDictionary *titles) {
    return buildActions(presenter, post, titles, nil);
}

extern UIViewController *LTActiveFeed(void);

static id feedPost(UIViewController *page) {
    UIWindow *window = page.viewIfLoaded.window;
    if (!window.isKeyWindow) return nil;
    Class model = NSClassFromString(@"AWEAwemeModel");
    id post = LTDisplayedPost(page, model);
    if (post) return post;
    if (![page isKindOfClass:NSClassFromString(@"AWEFeedContainerViewController")]) return nil;
    for (NSString *name in @[@"currentFeedVC", @"currentViewController"]) {
        UIViewController *child = LTObject(page, name);
        if (![child isKindOfClass:UIViewController.class] || child.viewIfLoaded.window != window) continue;
        post = LTDisplayedPost(child, model);
        if (post) return post;
    }
    UIViewController *feed = LTActiveFeed();
    if (![feed.viewIfLoaded isDescendantOfView:page.viewIfLoaded] || !LTFlag(feed, @"isCurrentFeedVCEqualsSelf")) return nil;
    return LTDisplayedPost(feed, model);
}

@interface LTDownloadButton : UIButton
@property(nonatomic, copy) id (^resolve)(void);
@property(nonatomic, weak) id pressed;
@end

static NSArray<UIMenuElement *> *feedItems(LTDownloadButton *button) {
    UIWindow *window = button.window;
    id post = button.pressed;
    if (!window.isKeyWindow || !post || button.resolve() != post) post = nil;
    UIViewController *presenter = window ? LTTopController(window) : nil;
    NSMutableDictionary *titles = [NSMutableDictionary dictionary];
    NSMutableDictionary *variants = [NSMutableDictionary dictionary];
    LTCommands *commands = post && presenter ? buildActions(presenter, post, titles, variants) : nil;
    LTRecord(@"post.read", post ? 1 : 0);
    if (LTFlag(post, @"isStory") || LTFlag(post, @"isTikTokStory")) LTRecord(@"story.actions", 1);
    NSMutableArray *sections = [NSMutableArray array];
    __weak LTDownloadButton *anchor = button;
    __weak id weakPost = post;
    for (NSString *group in LTMenuGroups(NO)) {
        NSArray *items = LTVisibleItems(NO, group, commands);
        if (!items.count) continue;
        NSMutableArray *actions = [NSMutableArray array];
        for (NSString *key in items) {
            NSArray *choices = variants[key];
            NSMutableArray *children = choices.count ? [NSMutableArray array] : actions;
            for (NSString *item in choices.count ? choices : @[key]) {
                NSString *title = titles[item] ?: LTMenuTitle(key);
                [children addObject:[UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *action) {
                    // A native menu may outlive the controller or its current post.
                    LTDownloadButton *source = anchor;
                    id model = weakPost;
                    if (!source.window.isKeyWindow || !model || model != source.resolve() || !LTMenuVisible(NO, key)) return;
                    UIViewController *top = LTTopController(source.window);
                    if (!top || top.isBeingDismissed) return;
                    LTCommands *fresh = buildActions(top, model, [NSMutableDictionary dictionary],
                        [item isEqual:key] ? nil : [NSMutableDictionary dictionary]);
                    LTPostCommand run = fresh[item];
                    if (run) run();
                }]];
            }
            if (choices.count) [actions addObject:[UIMenu menuWithTitle:titles[key] ?: LTMenuTitle(key) children:children]];
        }
        BOOL submenu = LTMenuSubmenu(NO, group);
        [sections addObject:[UIMenu menuWithTitle:submenu ? LTMenuTitle(group) : @"" image:nil identifier:nil
            options:submenu ? 0 : UIMenuOptionsDisplayInline children:actions]];
    }
    if (!sections.count) {
        NSString *title = post ? LTTitle(@"Нет доступных действий", @"No available actions")
                               : LTTitle(@"Медиа недоступно или уже сменилось", @"Media unavailable or changed");
        UIAction *empty = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *action) {}];
        empty.attributes = UIMenuElementAttributesDisabled;
        [sections addObject:empty];
    }
    return sections;
}

@implementation LTDownloadButton
- (void)prepareTap {
    // UIKit decides between tap and hold on touch-down. Check availability here,
    // never on feed layout or scrolling. A photo post may lack a video shortcut.
    id post = self.resolve();
    self.pressed = post;
    UIViewController *top = post && LTQuickPreference() ? LTTopController(self.window) : nil;
    BOOL show = !top || !LTQuickItem(postActions(top, post, [NSMutableDictionary dictionary]));
    if (self.showsMenuAsPrimaryAction != show) self.showsMenuAsPrimaryAction = show;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self && event.type == UIEventTypeTouches) [self prepareTap];
    return hit;
}

- (BOOL)accessibilityActivate {
    [self prepareTap];
    return [super accessibilityActivate];
}

- (void)runQuick {
    id post = self.pressed;
    if (self.showsMenuAsPrimaryAction || !self.window.isKeyWindow || !post || post != self.resolve()) return;
    UIViewController *top = LTTopController(self.window);
    if (!top || top.isBeingDismissed) return;
    LTCommands *commands = postActions(top, post, [NSMutableDictionary dictionary]);
    NSString *key = LTQuickItem(commands);
    if (key) commands[key]();
}
@end

UIButton *LTPostButton(id (^resolve)(void)) {
    LTDownloadButton *button = [LTDownloadButton new];
    button.resolve = resolve;
    __weak LTDownloadButton *anchor = button;
    UIDeferredMenuElement *items = [UIDeferredMenuElement elementWithUncachedProvider:
        ^(void (^completion)(NSArray<UIMenuElement *> *)) {
            completion(feedItems(anchor));
        }];
    button.menu = [UIMenu menuWithChildren:@[items]];
    button.showsMenuAsPrimaryAction = YES;
    button.accessibilityHint = LTTitle(@"Удерживайте для полного меню", @"Hold for the full menu");
    [button addTarget:button action:@selector(runQuick) forControlEvents:UIControlEventPrimaryActionTriggered];
    return button;
}

UIButton *LTFeedPostButton(UIViewController *page) {
    __weak UIViewController *source = page;
    return LTPostButton(^id{ return feedPost(source); });
}

static void presentGroup(UIViewController *presenter, NSString *group, NSArray *items, LTCommands *commands, NSDictionary *titles) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTMenuTitle(group)
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    addItems(sheet, items, commands, titles);
    presentSheet(presenter, sheet);
}

NSArray<UIAction *> *LTPanelActions(UIViewController *panel, id post) {
    NSMutableDictionary *titles = [NSMutableDictionary dictionary];
    LTCommands *available = postActions(panel, post, titles);
    NSMutableArray *actions = [NSMutableArray array];
    __weak UIViewController *weakPanel = panel;
    __weak id weakPost = post;
    for (NSString *group in LTMenuGroups(YES)) {
        NSArray *items = LTVisibleItems(YES, group, available);
        if (!items.count) continue;
        BOOL submenu = LTMenuSubmenu(YES, group);
        for (NSString *key in submenu ? @[group] : items) {
            NSString *title = titles[key] ?: LTMenuTitle(key);
            [actions addObject:[UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *action) {
                UIViewController *current = weakPanel;
                id model = weakPost;
                if (!current.viewIfLoaded.window.isKeyWindow || current.presentedViewController || !model ||
                    !LTEnabled(@"media.panel") || LTPanelPost(current, NSClassFromString(@"AWEAwemeModel")) != model) return;
                // Recompute actions on tap. Retaining them on the header would also retain its presenter.
                NSMutableDictionary *labels = [NSMutableDictionary dictionary];
                LTCommands *commands = postActions(current, model, labels);
                NSArray *visible = LTVisibleItems(YES, group, commands);
                if (submenu && visible.count) {
                    presentGroup(current, group, visible, commands, labels);
                } else if ([visible containsObject:key]) {
                    commands[key]();
                }
            }]];
        }
    }
    return actions;
}

void LTShowPost(UIViewController *presenter, id post, BOOL tap, BOOL panel) {
    NSMutableDictionary *titles = [NSMutableDictionary dictionary];
    LTCommands *commands = postActions(presenter, post, titles);
    NSString *quick = tap ? LTQuickItem(commands) : nil;
    if (quick) { commands[quick](); return; }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:panel ? @"LarpTok" : LTTitle(@"Текущий пост", @"Current post")
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *group in LTMenuGroups(panel)) {
        NSArray *items = LTVisibleItems(panel, group, commands);
        if (!items.count) continue;
        if (!LTMenuSubmenu(panel, group)) {
            addItems(sheet, items, commands, titles);
            continue;
        }
        [sheet addAction:[UIAlertAction actionWithTitle:LTMenuTitle(group) style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                presentGroup(presenter, group, items, commands, titles);
            }]];
    }
    if (!sheet.actions.count) sheet.message = post ?
        LTTitle(@"Нет доступных действий. Проверьте настройки меню загрузок.", @"No actions available. Check download menu settings.") :
        LTTitle(@"Откройте публикацию в ленте.", @"Open a post in the feed first.");
    presentSheet(presenter, sheet);
}

void LTInstallPost(void) {
    LTInstallEmbedLinks();
    LTInstallSharePanel();
    LTInstallSoundBlock();
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"larptok.media.share": @YES}];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTMenuEditor" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { LTShowMenuEditor([note.object isEqual:@"panel"]); }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTCurrentPost" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            UIViewController *feed = LTActiveFeed();
            UIViewController *presenter = LTTopController(feed.viewIfLoaded.window);
            id post = feedPost(feed);
            LTRecord(@"post.read", post ? 1 : 0);
            if (presenter) LTShowPost(presenter, post, [note.object isEqual:@"tap"], NO);
        }];
}
