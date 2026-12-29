#import "../Runtime.h"

#import "Menu.h"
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

static void showPost(UIViewController *presenter, id post, BOOL tap) {
    BOOL en = [[NSUserDefaults.standardUserDefaults stringForKey:@"larptok.selected_language"] isEqual:@"en"];
    id author = LTObject(post, @"author"), music = LTObject(post, @"music");
    id stats = LTObject(post, @"statistics");
    NSString *videoURL = linkValue(post);
    NSString *caption = textValue(post, @"descriptionString");
    NSString *track = textValue(music, @"musicID");
    NSMutableArray *details = [NSMutableArray array];
    NSString *name = textValue(author, @"nickname");
    if (name) [details addObject:name];
    NSString *posted = textValue(post, @"createTime");
    double timestamp = posted.doubleValue;
    if (timestamp >= 1e12) timestamp /= 1000;
    if (timestamp >= 1e9 && timestamp < 4102444800.0) {
        [details addObject:[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:timestamp]
            dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]];
    }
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
    NSMutableDictionary *titles = [NSMutableDictionary dictionary];
    if (post) LTAddMediaActions(commands, titles, presenter, post);
    copyAction(commands, @"hideCaption", caption);
    copyAction(commands, @"hideLink", videoURL);
    copyAction(commands, @"hideMusic", linkValue(music));
    copyAction(commands, @"hideTrack", track);
    copyAction(commands, @"hideBio", textValue(author, @"signature"));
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
    if (track.length && [track rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        NSString *key = @"larptok.feed.sounds";
        NSMutableArray *list = [[[prefs stringForKey:key] componentsSeparatedByString:@"\n"] mutableCopy] ?: [NSMutableArray array];
        [list removeObject:@""];
        BOOL blocked = [list containsObject:track];
        NSString *actionName = blocked ? (en ? @"Unblock sound" : @"Разблокировать звук")
                                       : (en ? @"Add sound to filters" : @"Добавить звук в фильтры");
        titles[@"hideFilter"] = actionName;
        commands[@"hideFilter"] = ^{
            if (blocked) [list removeObject:track]; else [list addObject:track];
            [prefs setObject:[list componentsJoinedByString:@"\n"] forKey:key];
        };
    }
    if (videoURL) commands[@"hideShareLink"] = ^{
        UIActivityViewController *share = [[UIActivityViewController alloc]
            initWithActivityItems:@[[NSURL URLWithString:videoURL]] applicationActivities:nil];
        sheetSource(share.popoverPresentationController, presenter.view);
        [presenter presentViewController:share animated:YES completion:nil];
    };
    NSString *quick = tap ? LTQuickItem(commands) : nil;
    if (quick) { commands[quick](); return; }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Текущий пост", @"Current post")
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *group in LTMenuGroups()) {
        NSArray *items = LTVisibleItems(group, commands);
        if (!items.count) continue;
        if (![NSUserDefaults.standardUserDefaults boolForKey:LTMenuPreference([@"sub." stringByAppendingString:group])]) {
            addItems(sheet, items, commands, titles);
            continue;
        }
        [sheet addAction:[UIAlertAction actionWithTitle:LTMenuTitle(group) style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                UIAlertController *sub = [UIAlertController alertControllerWithTitle:LTMenuTitle(group)
                    message:nil preferredStyle:UIAlertControllerStyleActionSheet];
                addItems(sub, items, commands, titles);
                presentSheet(presenter, sub);
            }]];
    }
    if (!sheet.actions.count) sheet.message = post ?
        LTTitle(@"Нет доступных действий. Проверьте настройки меню загрузок.", @"No actions available. Check download menu settings.") :
        LTTitle(@"Откройте публикацию в ленте.", @"Open a post in the feed first.");
    presentSheet(presenter, sheet);
}

void LTInstallPost(void) {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"larptok.media.share": @YES}];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTMenuEditor" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { LTShowMenuEditor(); }];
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
            if (presenter) showPost(presenter, post, [note.object isEqual:@"tap"]);
        }];
}
