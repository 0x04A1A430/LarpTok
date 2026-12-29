#import "../Runtime.h"
#import "../Runtime/Visibility.h"

static NSMutableDictionary<NSString *, NSHashTable<UIView *> *> *observed;
static NSMutableSet<NSString *> *enabledKeys;
static char savedAlpha;
static BOOL collapsed;
static __weak UIViewController *page;
static char stripKey;

@interface LTPostHold : UILongPressGestureRecognizer
@end
@implementation LTPostHold
- (void)openMenu {
    if (self.state == UIGestureRecognizerStateBegan)
        [NSNotificationCenter.defaultCenter postNotificationName:@"LTCurrentPost" object:nil];
}
@end

static void apply(UIView *view, NSString *key) {
    NSNumber *prior = objc_getAssociatedObject(view, &savedAlpha);
    if ([enabledKeys containsObject:key] || (collapsed && [key hasPrefix:@"hide."])) {
        // A reused cell or entrance animation can replace our zero with a new native alpha.
        if (!prior || view.alpha != 0)
            objc_setAssociatedObject(view, &savedAlpha, @(view.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (view.alpha != 0) view.alpha = 0;
    } else if (prior) {
        if (view.alpha == 0) view.alpha = prior.doubleValue;
        objc_setAssociatedObject(view, &savedAlpha, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void track(UIView *view, NSString *key) {
    if (![view isKindOfClass:UIView.class]) return;
    if (![observed[key] containsObject:view]) {
        [observed[key] addObject:view];
        LTRecord(key, 1);
    }
    apply(view, key);
}

static void bindReportButton(void) {
    Class cls = NSClassFromString(@"AWEIMChatRoomSingleChatTitleComponent");
    SEL factory = NSSelectorFromString(@"p_createButtonFromImage:action:accessibilityLabel:");
    SEL report = NSSelectorFromString(@"p_reportBtnClicked:");
    Method method = LTMethod(cls, factory, "@40@0:8@16:24@32");
    if (!method || !LTMethod(cls, report, "v24@0:8@16")) {
        LTRecord(@"chat.report", -1);
        return;
    }
    observed[@"chat.report"] = [NSHashTable weakObjectsHashTable];
    id (*original)(id,SEL,id,SEL,id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, factory, imp_implementationWithBlock(^id(id owner, id image, SEL action, id label) {
        id button = original(owner, factory, image, action, label);
        if (sel_isEqual(action, report)) track(button, @"chat.report");
        return button;
    }), method_getTypeEncoding(method));
}

static void bind(NSString *cls, NSString *event, NSString *getter, NSString *key) {
    if (!observed[key]) observed[key] = [NSHashTable weakObjectsHashTable];
    BOOL found = LTMethod(NSClassFromString(cls), NSSelectorFromString(event), "v16@0:8") != NULL;
    LTRecord(key, found ? 0 : -1);
    if (!found) return;
    LTAfter(cls, event, ^(id owner) {
        UIView *view = getter ? LTObject(owner, getter) : owner;
        track(view, key);
    });
}

static void bindFeedExtras(void) {
    // The shared banner and anchor containers also carry safety notices.
    // Only track the individual optional components, including late-loaded views.
    NSDictionary<NSString *, NSString *> *components = @{
        @"TTKFeedReferralStandardBannerElement": @"hide.referral",
        @"TTKFeedSearchRSBannerElement": @"hide.searchSuggestions",
        @"TTKFeedVideoGiftBannerElement": @"hide.giftBanners",
        @"TTKFeedVideoGiftBagBannerElement": @"hide.giftBanners",
        @"TTKFeedDualButtonsUserSuggestionElement": @"hide.userSuggestions",
        @"TTKFeedInteractionCardInsertUserRecommendElement": @"hide.userSuggestions",
        @"TTKFeedInteractionCardInsertHomeScreenIconGuideElement": @"hide.homeGuide",
        @"TTKPlayInteractionProductTileElement": @"hide.productTiles"
    };
    for (NSString *name in components) {
        bind(name, @"componentViewDidLoad", @"viewIfLoaded", components[name]);
        bind(name, @"containerWillDisplay", @"viewIfLoaded", components[name]);
    }
    for (NSString *name in @[@"TTKPlayInteractionProductTileLynxView", @"TTKPlayInteractionProductTileNativeView"])
        bind(name, @"onShowing", nil, @"hide.productTiles");
    for (NSString *name in @[@"TTKFeedContainerLeftPanGuideView", @"TTKFeedPinchToClearModeGuideView",
                             @"TTKFeedLongPressPanelMoveTipView", @"TTKFeedShareMoveTipView"])
        bind(name, @"layoutSubviews", nil, @"hide.gestureHints");
}

static void toggleOverlay(BOOL hidden) {
    collapsed = hidden;
    for (NSString *key in observed) {
        if (![key hasPrefix:@"hide."]) continue;
        for (UIView *view in observed[key].allObjects) apply(view, key);
    }
}

static void configureStrip(UIViewController *controller) {
    UIView *view = controller.viewIfLoaded;
    if (!view) return;
    UIStackView *strip = objc_getAssociatedObject(controller, &stripKey);
    BOOL eye = [enabledKeys containsObject:@"display.eye"], post = [enabledKeys containsObject:@"display.post"];
    if (!eye && collapsed) toggleOverlay(NO);
    if (!strip && (eye || post)) {
        strip = [UIStackView new];
        strip.axis = UILayoutConstraintAxisVertical;
        strip.spacing = 4;
        strip.translatesAutoresizingMaskIntoConstraints = NO;
        [view addSubview:strip];
        [NSLayoutConstraint activateConstraints:@[
            [strip.trailingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.trailingAnchor constant:-6],
            [strip.topAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.topAnchor constant:54]
        ]];
        for (int i = 0; i < 2; i++) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.tintColor = UIColor.whiteColor;
            button.backgroundColor = [UIColor colorWithWhite:0 alpha:0.23];
            button.layer.cornerRadius = 22;
            button.accessibilityLabel = i ? LTTitle(@"Действия с постом", @"Post actions")
                                          : LTTitle(@"Видимость интерфейса", @"Show or hide interface");
            [button setImage:[UIImage systemImageNamed:i ? @"arrow.down" : @"eye.slash"] forState:UIControlStateNormal];
            if (!i) [button setImage:[UIImage systemImageNamed:@"eye"] forState:UIControlStateSelected];
            if (i) {
                LTPostHold *hold = [LTPostHold new];
                [hold addTarget:hold action:@selector(openMenu)];
                [button addGestureRecognizer:hold];
                button.accessibilityHint = LTTitle(@"Удерживайте для полного меню", @"Hold for the full menu");
            }
            [button addAction:[UIAction actionWithHandler:^(UIAction *action) {
                if (i) [NSNotificationCenter.defaultCenter postNotificationName:@"LTCurrentPost" object:@"tap"];
                else {
                    toggleOverlay(!collapsed);
                    [(UIButton *)action.sender setSelected:collapsed];
                }
            }] forControlEvents:UIControlEventTouchUpInside];
            [strip addArrangedSubview:button];
            [button.widthAnchor constraintEqualToConstant:44].active = YES;
            NSLayoutConstraint *height = [button.heightAnchor constraintEqualToConstant:44];
            height.priority = UILayoutPriorityDefaultHigh;
            height.active = YES;
        }
        objc_setAssociatedObject(controller, &stripKey, strip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!strip) return;
    UIButton *toggle = (UIButton *)strip.arrangedSubviews.firstObject;
    UIView *actions = strip.arrangedSubviews.lastObject;
    if (toggle.hidden != !eye) toggle.hidden = !eye;
    if (toggle.selected != collapsed) toggle.selected = collapsed;
    if (actions.hidden != !post) actions.hidden = !post;
    if (strip.hidden != (!eye && !post)) strip.hidden = !eye && !post;
}

static void refreshElement(NSString *key) {
    if (LTEnabled(key)) [enabledKeys addObject:key];
    else [enabledKeys removeObject:key];
}

void LTInstallElements(void) {
    observed = [NSMutableDictionary dictionary];
    enabledKeys = [NSMutableSet set];
    bindReportButton();
    bindFeedExtras();
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    Class music = NSClassFromString(@"AWEPlayInteractionMusicView");
    SEL disabled = NSSelectorFromString(@"disableAnimation");
    Method animation = LTMethod(music, disabled, "B16@0:8");
    if (animation) {
        IMP prior = method_getImplementation(animation);
        class_replaceMethod(music, disabled, imp_implementationWithBlock(^BOOL(id owner) {
            if (LTEnabled(@"display.spinDisc") && !LTEnabled(@"hide.disc") && !UIAccessibilityIsReduceMotionEnabled()) return NO;
            return ((BOOL (*)(id,SEL))prior)(owner, disabled);
        }), method_getTypeEncoding(animation));
    }
    LTAfter(@"AWEPlayInteractionMusicElement", @"containerWillDisplay", ^(id owner) {
        if (!LTEnabled(@"display.spinDisc") || LTEnabled(@"hide.disc") || UIAccessibilityIsReduceMotionEnabled()) return;
        id disc = LTObject(owner, @"musicView");
        if (![disc isKindOfClass:UIView.class] || [disc isHidden]) return;
        SEL play = NSSelectorFromString(@"playMusicAnimationsIfNeed");
        Method method = LTMethod(object_getClass(owner), play, "v16@0:8");
        if (method) ((void (*)(id,SEL))method_getImplementation(method))(owner, play);
    });
    BOOL survey = LTOverrideFlag(NSClassFromString(@"TIKTOKFeedSurveyManager"), @"surveyForbidShow", @"hide.survey", YES, prefs);
    BOOL button = LTOverrideFlag(NSClassFromString(@"TTKFeedSurveyButtonElement"), @"canShow", @"hide.survey", NO, prefs);
    LTRecord(@"hide.survey", survey || button ? 0 : -1);
    Class targets[] = {object_getClass(NSClassFromString(@"TTKABTest")), NSClassFromString(@"ABTestCodeGen")};
    BOOL camera = NO;
    for (NSUInteger i = 0; i < sizeof(targets) / sizeof(*targets); i++) {
        camera |= LTOverrideFlag(targets[i], @"enableSkylightCameraPullGesture", @"display.pullCamera", YES, prefs);
        LTOverrideFlag(targets[i], @"takoEntranceHideFeed", @"hide.tako", YES, prefs);
    }
    LTRecord(@"display.pullCamera", camera ? 0 : -1);
    NSDictionary *elements = @{
        @"hide.like": @"TTKPlayInteractionLikeElement",
        @"hide.favorite": @"TTKPlayInteractionFavoriteElement",
        @"hide.comment": @"AWEPlayInteractionCommentElement",
        @"hide.share": @"AWEPlayInteractionShareElement",
        @"hide.disc": @"AWEPlayInteractionMusicElement",
        @"hide.track": @"AWEPlayInteractionMusicInfoElement",
        @"hide.avatar": @"AWEPlayInteractionUserAvatarElement",
        @"hide.name": @"AWEPlayInteractionAuthorElement",
        @"hide.caption": @"AWEPlayInteractionDescriptionElement"
    };
    for (NSString *key in elements) bind(elements[key], @"containerWillDisplay", @"viewIfLoaded", key);
    bind(@"TTKFeedInteractionPlayerContainerElement", @"containerWillDisplay", @"pauseIcon", @"hide.pause");
    NSString *root = @"AWEFeedContainerViewController";
    LTAfter(root, @"viewDidLayoutSubviews", ^(id owner) {
        page = owner;
        configureStrip(page);
    });
    bind(root, @"viewDidLayoutSubviews", @"searchEntranceView", @"hide.search");
    bind(root, @"viewDidLayoutSubviews", @"MTLiveEntranceView", @"hide.live");
    bind(root, @"viewDidLayoutSubviews", @"tabControl", @"hide.tabs");
    bind(@"TTKFeedTakoEntranceButton", @"layoutSubviews", nil, @"hide.tako");
    bind(@"TTKPendantView", @"didMoveToSuperview", nil, @"hide.pendant");
    for (NSString *key in @[@"voiceCallButton", @"videoCallButton"]) {
        bind(@"AWEIMChatRoomSingleChatTitleComponent", @"chatRoomDidLayout", key, @"chat.calls");
    }
    bind(@"AWEIMChatRoomSingleChatTitleComponent", @"chatRoomDidLayout", @"starredButton", @"chat.star");
    bind(@"AWEIMChatNoticeSuggestedStickersHandler", @"p_showChatNotice", @"view", @"chat.stickers");
    bind(@"TTKCommentEmoticonsBar", @"layoutSubviews", nil, @"comments.hideEmoji");
    bind(@"TTKVisualSearchTagView", @"layoutSubviews", nil, @"hide.visual");
    bind(@"AWEIMStreakFloatingWidgetView", @"show", @"widgetView", @"chat.pet");
    bind(@"AWEIMActivityStatusView", @"p_updateDot", @"dotView", @"chat.status");
    bind(@"AWEIMRecentActivityStatusView", @"p_updateLayout", @"labelBgView", @"chat.status");
    bind(@"AWEIMRecentActivityStatusView", @"p_updateLayout", @"timeLabel", @"chat.status");
    // Layout callbacks can run many times per frame. Read preferences only on changes.
    for (NSString *key in observed) refreshElement(key);
    refreshElement(@"display.eye");
    refreshElement(@"display.post");
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            NSString *key = note.object;
            if (![key isKindOfClass:NSString.class]) return;
            BOOL strip = [key isEqual:@"display.eye"] || [key isEqual:@"display.post"];
            if (!strip && !observed[key]) return;
            refreshElement(key);
            if (strip) configureStrip(page);
            for (UIView *view in observed[key].allObjects) apply(view, key);
        }];
}
