#pragma once
#import <Foundation/Foundation.h>
#import "../API/Version.h"
#import "../Appearance/Accent.h"
#import "../Chat/Receipts.h"
#import "../Chat/StreakWindow.h"
#import "../Comments/ReplyState.h"
#import "../Feed/Locations.h"
#import "../Feed/Refresh.h"
#import "../Feed/Rules.h"
#import "../Glass/ScrollGeometry.h"
#import "../Glass/TabMotion.h"
#import "../Limits/Budget.h"
#import "../Post/ExternalLinks.h"
#import "../Post/Filenames.h"
#import "../Post/Formats.h"
#import "../Privacy/TabAccess.h"
#import "../Region.h"
#import "../Stories/Seen.h"
#import "../Voice/Clip.h"

// Only synthetic inputs. These checks cover decisions made locally, not the
// presence of a TikTok integration point or the outcome of a server request.
static inline NSDictionary<NSString *, NSNumber *> *LTAlgorithmChecks(void) {
    NSMutableDictionary<NSString *, NSNumber *> *checks = [NSMutableDictionary dictionary];
    LTFeedRules ads = {.hideAds = true};
    checks[@"feed.ads"] = @((BOOL)(LTShouldHide(ads, (LTFeedPost){.advertisement = true}) &&
        LTShouldHide(ads, (LTFeedPost){.shopAd = true}) && LTShouldHide(ads, (LTFeedPost){.rewardAd = true}) &&
        !LTShouldHide(ads, (LTFeedPost){0})));
    ads.keepChatPosts = true;
    checks[@"feed.shared"] = @((BOOL)!LTShouldHide(ads, (LTFeedPost){.advertisement = true, .sharedInChat = true}));
    LTFeedRules words = {.keywords = "тест\r\nлето"};
    checks[@"feed.words"] = @((BOOL)(LTShouldHide(words, (LTFeedPost){.caption = "это лето"}) &&
        !LTShouldHide(words, (LTFeedPost){.caption = "зима"})));
    LTFeedRules authors = {.authors = "@demo"};
    checks[@"feed.authors"] = @((BOOL)(LTShouldHide(authors, (LTFeedPost){.username = "demo"}) &&
        !LTShouldHide(authors, (LTFeedPost){.username = "demoother"})));
    LTFeedRules countries = {.countries = "de\nfr", .onlySelected = true};
    checks[@"feed.countries"] = @((BOOL)(LTShouldHide(countries, (LTFeedPost){.country = "es"}) &&
        !LTShouldHide(countries, (LTFeedPost){.country = "de"})));
    LTFeedRules range = {.after = 100, .before = 200, .minSeconds = 5, .maxSeconds = 30};
    checks[@"feed.ranges"] = @((BOOL)(LTShouldHide(range, (LTFeedPost){.published = 200}) &&
        LTShouldHide(range, (LTFeedPost){.seconds = 31}) &&
        !LTShouldHide(range, (LTFeedPost){.published = 100, .seconds = 30})));
    checks[@"feed.reposts"] = @((BOOL)(LTRepostByOther(@"1", @2) && !LTRepostByOther(@1, @"1")));
    checks[@"feed.refresh"] = @((BOOL)(LTFeedPullDirection(2, 20, false, false) &&
        !LTFeedPullDirection(20, 2, false, false) && !LTInboxPullRelease(true, true, true, true, true)));

    LTBarLayout bar = LTBarGeometry(393, 83, 34, 5);
    LTBarLayout compact = LTScrollingBar(bar, 5);
    checks[@"glass.layout"] = @((BOOL)(bar.slot >= 44 && compact.slot >= 44 && compact.height >= 44 &&
        compact.width <= bar.width && fabs(2 * compact.left + compact.width - 393) < 0.001));
    LTTabIcon normal = LTTabIconBox(3, 60, 25, 20, 22), selected = LTTabIconBox(3, 60, 25, 32, 30);
    checks[@"glass.icons"] = @((BOOL)(normal.x == selected.x && normal.y == selected.y &&
        normal.width == selected.width && normal.height == selected.height && selected.width == 24));
    checks[@"glass.switch"] = @((BOOL)(LTCompleteSlide(3, 3, 1) && !LTCompleteSlide(3, 4, 1) &&
        !LTCompleteSlide(3, 3, 0) && LTBarPosition(0, 5, 1) == 4));
    checks[@"glass.visibility"] = @((BOOL)(LTTabVisibility(8, 3, 0, 0) == LTTabHide &&
        LTTabVisibility(0, 3, 1, 1) == LTTabRestore && LTTabVisibility(0, 3, 1, 0) == LTTabSkip));
    checks[@"glass.video"] = @((BOOL)(LTBarVideoExtension(0, 0, 393, 769, 393, 852, 83, 34) == 83 &&
        !LTBarVideoExtension(0, 0, 393, 600, 393, 852, 83, 34)));

    NSDictionary *locks = @{@"enabled": @YES, @"selected": @YES, @"entries": @[@"a"]};
    checks[@"chat.lock"] = @((BOOL)(LTNeedsChatLock(locks, @"a") && !LTNeedsChatLock(locks, @"b") &&
        LTNeedsChatLock(locks, nil)));
    checks[@"chat.session"] = @((BOOL)(LTChatSessionMatches(@"a", @"x", @"a", @"x") &&
        !LTChatSessionMatches(@"a", @"x", @"b", @"x") && !LTChatGraceValid(@10, 70, 60)));
    NSDictionary *rules = @{@"default": @(LTReadDefer), @"rules": @{@"a": @(LTReadOnReply)}};
    checks[@"chat.receipts"] = @((BOOL)(LTReadMode(rules, @"a") == LTReadOnReply &&
        LTReadMode(rules, @"b") == LTReadDefer));
    NSDictionary *entries = @{@"a": @{@"chat": @"a", @"end": @120},
                              @"b": @{@"chat": @"b", @"start": @105, @"end": @130}};
    checks[@"chat.streaks"] = @((BOOL)(!LTActiveStreaks(entries, locks, 100, 60).count &&
        LTActiveStreaks(entries, locks, 105, 60).firstObject == entries[@"b"] &&
        !LTActiveStreaks(entries, locks, 130, 60).count));
    LTTabAccess tab = {.granted = true};
    LTLeaveTab(&tab, 100, 60);
    BOOL retained = LTReturnToTab(&tab, 159, 60);
    LTLeaveTab(&tab, 160, 60);
    checks[@"privacy.tabs"] = @((BOOL)(retained && !LTReturnToTab(&tab, 220, 60)));

    checks[@"stories.expiry"] = @((BOOL)(LTStoryRemaining(@100, 101) == 86399 &&
        !LTStoryRemaining(@100, 86500) && !LTStoryRemaining(@100, 99)));
    checks[@"stories.seen"] = @((BOOL)(LTStoryVisitForItem(@"a", @"x", @"a", @"x", YES, YES) == LTStoryVisitCurrent &&
        LTStoryVisitForItem(@"b", @"x", @"a", @"x", YES, NO) == LTStoryVisitHidden &&
        LTStoryVisitForItem(@"a", @"y", @"a", @"x", NO, NO) == LTStoryVisitNew));
    checks[@"voice.clip"] = @((BOOL)(fabs(LTClipDuration((LTClip){1, 5, 2, 2}, 6) - 2.18) < 0.001 &&
        !LTClipDuration((LTClip){1, 5, 2, 2}, 4)));
    checks[@"voice.size"] = @((BOOL)(LTVoiceClipboardSize(16777216) && !LTVoiceClipboardSize(16777217) &&
        !LTVoiceClipboardSize(0)));
    checks[@"region.mode"] = @((BOOL)([LTRegionAdjusted(@"RUS", LTRegionRussia, @"fr") isEqual:@"FR"] &&
        [LTRegionAdjusted(@"DE", LTRegionRussia, @"fr") isEqual:@"DE"] &&
        [LTRegionAdjusted(@"RU", LTRegionOff, @"fr") isEqual:@"RU"]));
    checks[@"region.flag"] = @((BOOL)([LTRegionFlag(@"de") isEqual:@"🇩🇪"] && !LTRegionFlag(@"123")));

    size_t total = 2, waits = 0;
    checks[@"comments.pages"] = @((BOOL)(LTReplyPage(true, 2, 2, &total, &waits) == LTPageScroll &&
        LTReplyPage(true, 2, 2, &total, &waits) == LTPageWait &&
        LTReplyPage(true, 2, 4, &total, &waits) == LTPageScan && total == 4 && waits == 0));
    checks[@"comments.replies"] = @((BOOL)(LTReplyPending(1, 1, 10, 11) && !LTReplyPending(1, 2, 10, 11) &&
        !LTReplyPending(1, 1, 10, 13) && !LTReplySkipEmpty(0, 0, true)));
    const unsigned char movie[] = {0, 0, 0, 12, 'f', 't', 'y', 'p', 'm', 'p', '4', '2'};
    const char *extension = LTMediaExtension(LTVideo, movie, sizeof movie);
    checks[@"media.format"] = @((BOOL)(extension && !strcmp(extension, "mp4") &&
        !LTMediaExtension(LTImage, movie, sizeof movie) && !LTMediaExtension(LTVideo, movie, 8)));
    checks[@"media.filename"] = @((BOOL)([LTPostName(@"@demo", @"a/b") isEqual:@"demo-a-b"] &&
        [LTExportName(@"demo", 1, 3, @"jpg") isEqual:@"demo-002.jpg"]));
    checks[@"links.routes"] = @((BOOL)(LTDirectWebLink(@"https://example.invalid/article") &&
        !LTDirectWebLink(@"https://example.invalid/login") && !LTDirectWebLink(@"https://example.invalid/p?q=1")));
    checks[@"links.frames"] = @((BOOL)(LTExternalFrames(YES, NO, NO) && !LTExternalFrames(NO, YES, YES) &&
        !LTExternalFrames(YES, YES, NO)));

    LTUsage usage = {0};
    LTBudget cap = {.posts = 1};
    LTCredit(&usage, true, 1);
    LTCredit(&usage, false, 120);
    checks[@"app.limits"] = @((BOOL)(usage.used.seconds == 1 && LTCanWatch(usage, cap, false) &&
        !LTCanWatch(usage, cap, true)));
    checks[@"app.accent"] = @((BOOL)(LTBrandRGB(254.0 / 255, 44.0 / 255, 85.0 / 255) &&
        !LTBrandRGB(1, 0, 0)));
    checks[@"app.version"] = @((BOOL)(LTNewer("1.10.0", "1.9.9") && !LTNewer("1.9.9", "1.10.0") &&
        !LTNewer("1.010.0", "1.9.9")));
    return checks.copy;
}
