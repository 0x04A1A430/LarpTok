#import "../Runtime.h"

#import "Menu.h"
#import "Embed.h"
#import "SoundBlock.h"
#import "PostContext.h"
#import "../Feed/UploadDate.h"
extern void LTInstallSharePanel(void);
extern void LTInstallEmbedLinks(void);
extern void LTAddMediaActions(LTCommands *commands, NSMutableDictionary *titles, UIViewController *presenter, id post);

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

static LTCommands *postActions(UIViewController *presenter, id post, NSMutableDictionary *titles) {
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
    if (post) LTAddMediaActions(commands, titles, presenter, post);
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
        BOOL submenu = [NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(YES, [@"sub." stringByAppendingString:group])];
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
        if (![NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference(panel, [@"sub." stringByAppendingString:group])]) {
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
    __block __weak UIViewController *visibleFeed;
    LTAfter(@"AWENewFeedTableViewController", @"viewDidLayoutSubviews", ^(id owner) {
        UIViewController *controller = owner;
        if (controller.viewIfLoaded.window) visibleFeed = controller;
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTCurrentPost" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            UIViewController *feed = visibleFeed;
            UIViewController *presenter = LTTopController(feed.viewIfLoaded.window);
            id post = feed.viewIfLoaded.window && LTFlag(feed, @"isCurrentFeedVCEqualsSelf")
                ? LTObject(feed, @"currentAweme") : nil;
            LTRecord(@"post.read", post ? 1 : 0);
            if (presenter) LTShowPost(presenter, post, [note.object isEqual:@"tap"], NO);
        }];
}
