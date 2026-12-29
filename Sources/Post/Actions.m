#import "../Runtime.h"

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

static void copyAction(UIAlertController *sheet, NSString *title, NSString *value) {
    if (!value.length) return;
    [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { UIPasteboard.generalPasteboard.string = value; }]];
}

static void sheetSource(UIPopoverPresentationController *popover, UIView *view) {
    popover.sourceView = view;
    popover.sourceRect = CGRectMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds), 1, 1);
    popover.permittedArrowDirections = 0;
}

static void showPost(UIViewController *presenter, id post) {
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
    if (!post) [details addObject:en ? @"Open a post in the feed first." : @"Откройте ролик в ленте."];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:en ? @"Current post" : @"Текущий пост"
        message:[details componentsJoinedByString:@"\n"] preferredStyle:UIAlertControllerStyleActionSheet];
    copyAction(sheet, en ? @"Copy caption" : @"Скопировать описание", caption);
    copyAction(sheet, en ? @"Copy video link" : @"Скопировать ссылку на пост", videoURL);
    copyAction(sheet, en ? @"Copy sound link" : @"Скопировать ссылку на звук", linkValue(music));
    copyAction(sheet, en ? @"Copy sound ID" : @"Скопировать ID звука", track);
    copyAction(sheet, en ? @"Copy bio" : @"Скопировать био", textValue(author, @"signature"));
    if (track.length && [track rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        NSString *key = @"larptok.feed.sounds";
        NSMutableArray *list = [[[prefs stringForKey:key] componentsSeparatedByString:@"\n"] mutableCopy] ?: [NSMutableArray array];
        [list removeObject:@""];
        BOOL blocked = [list containsObject:track];
        NSString *actionName = blocked ? (en ? @"Unblock sound" : @"Разблокировать звук")
                                       : (en ? @"Add sound to filters" : @"Добавить звук в фильтры");
        [sheet addAction:[UIAlertAction actionWithTitle:actionName style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                if (blocked) [list removeObject:track]; else [list addObject:track];
                [prefs setObject:[list componentsJoinedByString:@"\n"] forKey:key];
            }]];
    }
    if (videoURL) {
        [sheet addAction:[UIAlertAction actionWithTitle:en ? @"Share link" : @"Поделиться ссылкой"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                UIActivityViewController *share = [[UIActivityViewController alloc]
                    initWithActivityItems:@[[NSURL URLWithString:videoURL]] applicationActivities:nil];
                sheetSource(share.popoverPresentationController, presenter.view);
                [presenter presentViewController:share animated:YES completion:nil];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:en ? @"Close" : @"Закрыть" style:UIAlertActionStyleCancel handler:nil]];
    sheetSource(sheet.popoverPresentationController, presenter.view);
    [presenter presentViewController:sheet animated:YES completion:nil];
}

void LTInstallPost(void) {
    __block __weak UIViewController *visibleFeed;
    LTAfter(@"AWENewFeedTableViewController", @"viewDidLayoutSubviews", ^(id owner) {
        UIViewController *controller = owner;
        if (controller.viewIfLoaded.window) visibleFeed = controller;
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTCurrentPost" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            UIViewController *feed = visibleFeed;
            UIWindow *window = feed.viewIfLoaded.window;
            if (!window) {
                for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                    if (![scene isKindOfClass:UIWindowScene.class] ||
                        scene.activationState != UISceneActivationStateForegroundActive) continue;
                    for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow) window = w;
                }
            }
            UIViewController *presenter = window.rootViewController;
            while (presenter.presentedViewController) presenter = presenter.presentedViewController;
            id post = feed.viewIfLoaded.window ? LTObject(feed, @"currentAweme") : nil;
            LTRecord(@"post.read", post ? 1 : 0);
            if (presenter) showPost(presenter, post);
        }];
}
