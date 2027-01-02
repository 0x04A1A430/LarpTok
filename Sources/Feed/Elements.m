#import "../Runtime.h"
#import "../Runtime/Visibility.h"
#import "Tako.h"

static NSMutableDictionary<NSString *, NSHashTable<UIView *> *> *observed;
static NSMutableSet<NSString *> *enabledKeys;
static char savedAlpha, savedHidden;
static BOOL collapsed;
static NSHashTable<UIViewController *> *stripPages;
static NSArray<Class> *stripHosts;
static char stripKey;

extern UIButton *LTFeedPostButton(UIViewController *page);

static void apply(UIView *view, NSString *key) {
    NSNumber *prior = objc_getAssociatedObject(view, &savedAlpha);
    NSNumber *priorHidden = objc_getAssociatedObject(view, &savedHidden);
    if ([enabledKeys containsObject:key] || [key isEqualToString:@"hide.userSuggestions"] ||
        (collapsed && [key hasPrefix:@"hide."])) {
        // Hiding as well as fading lets arranged subviews collapse and lets
        // elements above move into the freed vertical space.
        if (!priorHidden)
            objc_setAssociatedObject(view, &savedHidden, @(view.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!view.hidden) view.hidden = YES;
        // A reused cell or entrance animation can replace our zero with a new native alpha.
        if (!prior || view.alpha != 0)
            objc_setAssociatedObject(view, &savedAlpha, @(view.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (view.alpha != 0) view.alpha = 0;
    } else {
        if (prior) {
            if (view.alpha == 0) view.alpha = prior.doubleValue;
            objc_setAssociatedObject(view, &savedAlpha, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (priorHidden) {
            if (view.hidden) view.hidden = priorHidden.boolValue;
            objc_setAssociatedObject(view, &savedHidden, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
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

// Suggested-people surfaces stay off unconditionally, independent of the toggle.
static void forceNoFlag(Class cls, NSString *getter) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(cls, sel, "B16@0:8");
    LTRecord([@"hide.userSuggestions" stringByAppendingFormat:@".%@", getter], method ? 0 : -1);
    if (!method) return;
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^BOOL(id owner) {
        (void)owner;
        return NO;
    }), method_getTypeEncoding(method));
}

static void bindFeedExtras(void) {
    // The shared banner and anchor containers also carry safety notices.
    // Only track the individual optional components, including late-loaded views.
    NSDictionary<NSString *, NSString *> *components = @{
        @"TTKFeedReferralStandardBannerElement": @"hide.referral",
        @"TTKFeedSearchRSBannerElement": @"hide.searchSuggestions",
        @"TTKFeedVideoGiftBannerElement": @"hide.giftBanners",
        @"TTKFeedVideoGiftBagBannerElement": @"hide.giftBanners",
        @"TTKFeedInterestFeedbackLeftButtonElement": @"hide.interestFeedback",
        @"TTKFeedDualButtonsUserSuggestionElement": @"hide.userSuggestions",
        @"TTKFeedInteractionCardInsertUserRecommendElement": @"hide.userSuggestions",
        @"TTKFeedInteractionCardInsertHomeScreenIconGuideElement": @"hide.homeGuide",
        @"TTKPlayInteractionProductTileElement": @"hide.productTiles"
    };
    for (NSString *name in components) {
        bind(name, @"componentViewDidLoad", @"viewIfLoaded", components[name]);
        bind(name, @"containerWillDisplay", @"viewIfLoaded", components[name]);
    }
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *interest = @"TTKFeedInterestFeedbackLeftButtonElement";
    NSString *social = @"AWEPlayInteractionSocialMaFTagElement";
    for (NSString *name in @[social, @"TTKFeedDualButtonsUserSuggestionElement", interest]) {
        NSString *key = [name isEqual:interest] ? @"hide.interestFeedback" : @"hide.userSuggestions";
        if ([name isEqualToString:@"TTKFeedDualButtonsUserSuggestionElement"])
            forceNoFlag(NSClassFromString(name), @"requestMountView");
        else
            LTOverrideFlag(NSClassFromString(name), @"requestMountView", key, NO, prefs);
        bind(name, @"mountStateDidUpdate", @"viewIfLoaded", key);
    }
    forceNoFlag(NSClassFromString(@"TTKFeedUserRecommendCardComponent"), @"shouldRegister");
    for (NSString *event in @[@"updateTagView", @"candidateElementDidAddToDisplaySlot"]) {
        for (NSString *getter in @[@"tagView", @"hybridTagView", @"standardTagContainer"])
            bind(social, event, getter, @"hide.userSuggestions");
    }
    for (NSString *event in @[@"_refreshUI", @"p_refreshStandardButtonUI"])
        bind(interest, event, @"viewIfLoaded", @"hide.interestFeedback");
    for (NSString *name in @[@"TTKPlayInteractionProductTileLynxView", @"TTKPlayInteractionProductTileNativeView"])
        bind(name, @"onShowing", nil, @"hide.productTiles");
    for (NSString *name in @[@"TTKFeedContainerLeftPanGuideView", @"TTKFeedPinchToClearModeGuideView",
                             @"TTKFeedLongPressPanelMoveTipView", @"TTKFeedShareMoveTipView"])
        bind(name, @"layoutSubviews", nil, @"hide.gestureHints");
}

static BOOL collaboratorClass(NSString *name) {
    NSString *lower = name.lowercaseString;
    for (NSString *word in @[@"collab", @"coauthor", @"cocreator", @"contributor", @"avatarstack", @"creatorstack"]) {
        if ([lower containsString:word]) return YES;
    }
    return NO;
}

static char hideScheduledKey;

static void hideCollaborators(UIView *root) {
    if (![root isKindOfClass:UIView.class] || !root.window || !NSThread.isMainThread) return;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (pending.count && visited++ < 180) {
        UIView *view = pending.firstObject;
        [pending removeObjectAtIndex:0];
        if (view != root && collaboratorClass(NSStringFromClass(view.class) ?: @"")) {
            if (!view.hidden) view.hidden = YES;
            continue;
        }
        if (pending.count < 120) [pending addObjectsFromArray:view.subviews];
    }
}

static void scheduleCollaboratorHiding(id owner) {
    if (!owner || !NSThread.isMainThread) return;
    UIView *root = LTObject(owner, @"viewIfLoaded");
    if (![root isKindOfClass:UIView.class]) root = [owner isKindOfClass:UIView.class] ? owner : nil;
    if (!root || !root.window) return;
    if (objc_getAssociatedObject(root, &hideScheduledKey)) return;
    objc_setAssociatedObject(root, &hideScheduledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weak = root;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        UIView *target = weak;
        if (!target) return;
        objc_setAssociatedObject(target, &hideScheduledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!target.window || !NSThread.isMainThread) return;
        @try {
            hideCollaborators(target);
        } @catch (__unused NSException *error) {}
    });
}

static void __attribute__((unused)) bindCollaboratorHiding(void) {
    for (NSString *name in @[@"AWEPlayInteractionAuthorElement", @"AWEPlayInteractionDescriptionElement"]) {
        for (NSString *event in @[@"componentViewDidLoad", @"containerWillDisplay", @"mountStateDidUpdate",
                                  @"didMoveToWindow"])
            LTAfter(name, event, ^(id owner) { scheduleCollaboratorHiding(owner); });
    }
    LTAfter(@"TTKAwemeListCollectionViewCell", @"didMoveToWindow", ^(id owner) {
        scheduleCollaboratorHiding(owner);
    });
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
    if (!view.window) return;
    UIStackView *strip = objc_getAssociatedObject(controller, &stripKey);
    if (strip && strip.superview != view) {
        [strip removeFromSuperview];
        objc_setAssociatedObject(controller, &stripKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        strip = nil;
    }
    if (!strip) {
        // The home container already owns a strip above the horizontal tab pager.
        for (UIViewController *parent = controller.parentViewController; parent; parent = parent.parentViewController) {
            for (Class cls in stripHosts) if ([parent isKindOfClass:cls]) return;
        }
        [stripPages addObject:controller];
    }
    BOOL eye = [enabledKeys containsObject:@"display.eye"], post = [enabledKeys containsObject:@"display.post"];
    if (!eye && collapsed) toggleOverlay(NO);
    if (!strip && (eye || post)) {
        strip = [UIStackView new];
        strip.axis = UILayoutConstraintAxisVertical;
        strip.spacing = 4;
        strip.translatesAutoresizingMaskIntoConstraints = NO;
        [view addSubview:strip];
        UILayoutGuide *guide = [view isKindOfClass:UIScrollView.class]
            ? ((UIScrollView *)view).frameLayoutGuide : view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [strip.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-6],
            [strip.topAnchor constraintEqualToAnchor:guide.topAnchor constant:54]
        ]];
        for (int i = 0; i < 2; i++) {
            UIButton *button = i ? LTFeedPostButton(controller) : [UIButton buttonWithType:UIButtonTypeCustom];
            if (!i) {
                button.tintColor = UIColor.whiteColor;
                button.backgroundColor = [UIColor colorWithWhite:0 alpha:0.23];
                button.layer.cornerRadius = 22;
            }
            button.accessibilityLabel = i ? LTTitle(@"Действия с постом", @"Post actions")
                                          : LTTitle(@"Видимость интерфейса", @"Show or hide interface");
            [button setImage:[UIImage systemImageNamed:i ? @"arrow.down" : @"eye.slash"] forState:UIControlStateNormal];
            if (!i) {
                [button setImage:[UIImage systemImageNamed:@"eye"] forState:UIControlStateSelected];
                [button addAction:[UIAction actionWithHandler:^(UIAction *action) {
                    toggleOverlay(!collapsed);
                    [(UIButton *)action.sender setSelected:collapsed];
                }] forControlEvents:UIControlEventTouchUpInside];
            }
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
    if (!strip.hidden && view.subviews.lastObject != strip) [view bringSubviewToFront:strip];
}

static void attachLoadedStrips(UIViewController *owner, NSUInteger depth) {
    if (!depth || !owner.viewIfLoaded.window) return;
    for (Class cls in stripHosts) {
        if (![owner isKindOfClass:cls]) continue;
        configureStrip(owner);
        break;
    }
    for (UIViewController *child in owner.childViewControllers) attachLoadedStrips(child, depth - 1);
    attachLoadedStrips(owner.presentedViewController, depth - 1);
}

static void bindStrips(NSString *root) {
    stripPages = NSHashTable.weakObjectsHashTable;
    NSMutableArray *hosts = [NSMutableArray array];
    for (NSString *name in @[root, @"AWENewAwemeDetailTableViewController",
                             @"AWENewFeedTableViewController", @"TTKFeedLandScapeTableViewCellViewController"]) {
        Class cls = NSClassFromString(name);
        if (![cls isSubclassOfClass:UIViewController.class]) continue;
        [hosts addObject:cls];
        LTAfter(name, @"viewDidLayoutSubviews", ^(UIViewController *owner) { configureStrip(owner); });
        SEL appear = @selector(viewDidAppear:);
        Method method = LTMethod(cls, appear, "v20@0:8B16");
        if (!method) continue;
        void (*original)(id, SEL, BOOL) = (void *)method_getImplementation(method);
        class_replaceMethod(cls, appear, imp_implementationWithBlock(^(UIViewController *owner, BOOL animated) {
            original(owner, appear, animated);
            configureStrip(owner);
        }), method_getTypeEncoding(method));
    }
    stripHosts = hosts.copy;
    // The first page may already be visible when lazy installation completes.
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            if (window.isKeyWindow) attachLoadedStrips(window.rootViewController, 16);
    }
}

static void refreshElement(NSString *key) {
    if (LTEnabled(key)) [enabledKeys addObject:key];
    else [enabledKeys removeObject:key];
}

extern void LTInstallTakoReplies(void);

// A recycled or server-configured entrance may bypass the local eligibility check.
static void suppressTakoView(NSString *name) {
    Class cls = NSClassFromString(name);
    if (![cls isSubclassOfClass:UIView.class]) return;
    SEL hidden = @selector(setHidden:);
    Method method = LTMethod(cls, hidden, "v20@0:8B16");
    if (!method) return;
    void (*original)(id, SEL, _Bool) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, hidden, imp_implementationWithBlock(^(UIView *view, __unused _Bool flag) {
        original(view, hidden, true);
    }), method_getTypeEncoding(method));
    LTAfter(name, @"didMoveToWindow", ^(UIView *view) {
        if (view.window && !view.hidden) view.hidden = YES;
    });
}

// The above-avatar button in 48.3.0 still uses the former TikBot names.
// Leave async completion handlers untouched and hide the dedicated view as a fallback.
static void suppressTikBot(void) {
    Class rail = NSClassFromString(@"TTKPlayInteractionTikBotElement");
    BOOL fixed = LTTakoFlag(rail, @"p_shouldShowTikbotButtonStatic", NO);
    BOOL dynamic = LTTakoFlag(rail, @"p_shouldShowtikBotButton", NO);
    BOOL helper = LTTakoPair(object_getClass(NSClassFromString(@"TTKFeedTikBotHelper")),
                             @"shouldShowTikBotButtonWithModel:context:");
    LTRecord(@"tako.rightRail", fixed && dynamic && helper ? 0 : -1);
    suppressTakoView(@"AWEFeedTikBotButton");
    Class search[] = {object_getClass(NSClassFromString(@"TTKSearchBotManager")),
                      NSClassFromString(@"AWESearchModuleServiceDowngrade_Default"),
                      NSClassFromString(@"AWESearchModuleServiceDowngradeImpl")};
    for (NSUInteger i = 0; i < sizeof(search) / sizeof(*search); i++) {
        LTTakoFlag(search[i], @"shouldShowTikBotEntranceForGeneralCondition", NO);
        LTTakoPost(search[i], @"shouldShowTikBotButtonWithModel:referString:playlistPreviousPage:");
    }
    LTTakoPair(object_getClass(NSClassFromString(@"TTKSmartSearchArchScheme")),
               @"isArchAskAISurfaceAllowedWithAwemeModel:interactionContext:");
    LTTakoPair(NSClassFromString(@"TTKSmartSearchArchTitlePanelBridge"),
               @"shouldShowAskAIFloatingEntryFor:awemeModel:");
    for (NSString *name in @[@"TTKSearchVisualSearchContentView", @"TTKSearchVSResultContentView"])
        LTTakoFlag(NSClassFromString(name), @"askAIEntryTabEnabled", NO);
}

void LTInstallTako(void) {
    suppressTikBot();
    BOOL service = LTTakoServiceGates(object_getClass(NSClassFromString(@"TikTokTakoService")));
    Class inner = NSClassFromString(@"TikTokTakoEntryInnerService");
    BOOL internal = LTTakoServiceGates(inner);
    LTTakoFlag(inner, @"shouldShowTakoPromptBubble", NO);
    LTRecord(@"tako.service", service || internal ? 0 : -1);

    Class targets[] = {object_getClass(NSClassFromString(@"TTKABTest")), NSClassFromString(@"ABTestCodeGen")};
    for (NSUInteger i = 0; i < sizeof(targets) / sizeof(*targets); i++) {
        for (NSString *flag in @[@"takoEntranceHideFeed", @"takoEntranceHideInbox", @"takoEntranceHideInFlow"])
            LTTakoFlag(targets[i], flag, YES);
        for (NSString *flag in @[@"takoFypIrecBubbleEnable", @"enableFeedShowTakoPromptBubble", @"takoIconTopTabEnable",
                                 @"enableCommentTakoPrompt", @"searchSugEnableTako", @"takoFeedEntranceContainerInfraPrewarmEnable"])
            LTTakoFlag(targets[i], flag, NO);
    }
    for (NSString *name in @[@"TTKFeedRightTakoElement", @"TTKFeedFYPBottomRightTakoEntranceComponent"]) {
        BOOL found = LTTakoPost(NSClassFromString(name), @"shouldShowTakoEntranceWithAwemeModel:referString:playlistPreviousPage:");
        LTRecord(name, found ? 0 : -1);
    }
    LTTakoGate(NSClassFromString(@"FeedTabCornerTakoItem"), @"canShowWithPosition:", "B24@0:8q16",
               ^_Bool(__unused id owner, __unused NSInteger position) { return false; });
    BOOL banner = LTTakoBanner(NSClassFromString(@"TTKFeedBannerTemplateView"), NSClassFromString(@"TTKFeedBannerTakoViewModel"));
    LTRecord(@"tako.banner", banner ? 0 : -1);
    LTTakoFlag(NSClassFromString(@"TTKFeedBannerTakoAppearHandler"), @"canDisplayBanner", NO);
    LTTakoFlag(NSClassFromString(@"TTKFeedDetailAskTakoComponent"), @"isComponentDiscoverable", NO);
    LTTakoContext(NSClassFromString(@"TTKFeedBottomBarTakoManager"), @"shouldShowTakoBottomBarWith:");
    LTTakoContext(NSClassFromString(@"TTKFeedBottomBarTakoManager"), @"shouldShowWithData:");
    LTTakoFlag(NSClassFromString(@"AWENoticeModuleService"), @"shouldShowTakoInboxEntrance", NO);
    LTTakoContext(NSClassFromString(@"TikTokTakoShareService"), @"shareTakoEntranceShouldShowWithContext:");
    LTTakoFlag(NSClassFromString(@"_TtC17TikTokShareBizExt29SharePanelTakoEntryPluginImpl"), @"shouldShowSharePanelTakoEntry", NO);
    LTTakoContext(NSClassFromString(@"_TtC26TikTokFeedLongPressImplExt32FeedLongPressTakoEntryPluginImpl"),
                  @"shareTakoEntranceShouldShowWithContext:");

    LTTakoFlag(NSClassFromString(@"AWEAwemeModel"), @"shouldShowTakoTag", NO);
    LTTakoContext(NSClassFromString(@"TTKSearchVisualSearchTagsManager"), @"enableTakoTagWithAweme:");
    LTTakoFlag(NSClassFromString(@"TTKVisualSearchTagContainerView"), @"enableTakoTagShowOnVisualScene", NO);
    LTTakoFlag(NSClassFromString(@"TTKVisualSearchTagContainerView"), @"shouldShowTakoBubbleFirstAtDefaultScene", NO);
    LTTakoFlag(NSClassFromString(@"AWESearchViewController"), @"shouldShowTakoButton", NO);
    LTTakoFlag(NSClassFromString(@"TTKGeneralSearchMiddleViewController"), @"takoEntranceEnable", NO);
    LTTakoFlag(NSClassFromString(@"AWESearchSugManager"), @"enableTakoSug", NO);
    LTTakoFlag(NSClassFromString(@"TTKSearchInnerAskTakoService"), @"shouldDisableAskTakoCard", YES);
    LTTakoFlag(object_getClass(NSClassFromString(@"TTKECSearchMiddleTakoEntryAdapter")), @"shouldUseTako", NO);
    LTTakoFlag(object_getClass(NSClassFromString(@"TikTokECPdpDataController")), @"canShowTakoEntry", NO);
    LTTakoFlag(NSClassFromString(@"TTKSearchVisualGeneralViewController"), @"shouldShowTakoInputView", NO);
    LTTakoFlag(NSClassFromString(@"TTKSearchVSResultViewController"), @"shouldEnableTakoBubbleController", NO);
    LTTakoFlag(NSClassFromString(@"TTKVisualSearchTagContainerView"), @"enableTakoTagShow", NO);
    for (NSString *flag in @[@"canShowTakoEntrance", @"p_canShowTakoEntrance", @"p_shouldShowFixedRightTakoEntrance",
                             @"shouldShowFloatingTakoEntrance"])
        LTTakoFlag(NSClassFromString(@"TTKSearchTabBar"), flag, NO);

    LTInstallTakoReplies();
    LTTakoContext(object_getClass(NSClassFromString(@"TTKCommentTakoGateHelper")), @"shouldShowTakoInCommentWithAweme:");
    LTTakoFlag(NSClassFromString(@"AWECommentListHeaderView"), @"shouldShowTakoSuggestText", NO);
    LTTakoFlag(NSClassFromString(@"_TtC17TikTokCommentImpl37TTKCommentListRowActionAskTakoHandler"),
               @"isBasicRequirementEnabled", NO);
    for (NSString *name in @[@"TTKFeedTakoEntranceButton", @"TTKTakoEntranceButton", @"TTKFeedDetailTakoButton",
                             @"TTKSearchTop1TakoCardView", @"TTKTakoSearchWaitListCardView", @"TTKSearchSugTakoTableViewCell",
                             @"_TtC16TikTokSearchImpl23SearchTakoSugBubbleView", @"_TtC16TikTokSearchImpl26SearchTakoSugWordsCardView",
                             @"_TtC16TikTokSearchImpl30SearchVisualSearchTakoCardView", @"_TtC16TikTokSearchImpl27SearchVisualTakoSuggestView",
                             @"_TtC19TikTokSearchImplExt26SearchTakoGradientCardView", @"_TtC16TikTokSearchImpl28SearchTakoA2UIInlineCardView",
                             @"TTKSearchKeyboardTakoEntranceView", @"TTKSearchSuspensionTakoEntranceView",
                             @"TTKSearchFixedRightTakoEntranceView", @"_TtC17TikTokCommentImpl24TTKCommentTakoPromptView",
                             @"_TtC19TikTokSearchImplExt29SearchTop1TakoEntryButtonView",
                             @"_TtC19TikTokSearchImplExt37VisualSearchAICardTakoEntryButtonView"])
        suppressTakoView(name);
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
    bind(root, @"viewDidLayoutSubviews", @"searchEntranceView", @"hide.search");
    bind(root, @"viewDidLayoutSubviews", @"MTLiveEntranceView", @"hide.live");
    bind(root, @"viewDidLayoutSubviews", @"tabControl", @"hide.tabs");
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
    bindStrips(root);
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            NSString *key = note.object;
            if (![key isKindOfClass:NSString.class]) return;
            BOOL strip = [key isEqual:@"display.eye"] || [key isEqual:@"display.post"];
            if (!strip && !observed[key]) return;
            refreshElement(key);
            if (strip) for (UIViewController *page in stripPages.allObjects) configureStrip(page);
            for (UIView *view in observed[key].allObjects) apply(view, key);
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:UIWindowScene.class]) continue;
                for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                    UIView *root = window.rootViewController.viewIfLoaded;
                    [root setNeedsLayout];
                    [root layoutIfNeeded];
                }
            }
        }];
}
