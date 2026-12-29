#import "SoundBlock.h"
#import "../Runtime.h"

static char buttonKey;

static NSString *currentTrack(UIViewController *page) {
    return LTSoundID(LTObject(page, @"getCurrentMusicDetailId"));
}

static NSString *actionTitle(BOOL blocked) {
    return blocked ? LTTitle(@"Разблокировать звук", @"Unblock sound")
                   : LTTitle(@"Заблокировать звук", @"Block sound");
}

static void confirm(UIViewController *page) {
    NSString *track = currentTrack(page);
    if (!track || !page.viewIfLoaded.window || page.presentedViewController || !LTEnabled(@"display.soundBlock")) return;
    BOOL blocked = LTSoundBlocked(track);
    NSString *detail = blocked ? LTTitle(@"Убрать звук из списка фильтров?", @"Remove this sound from the filter list?")
        : LTEnabled(@"feed.enabled") ? LTTitle(@"Публикации с этим звуком будут скрыты при обновлении ленты.",
                                              @"Posts with this sound will be hidden on feed refresh.")
        : LTTitle(@"Звук попадёт в список. Чтобы скрыть публикации, включите фильтры ленты.",
                  @"This sound will be listed. Enable feed filters to hide posts.");
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:actionTitle(blocked) message:detail
        preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Отмена", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [sheet addAction:[UIAlertAction actionWithTitle:actionTitle(blocked) style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) {
            if (![currentTrack(page) isEqual:track]) return;
            LTSetSoundBlocked(track, !blocked);
            LTRecord(@"display.soundBlock", 1);
            [page.viewIfLoaded setNeedsLayout];
        }]];
    [page presentViewController:sheet animated:YES completion:nil];
}

static void update(UIViewController *page) {
    UIButton *button = objc_getAssociatedObject(page, &buttonKey);
    NSString *track = LTEnabled(@"display.soundBlock") ? currentTrack(page) : nil;
    if (!track || !page.viewIfLoaded) {
        button.hidden = YES;
        return;
    }
    if (!button) {
        __weak UIViewController *weakPage = page;
        button = [UIButton buttonWithType:UIButtonTypeCustom primaryAction:
            [UIAction actionWithHandler:^(UIAction *action) { confirm(weakPage); }]];
        button.tintColor = UIColor.labelColor;
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.layer.cornerRadius = 22;
        [button setImage:[UIImage systemImageNamed:@"speaker.wave.2"] forState:UIControlStateNormal];
        [button setImage:[UIImage systemImageNamed:@"speaker.slash.fill"] forState:UIControlStateSelected];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [page.view addSubview:button];
        UILayoutGuide *safe = page.view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [button.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
            [button.topAnchor constraintEqualToAnchor:safe.topAnchor constant:56],
            [button.widthAnchor constraintEqualToConstant:44],
            [button.heightAnchor constraintEqualToConstant:44]
        ]];
        objc_setAssociatedObject(page, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL blocked = LTSoundBlocked(track);
    if (button.selected != blocked) button.selected = blocked;
    button.accessibilityLabel = actionTitle(blocked);
    button.hidden = NO;
}

void LTInstallSoundBlock(void) {
    NSString *name = @"TikTokMusicDetailFeedViewController";
    Class cls = NSClassFromString(name);
    BOOL ready = LTMethod(cls, NSSelectorFromString(@"getCurrentMusicDetailId"), "@16@0:8") &&
                 LTMethod(cls, @selector(viewDidLayoutSubviews), "v16@0:8");
    LTRecord(@"display.soundBlock", ready ? 0 : -1);
    if (!ready) return;
    __block __weak UIViewController *latest;
    LTAfter(name, @"viewDidLayoutSubviews", ^(id owner) {
        latest = owner;
        update(owner);
    });
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"display.soundBlock"]) [latest.viewIfLoaded setNeedsLayout];
        }];
}
