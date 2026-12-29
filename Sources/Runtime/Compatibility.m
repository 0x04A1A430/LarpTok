#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>

// The selectors and encodings mirror the installers. A leading + selects the metaclass.
// A matching signature says nothing about whether TikTok actually uses this path.
typedef struct {
    __unsafe_unretained NSString *key;
    const char *owner, *selector, *encoding;
} LTCheck;

static const LTCheck checks[] = {
    {@"feed.forYou.get", "TTKFeedDataResponseResult", "awemeList", "@16@0:8"},
    {@"feed.forYou.set", "TTKFeedDataResponseResult", "setAwemeList:", "v24@0:8@16"},
    {@"feed.following.get", "AWESmartFeedResponseModel", "mappedAwemeList", "@16@0:8"},
    {@"feed.following.inner", "_TtC14TikTokFeedImpl26FollowingFeedInnerResponse", "mappedAwemeList", "@16@0:8"},
    {@"feed.friends.get", "TTKFriendsFeedResponseModel", "mappedAwemeList", "@16@0:8"},
    {@"feed.profiles.get", "AWEUserPostsResponseModel", "awemes", "@16@0:8"},
    {@"feed.chat.set", "AWEIMFeedListDataController", "setDataSource:", "v24@0:8@16"},
    {@"feed.chat.index", "AWEIMFeedListDataController", "initialIndex", "q16@0:8"},
    {@"feed.chat.select", "AWEIMFeedListDataController", "setInitialIndex:", "v24@0:8q16"},
    {@"feed.chat.lazy", "AWEIMLazyFeedListDataController", "setDataSource:", "v24@0:8@16"},
    {@"ads.standard", "AWEAwemeModel", "isAds", "B16@0:8"},
    {@"ads.bidding", "AWEAwemeModel", "isBiddingAdVideo", "B16@0:8"},
    {@"ads.click", "AWEAwemeModel", "isCPCAd", "B16@0:8"},
    {@"ads.noAccount", "AWEAwemeModel", "isNoAccountAd", "B16@0:8"},
    {@"ads.soft", "AWEAwemeModel", "isSoftAds", "B16@0:8"},
    {@"ads.metadata", "AWEAwemeModel", "originAdInfo", "@16@0:8"},
    {@"feed.repost", "AWEAwemeModel", "isRepost", "B16@0:8"},
    {@"feed.photo", "AWEAwemeModel", "isPhotoClip", "B16@0:8"},
    {@"feed.live", "AWEAwemeModel", "isLive", "B16@0:8"},
    {@"feed.caption", "AWEAwemeModel", "descriptionString", "@16@0:8"},
    {@"feed.region", "AWEAwemeModel", "region", "@16@0:8"},
    {@"feed.media", "AWEAwemeModel", "video", "@16@0:8"},
    {@"feed.notice", "TTKPlayInteractionWarningElementView", "updateWarningElementView", "v16@0:8"},
    {@"feed.noticeLegacy", "AWEPlayInteractionWarningElementView", "updateContent:", "v24@0:8@16"},
    {@"region.store", "TTKStoreRegionService", "getStoreRegion", "@16@0:8"},
    {@"region.read", "TTKStoreRegionService", "storeRegion", "@16@0:8"},
    {@"region.local", "AWEACCI18NConfigImpl", "currentRegion", "@16@0:8"},
    {@"region.localeStore", "AWEACCI18NConfigImpl", "storeRegion", "@16@0:8"},
    {@"region.userStore", "AWEUserService", "getStoreRegionUpperCase", "@16@0:8"},
    {@"region.userCurrent", "AWEUserService", "getCurrentRegionUpperCase", "@16@0:8"},
    {@"region.cache", "TTKStoreRegionManager", "storeRegionFromCache", "@16@0:8"},
    {@"region.network", "TTKStoreRegionManager", "storeRegionFromTTNet", "@16@0:8"},
    {@"region.model", "TTKStoreRegionModel", "storeRegion", "@16@0:8"},
    {@"player.display", "TTKMediaVideoPlayerController", "containerDidFullyDisplayWithReason:", "v24@0:8q16"},
    {@"player.leave", "TTKMediaVideoPlayerController", "containerDidEndDisplaying", "v16@0:8"},
    {@"player.speed", "TTKMediaVideoPlayerController", "changeToSpeed:", "v24@0:8d16"},
    {@"player.pause", "TTKMediaVideoPlayerController", "pause", "B16@0:8"},
    {@"player.beforeLoop", "TTKMediaVideoPlayerController", "playerWillLoopPlaying:", "v24@0:8@16"},
    {@"player.loop", "TTKMediaVideoPlayerController", "playerDidLoopPlaying:", "v24@0:8@16"},
    {@"player.doubleTap", "TTKFeedInteractionPlayerContainerElement", "p_shouldDisableDoubleTapLike", "B16@0:8"},
    {@"glass.videoBottom", "TTKFeedInteractionPlayerContainerElement", "p_shouldReserveSmallDeviceBottomSpaceForViewportSize:", "B32@0:8{CGSize=dd}16"},
    {@"player.slide", "AWEFeedContainerViewController", "isTabSlideEnable", "B16@0:8"},
    {@"player.pip.started", "TTKFeedPictureInPictureComponent", "pip_serviceDidStart:", "v24@0:8@16"},
    {@"player.pip.failure", "TTKFeedPictureInPictureComponent", "pip_service:failedToStartWithError:", "v32@0:8@16@24"},
    {@"glass.layout", "TTKTabBar", "layoutSubviews", "v16@0:8"},
    {@"glass.window", "TTKTabBar", "didMoveToWindow", "v16@0:8"},
    {@"glass.selected", "TTKTabBarController", "selectedButtonType", "q16@0:8"},
    {@"glass.button", "TTKTabBarController", "buttonForType:", "@24@0:8q16"},
    {@"glass.tap", "TTKTabBarButton", "onTouchUpInside:", "v24@0:8@16"},
    {@"glass.select", "TTKTabBarButton", "setSelected:", "v20@0:8B16"},
    {@"glass.type", "TTKTabBarButton", "type", "q16@0:8"},
    {@"glass.icon", "TTKTabBarButtonDefaultContentView", "layoutSubviews", "v16@0:8"},
    {@"glass.extends", "+AWEFeedInteractionElementScreenAdaptor", "videoContainerExtendsUnderTabBar", "B16@0:8"},
    {@"glass.frame", "+AWEFeedInteractionElementScreenAdaptor", "getVideoContainerFrameNewStrategyWithModel:pageType:", "{CGRect={CGPoint=dd}{CGSize=dd}}32@0:8@16q24"},
    {@"glass.blur", "+AWEFeedInteractionElementScreenAdaptor", "p_dynamicLayoutFixedBottomBlurHeightForViewportWidth:pageScene:isLandscape:ignoringLandscapePlaybackSession:", "d40@0:8d16q24B32B36"},
    {@"glass.inboxBadge", "TTKTabBarInboxItem", "p_tryShowBadge:", "v24@0:8q16"},
    {@"glass.friendsBadge", "TTKTabBarFriendsItem", "p_tryShowBadge:totalInfo:", "v32@0:8q16@24"},
    {@"story.mark", "TTKStoryManager", "reportMarkRead:", "v24@0:8@16"},
    {@"story.retry", "TTKStoryManager", "retryReportMarkReadIfNeeded:", "v24@0:8@16"},
    {@"story.send", "TTKStoryManager", "_reportStoryRead:authorID:unlocked:retryCnt:", "v48@0:8@16@24@32q40"},
    {@"story.doubleTap", "TTKStoryFeedGestureManager", "onDoubleTap:", "v24@0:8@16"},
    {@"story.photo", "TTKStoryPhotoPlayerController", "progressControllerShouldBegin:", "B24@0:8@16"},
    {@"story.loop", "TTKStoryVideoPlayerControllerWrapper", "playerWillLoopPlaying:", "v24@0:8@16"},
    {@"story.restart", "TTKStoryVideoPlayerControllerWrapper", "restartPlay", "v16@0:8"},
    {@"comments.list", "TTKCommentPanelViewController", "listTableView", "@16@0:8"},
    {@"comments.post", "TTKCommentPanelViewController", "model", "@16@0:8"},
    {@"comments.replies.shouldExpand", "AWESubCommentFooterView", "shouldExpandWhenTapped", "B16@0:8"},
    {@"comments.replies.expand", "AWESubCommentFooterView", "accessibilityActivate", "B16@0:8"},
    {@"comments.replies.display", "AWESubCommentFooterView", "willDisplayWithCommentListManager:mainComment:", "v32@0:8@16@24"},
    {@"comments.replies.info", "AWESubCommentFooterView", "subCommentInfo", "@16@0:8"},
    {@"comments.list.get", "AWECommentResponseModel", "commentArray", "@16@0:8"},
    {@"comments.input.voice", "TTKCommentPanelFakeInputBarConfig", "showAudioButton", "B16@0:8"},
    {@"comments.input.photo", "TTKCommentPanelFakeInputBarConfig", "showPhotoButton", "B16@0:8"},
    {@"comments.input.sticker", "TTKCommentPanelFakeInputBarConfig", "showStickerIcon", "B16@0:8"},
    {@"voice.comments", "TTKCommentPanelFakeInputBarView", "didMoveToWindow", "v16@0:8"},
    {@"comments.input.refresh", "TTKCommentPanelFakeInputBarView", "updateWithConfig:", "v24@0:8@16"},
    {@"comments.text.limit", "+TTKCommentABCharacterLimit", "postCommentCharacterLimit", "Q16@0:8"},
    {@"comments.text.editor", "+TTKCommentInputLongCommentOptConfig", "maxInputLimit", "Q16@0:8"},
    {@"comments.replyPost", "+TTKCommentABAddAsPost", "isAddAsPostOn", "B16@0:8"},
    {@"comments.replyStory", "+TTKCommentABAddAsPost", "isAddAsStoryOn", "B16@0:8"},
    {@"comments.emoji", "AWECommentEmoticonsBarPresenter", "shouldShowMultiEmoji", "B16@0:8"},
    {@"comments.copy", "TTKCommentListRowActionCopyHandler", "handleAction", "v16@0:8"},
    {@"voice.chat", "_TtC17TikTokIMImplSwift18ChatInputStageView", "didMoveToWindow", "v16@0:8"},
    {@"voice.entrance", "AWEIMConfigManager", "isVoiceMessageEntranceEnabled", "B16@0:8"},
    {@"chat.streak", "AWEIMConfigManager", "enableStreak", "B16@0:8"},
    {@"chat.typing", "AWEIMConfigManager", "enableReportTypingIndicator", "B16@0:8"},
    {@"chat.pin", "AWEIMConfigManager", "enableSingleChatPinTop", "B16@0:8"},
    {@"chat.streak.update", "AWEIMChatRoomStreakComponent", "streakDidUpdate", "v16@0:8"},
    {@"chat.streak.tap", "AWEIMChatRoomStreakComponent", "didTapStreakView", "v16@0:8"},
    {@"chat.streak.group", "AWEIMChatRoomGroupChatTitleComponent", "streakUpdateWithModel:", "v24@0:8@16"},
    {@"chat.room", "AWEIMMessageBaseViewController", "conversation", "@16@0:8"},
    {@"chat.appear", "AWEIMMessageBaseViewController", "viewWillAppear:", "v20@0:8B16"},
    {@"chat.leave", "AWEIMMessageBaseViewController", "viewWillDisappear:", "v20@0:8B16"},
    {@"chat.identity", "AWEIMMessageConversation", "conversationID", "@16@0:8"},
    {@"chat.preview", "AWEIMInAppPushMessageModel", "needShowContent", "B16@0:8"},
    {@"chat.previewText", "AWEIMChatModel", "displayText", "@16@0:8"},
    {@"chat.notice", "TTKNoticeUnreadCountManager", "markReadNotice:", "v24@0:8q16"},
    {@"chat.entrance", "TTKNoticeUnreadCountManager", "markReadEntranceID:subEntranceKey:", "v32@0:8q16@24"},
    {@"chat.refresh", "TTKNoticeUnreadCountManager", "fetchInteractNotification:isLongConnectionRequest:", "v28@0:8@?16B24"},
    {@"chat.emoji.font", "+AWEIMMessageUI", "textFontForBigEmoji:", "@20@0:8B16"},
    {@"chat.emoji.bubble", "+AWEIMMessageUI", "shouldShowBigEmojisWithoutBubbleForMessage:", "B24@0:8@16"},
    {@"chat.emoji.candidate", "+AWEIMCoreMessageUtil", "awe_isBigEmojiCandidate:", "@24@0:8@16"},
    {@"profile.current", "+AWEUser", "currentUser", "@16@0:8"},
    {@"profile.switch", "TTKTabBarManager", "selectTabWithType:", "v24@0:8q16"},
    {@"profile.history", "TTKProfileViewsManager", "openProfileViews", "v16@0:8"},
    {@"profile.entry", "TTKProfileViewsManager", "profileViewsEntry", "@16@0:8"},
    {@"profile.authorized", "TTKProfileViewsViewModel", "isAuthorized", "B16@0:8"},
    {@"profile.historySettings", "TTKProfileViewsViewController", "handleSettingsTapped", "v16@0:8"},
    {@"profile.background.button", "TIKTOKProfileEditMainViewController", "profileBackgroundChangeButton", "@16@0:8"},
    {@"profile.background.edit", "TIKTOKProfileEditMainViewController", "p_didTapProfileBackgroundChangeButton", "v16@0:8"},
    {@"profile.background.flow", "TIKTOKProfileEditMainViewController", "p_runProfileBackgroundFlowWithBgInfo:sourceView:", "v32@0:8@16@24"},
    {@"profile.background.preview", "_TtC25TikTokProfilePlatformImpl31TTKProfileBackgroundCoordinator", "startEditFlowFrom:request:completion:", "v40@0:8@16@24@?32"},
    {@"media.draft", "AWEVideoDraftBoxCollectionViewCell", "cellModel", "@16@0:8"},
    {@"links.social", "TTKProfileSocialEntrancesComponent", "p_openUrlWithInAppBrowser:", "v24@0:8@16"},
    {@"links.sticker", "TTKAttributionLinkStickerDisplayHandler", "p_openURLWithUniversalLinkOrIAB:linkName:", "v32@0:8@16@24"},
    {@"settings.append", "AWEPluginManager", "p_appendPluginInstance:forIdentifier:", "v32@0:8@16@24"},
    {@"settings.init", "TTKSettingsBaseCellPlugin", "initWithPluginContext:", "@24@0:8@16"},
    {@"settings.create", "TTKSettingsBaseCellPlugin", "createSettingItemModel", "@16@0:8"},
    {@"settings.select", "TTKSettingsBaseCellPlugin", "didSelectItemAtIndex:", "v24@0:8q16"},
    {@"settings.item", "AWESettingItemModel", "initWithIdentifier:", "@24@0:8@16"},
    {@"settings.title", "AWESettingItemModel", "setTitle:", "v24@0:8@16"},
    {@"settings.cell", "AWESettingItemModel", "setCellType:", "v24@0:8q16"},
};

NSDictionary<NSString *, NSNumber *> *LTCompatibilityChecks(void) {
    const size_t count = sizeof(checks) / sizeof(*checks);
    NSMutableDictionary *results = [NSMutableDictionary dictionaryWithCapacity:count];
    for (size_t first = 0; first < count;) {
        const char *owner = checks[first].owner;
        size_t end = first + 1;
        while (end < count && !strcmp(owner, checks[end].owner)) end++;
        BOOL meta = owner[0] == '+';
        Class cls = objc_lookUpClass(owner + meta);
        if (meta && cls) cls = object_getClass(cls);
        // class_getInstanceMethod can invoke a dynamic method resolver on a miss.
        // Inspect registered methods only, taking the nearest override first.
        size_t missing = end - first;
        for (Class c = cls; c && missing && class_isMetaClass(c) == meta; c = class_getSuperclass(c)) {
            unsigned int n = 0;
            Method *methods = class_copyMethodList(c, &n);
            for (unsigned int j = 0; j < n && missing; j++) {
                const char *name = sel_getName(method_getName(methods[j]));
                for (size_t i = first; i < end; i++) {
                    const LTCheck *check = &checks[i];
                    if (strcmp(name, check->selector) || results[check->key]) continue;
                    const char *actual = method_getTypeEncoding(methods[j]);
                    // LTLongCommentLimit accepts both signed and unsigned 64-bit counts.
                    BOOL signedLimit = actual && !strcmp(check->encoding, "Q16@0:8") &&
                        !strcmp(actual, "q16@0:8") && [check->key hasPrefix:@"comments.text."];
                    results[check->key] = signedLimit || (actual && !strcmp(actual, check->encoding)) ? @1 : @-3;
                    missing--;
                    break;
                }
            }
            free(methods);
        }
        for (size_t i = first; i < end; i++)
            if (!results[checks[i].key]) results[checks[i].key] = cls ? @-2 : @-1;
        first = end;
    }
    return results.copy;
}
