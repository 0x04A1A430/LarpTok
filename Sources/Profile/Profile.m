#import "../Runtime.h"
#import "../Post/ShortLinks.h"
#import "Stories.h"
#import "../Stories/Seen.h"
#import "../Post/Formats.h"
#import "../Post/Filenames.h"

extern void LTExportFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType);
extern void LTPreviewFiles(UIViewController *, NSArray<NSURL *> *, NSString *, LTMediaType, dispatch_block_t);

extern void LTInstallBackground(void);
extern void LTInstallProfileHeader(void);
extern void LTRefreshProfileHeader(UIViewController *page);
extern void LTShowProfilePreview(UIViewController *presenter, id user);

static __weak UIViewController *profile;
static char gestureKey, infoKey, barKey;
static void updateInfoButton(UIViewController *page);

static id profileUser(UIViewController *controller) {
    return LTObject(controller, @"user") ?: LTObject(LTObject(controller, @"headerAdaptor"), @"user");
}

static void trackProfile(NSString *name) {
    Class cls = NSClassFromString(name);
    SEL sel = @selector(viewDidAppear:);
    Method method = LTMethod(cls, sel, "v20@0:8B16");
    LTRecord(name, method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(UIViewController *controller, BOOL animated) {
        ((void(*)(id, SEL, BOOL))prior)(controller, sel, animated);
        profile = controller;
        LTRefreshProfileHeader(controller);
        updateInfoButton(controller);
        LTRecord(name, 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
    LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) {
        if (owner != profile) return;
        LTRefreshProfileHeader(owner);
        updateInfoButton(owner);
    });
    LTAfter(name, @"didSyncUserData", ^(id owner) {
        if (owner == profile) LTRefreshProfileHeader(owner);
    });
}

static NSString *stringField(id object, NSString *field) {
    id value = LTObject(object, field);
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static NSArray *storiesForPage(UIViewController *page, NSString *owner) {
    if (page != profile || !page.viewIfLoaded.window.isKeyWindow || page.view.hidden ||
        ![owner isEqual:stringField(profileUser(page), @"userID")]) return @[];
    return LTProfileStories(LTObject(LTObject(page, @"headerAdaptor"), @"storyAvatar"), owner);
}

static NSString *viewerAccount(void) {
    return stringField(LTObject(NSClassFromString(@"AWEUser"), @"currentUser"), @"userID");
}

static void selectStory(UIViewController *page, UIViewController *top, NSString *owner, BOOL preview) {
    NSArray *stories = storiesForPage(page, owner);
    NSString *account = [viewerAccount() copy];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    BOOL mark = LTEnabled(@"story.localSeen");
    NSDictionary *saved = mark && LTStoryIdentifier(account) ? [prefs dictionaryForKey:LTSeenKey(account)] : nil;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSString *heading = preview ? LTTitle(@"Просмотр в iOS", @"Preview in iOS") : LTTitle(@"Сохранить историю", @"Save story");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:heading
        message:stories.count ? nil : LTTitle(@"Нет доступных историй.", @"No available stories.")
        preferredStyle:UIAlertControllerStyleAlert];
    for (id post in stories) {
        NSString *identifier = [stringField(post, @"itemID") copy];
        NSString *kind = LTFlag(post, @"isStoryPhoto") ? LTTitle(@"Фото", @"Photo") : LTTitle(@"Видео", @"Video");
        NSString *date = LTUploadLabel(LTUploadDate(LTObject(post, @"createTime")), NO);
        NSString *title = [NSString stringWithFormat:@"%@ · %@", kind, date];
        if (identifier && LTStoryRemaining(saved[identifier], now))
            title = [title stringByAppendingString:LTTitle(@" · Просмотрено", @" · Seen")];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            // A profile may refresh while the chooser is open. Never export from a stale URL.
            NSString *viewer = viewerAccount();
            BOOL sameViewer = (!account && !viewer) || [account isEqual:viewer];
            for (id current in sameViewer ? storiesForPage(page, owner) : @[]) {
                if (![identifier isEqual:stringField(current, @"itemID")]) continue;
                NSArray *urls = LTProfileStoryURLs(current, owner);
                if (!urls.count) break;
                NSString *base = LTPostName(stringField(profileUser(page), @"nickname"), identifier);
                LTMediaType type = LTFlag(current, @"isStoryPhoto") ? LTImage : LTVideo;
                if (preview) {
                    LTPreviewFiles(top, urls, base, type, ^{
                        if (mark && LTRecordStoryPreview(prefs, account, viewerAccount(), identifier, NSDate.date.timeIntervalSince1970))
                            [NSNotificationCenter.defaultCenter postNotificationName:@"LTStorySeenChanged" object:nil];
                    });
                } else LTExportFiles(top, urls, base, type);
                return;
            }
            UIAlertController *error = [UIAlertController alertControllerWithTitle:LTTitle(@"История больше недоступна", @"Story no longer available")
                message:nil preferredStyle:UIAlertControllerStyleAlert];
            [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [top presentViewController:error animated:YES completion:nil];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

static void profileInfo(UIViewController *page) {
    UIWindow *window = page.viewIfLoaded.window;
    UIViewController *top = LTTopController(window);
    if (!top || [top isKindOfClass:UIAlertController.class]) return;
    id user = window && !page.view.hidden ? profileUser(page) : nil;
    NSMutableArray *details = [NSMutableArray array];
    NSString *handle = stringField(user, @"uniqueIDForShow") ?: stringField(user, @"mentionUniqueID");
    if (handle) [details addObject:[handle hasPrefix:@"@"] ? handle : [@"@" stringByAppendingString:handle]];
    for (NSArray *pair in @[@[@"awemeCount", LTTitle(@"Посты", @"Posts")],
                             @[@"followerCount", LTTitle(@"Подписчики", @"Followers")],
                             @[@"followingCount", LTTitle(@"Подписки", @"Following")],
                             @[@"favoritedCount", LTTitle(@"Лайки", @"Likes")]]) {
        NSNumber *count = LTObject(user, pair[0]);
        if ([count isKindOfClass:NSNumber.class]) {
            [details addObject:[NSString stringWithFormat:@"%@ · %@", pair[1], count]];
        }
    }
    NSString *bio = stringField(user, @"signature");
    if (bio) [details addObject:bio];
    NSString *owner = [stringField(user, @"userID") copy];
    NSUInteger count = storiesForPage(page, owner).count;
    NSString *title = stringField(user, @"nickname") ?: LTTitle(@"Профиль", @"Profile");
    NSString *summary = details.count ? [details componentsJoinedByString:@"\n"]
        : LTTitle(@"Сначала откройте страницу профиля.", @"Open a profile first.");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:summary
        preferredStyle:UIAlertControllerStyleAlert];
    if (count) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Посмотреть историю в iOS", @"Preview story in iOS")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            selectStory(page, top, owner, YES);
        }]];
        NSString *save = [NSString stringWithFormat:LTTitle(@"Сохранить историю (%lu)", @"Save story (%lu)"), (unsigned long)count];
        [sheet addAction:[UIAlertAction actionWithTitle:save style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            selectStory(page, top, owner, NO);
        }]];
    }
    if (details.count) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Скопировать сведения", @"Copy details")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n%@", title, summary];
            }]];
    }
    NSString *url = stringField(LTObject(user, @"shareInfo"), @"shareURL");
    if ([url hasPrefix:@"https://"]) {
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Скопировать ссылку", @"Copy link")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { LTShortLinkCopy(url, nil, NO); }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Закрыть", @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

static BOOL freeSlot(UIView *host, UIButton *button, CGRect slot) {
    if (!CGRectContainsRect(host.bounds, slot)) return NO;
    for (UIView *other in host.subviews) {
        if (other == button || other.hidden || other.alpha < 0.01) continue;
        if (CGRectIntersectsRect(other.frame, slot)) return NO;
    }
    return YES;
}

static UIAction *infoAction(UIViewController *page) {
    __weak UIViewController *weakPage = page;
    return [UIAction actionWithTitle:LTTitle(@"Инфо", @"Info") image:nil identifier:nil handler:^(UIAction *action) {
        UIViewController *current = weakPage;
        if (!current || current != profile || !LTEnabled(@"profile.info") ||
            !current.viewIfLoaded.window.isKeyWindow || current.presentedViewController) return;
        LTRecord(@"profile.info", 1);
        profileInfo(current);
    }];
}

static void navigationInfo(UIViewController *page, BOOL visible) {
    UIBarButtonItem *item = objc_getAssociatedObject(page, &barKey);
    NSArray *items = page.navigationItem.rightBarButtonItems ?: @[];
    if (!visible) {
        if (!item || ![items containsObject:item]) return;
        NSMutableArray *rest = items.mutableCopy;
        [rest removeObjectIdenticalTo:item];
        page.navigationItem.rightBarButtonItems = rest.count ? rest : nil;
        return;
    }
    if (!item) {
        item = [[UIBarButtonItem alloc] initWithPrimaryAction:infoAction(page)];
        objc_setAssociatedObject(page, &barKey, item, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (![items containsObject:item]) page.navigationItem.rightBarButtonItems = [items arrayByAddingObject:item];
}

static void updateInfoButton(UIViewController *page) {
    if (!page) return;
    UIButton *button = objc_getAssociatedObject(page, &infoKey);
    if (!LTEnabled(@"profile.info") || !page.viewIfLoaded.window || !profileUser(page)) {
        [button removeFromSuperview];
        navigationInfo(page, NO);
        return;
    }
    id model = LTObject(LTObject(page, @"headerAdaptor"), @"storyAvatar");
    UIView *avatar = LTObject(model, @"avatarImageView") ?: LTObject(page, @"transitionAvatarView");
    if (![avatar isKindOfClass:UIView.class] || ![avatar isDescendantOfView:page.view] ||
        avatar.hidden || CGRectGetHeight(avatar.bounds) < 44) {
        [button removeFromSuperview];
        navigationInfo(page, YES);
        return;
    }
    // Keep the action inside the scrolling header, never over the posts or navigation bar.
    UIView *branch = avatar;
    while (branch.superview && branch.superview != page.view) {
        UIView *host = branch.superview;
        if ([host isKindOfClass:UIScrollView.class]) break;
        CGRect rect = [avatar convertRect:avatar.bounds toView:host];
        CGRect slot = CGRectMake(CGRectGetMaxX(rect) + 16, CGRectGetMidY(rect) - 22, 68, 44);
        BOOL fits = freeSlot(host, button, slot);
        if (!fits) {
            slot.origin.x = CGRectGetMinX(rect) - slot.size.width - 16;
            fits = freeSlot(host, button, slot);
        }
        if (fits && host.userInteractionEnabled && ![host isKindOfClass:UIControl.class]) {
            navigationInfo(page, NO);
            if (!button) {
                button = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:infoAction(page)];
                button.backgroundColor = UIColor.secondarySystemFillColor;
                button.layer.cornerRadius = 9;
                button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
                [button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
                objc_setAssociatedObject(page, &infoKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            NSString *title = LTTitle(@"Инфо", @"Info");
            if (![button.currentTitle isEqual:title]) {
                [button setTitle:title forState:UIControlStateNormal];
                button.accessibilityLabel = LTTitle(@"Информация о профиле", @"Profile information");
            }
            if (button.superview != host) [host addSubview:button];
            if (!CGRectEqualToRect(button.frame, slot)) button.frame = slot;
            return;
        }
        branch = host;
    }
    [button removeFromSuperview];
    navigationInfo(page, YES);
}

@interface LTBioGesture : UILongPressGestureRecognizer
@end

@implementation LTBioGesture
- (void)optionChanged:(NSNotification *)note {
    if ([note.object isEqual:@"profile.copy"]) self.enabled = LTEnabled(@"profile.copy");
}
- (void)copyBio {
    if (self.state != UIGestureRecognizerStateBegan || !LTEnabled(@"profile.copy")) return;
    UIViewController *page = profile;
    if (!page.viewIfLoaded.window || ![self.view isDescendantOfView:page.view]) return;
    NSString *bio = stringField(profileUser(page), @"signature");
    if (!bio) return;
    UIPasteboard.generalPasteboard.string = bio;
    LTRecord(@"profile.copy", 1);
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
}
@end

static void installAvatar(void) {
    Class cls = NSClassFromString(@"TTKProfileAvatarNormalComponent");
    SEL sel = NSSelectorFromString(@"p_handleLongPress:");
    Method m = LTMethod(cls, sel, "v24@0:8@16");
    LTRecord(@"profile.save", m ? 0 : -1);
    if (!m) return;
    IMP original = method_getImplementation(m);
    IMP hook = imp_implementationWithBlock(^(id owner, id gesture) {
        UIImageView *icon = LTObject(LTObject(owner, @"avatar"), @"avatarImageView");
        if (!LTEnabled(@"profile.save") || ![gesture isKindOfClass:UILongPressGestureRecognizer.class] ||
            ![icon isKindOfClass:UIImageView.class] || !icon.window || !icon.image) {
            ((void(*)(id, SEL, id))original)(owner, sel, gesture);
            return;
        }
        if ([(UILongPressGestureRecognizer *)gesture state] != UIGestureRecognizerStateBegan) return;
        UIViewController *top = LTTopController(icon.window);
        UIActivityViewController *share = [[UIActivityViewController alloc]
            initWithActivityItems:@[icon.image] applicationActivities:nil];
        share.popoverPresentationController.sourceView = icon;
        share.popoverPresentationController.sourceRect = icon.bounds;
        [top presentViewController:share animated:YES completion:nil];
        LTRecord(@"profile.save", 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(m));
}

void LTInstallProfile(void) {
    LTInstallProfileHeader();
    trackProfile(@"TTKProfileOtherViewController");
    trackProfile(@"TTKProfileHomeViewController");
    LTAfter(@"TTKProfileHomeViewController", @"didFinishLogout", ^(id owner) {
        LTRefreshProfileHeader(nil);
    });
    LTAfter(@"TTKProfileHomeViewController", @"didFinishLogin", ^(id owner) {
        if (owner == profile) LTRefreshProfileHeader(owner);
    });
    installAvatar();
    LTInstallBackground();
    LTAfter(@"TTKProfileBIOSignatureView", @"didMoveToWindow", ^(id owner) {
        UIView *view = owner;
        if (!view.window || objc_getAssociatedObject(view, &gestureKey)) return;
        LTBioGesture *gesture = [[LTBioGesture alloc] initWithTarget:nil action:nil];
        [gesture addTarget:gesture action:@selector(copyBio)];
        gesture.cancelsTouchesInView = NO;
        gesture.enabled = LTEnabled(@"profile.copy");
        [view addGestureRecognizer:gesture];
        objc_setAssociatedObject(view, &gestureKey, gesture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [NSNotificationCenter.defaultCenter addObserver:gesture selector:@selector(optionChanged:)
            name:@"LTOptionChanged" object:nil];
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTProfileInfo" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { profileInfo(profile); }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTProfilePreview" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            UIViewController *page = profile;
            UIWindow *window = page.viewIfLoaded.window;
            BOOL own = [page isKindOfClass:NSClassFromString(@"TTKProfileHomeViewController")] ||
                LTFlag(page, @"isCurrentUser");
            LTShowProfilePreview(LTTopController(window), own && window.isKeyWindow && !page.view.hidden
                ? profileUser(page) : nil);
        }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"profile.info"]) updateInfoButton(profile);
        }];
}
