#import "../Runtime.h"

static NSMutableDictionary<NSString *, NSHashTable<UIView *> *> *observed;
static char savedAlpha;

static void apply(UIView *view, NSString *key) {
    NSNumber *prior = objc_getAssociatedObject(view, &savedAlpha);
    if (LTEnabled(key)) {
        if (!prior) objc_setAssociatedObject(view, &savedAlpha, @(view.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (view.alpha != 0) view.alpha = 0;
    } else if (prior) {
        view.alpha = prior.doubleValue;
        objc_setAssociatedObject(view, &savedAlpha, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void bind(NSString *cls, NSString *event, NSString *getter, NSString *key) {
    if (!observed[key]) observed[key] = [NSHashTable weakObjectsHashTable];
    BOOL found = LTMethod(NSClassFromString(cls), NSSelectorFromString(event), "v16@0:8") != NULL;
    LTRecord(key, found ? 0 : -1);
    if (!found) return;
    LTAfter(cls, event, ^(id owner) {
        UIView *view = getter ? LTObject(owner, getter) : owner;
        if (![view isKindOfClass:UIView.class]) return;
        if (![observed[key] containsObject:view]) {
            [observed[key] addObject:view];
            LTRecord(key, 1);
        }
        apply(view, key);
    });
}

void LTInstallElements(void) {
    observed = [NSMutableDictionary dictionary];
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
    bind(@"TTKFeedTakoEntranceButton", @"layoutSubviews", nil, @"hide.tako");
    bind(@"TTKPendantView", @"didMoveToSuperview", nil, @"hide.pendant");
    for (NSString *key in @[@"voiceCallButton", @"videoCallButton"]) {
        bind(@"AWEIMChatRoomSingleChatTitleComponent", @"chatRoomDidLayout", key, @"chat.calls");
    }
    bind(@"AWEIMChatRoomSingleChatTitleComponent", @"chatRoomDidLayout", @"starredButton", @"chat.star");
    bind(@"AWEIMChatNoticeSuggestedStickersHandler", @"p_showChatNotice", @"view", @"chat.stickers");
    bind(@"TTKCommentEmoticonsBar", @"layoutSubviews", nil, @"comments.hideEmoji");
    [NSNotificationCenter.defaultCenter addObserverForName:@"LTOptionChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            NSString *key = note.object;
            for (UIView *view in observed[key].allObjects) apply(view, key);
        }];
}
