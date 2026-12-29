#import "../Sources/Feed/Removed.h"
#import "../Sources/Feed/PostSignals.h"
#import "../Sources/Feed/Adapter.m"
#include <assert.h>

static NSInteger hiddenCount, examinedCount, reportCalls;
void LTRecord(NSString *key, NSInteger amount) { (void)key; (void)amount; }
void LTFeedReport(NSInteger examined, NSInteger hidden) { reportCalls++; examinedCount += examined; hiddenCount += hidden; }

@interface LTFeedFixture : NSObject
@property(nonatomic, copy) NSString *userID, *repostFeedRecallUserID, *itemID;
@property(nonatomic, copy) NSString *recentRepostedUid, *repostedItemId;
@property(nonatomic, copy) NSString *appID, *appName, *openURL, *deepLink;
@property(nonatomic, copy) NSArray *i18nAnchors;
@property(nonatomic, copy) NSArray *actions;
@property(nonatomic, copy) NSString *schema, *webURL;
@property(nonatomic, strong) LTFeedFixture *adLinkModel;
@property(nonatomic, copy) NSArray *hybridLabels;
@property(nonatomic, strong) LTFeedFixture *i18nAnchorsExtras, *tips, *panelTopDisclosureLabel;
@property(nonatomic, copy) NSString *keyID, *displayText;
@property(nonatomic, strong) LTFeedFixture *upvoteReason, *linkModel;
@property(nonatomic) _Bool isRepost, appStoreEnabled;
@property(nonatomic) _Bool isAds, isBiddingAdVideo, isCPCAd, isNoAccountAd, isSoftAds, isAdsOrPseudoAds;
@property(nonatomic, strong) LTFeedFixture *originAdInfo;
@property(nonatomic) _Bool isVSA, hasProductsOfVSA;
@property(nonatomic, strong) id rewardADData;
@property(nonatomic) int64_t userId, itemId;
@end
@implementation LTFeedFixture @end

@interface AWEAwemeModel : LTFeedFixture
@property(nonatomic, copy) NSString *descriptionString;
@end
@implementation AWEAwemeModel @end

@interface LTPageFixture : NSObject
@property(nonatomic, strong) NSMutableArray *awemeList;
@end
@implementation LTPageFixture @end

@interface LTFollowingFixture : NSObject
@property(nonatomic, copy) NSArray *mappedAwemeList;
@end
@implementation LTFollowingFixture @end

@interface LTRecursivePost : AWEAwemeModel
@property(nonatomic, weak) LTFollowingFixture *page;
@property(nonatomic) NSInteger reads;
@end
@implementation LTRecursivePost
- (NSString *)descriptionString {
    self.reads++;
    if (self.reads < 2) (void)self.page.mappedAwemeList;
    return @"second";
}
@end

static void checkRuleChanges(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    [prefs registerDefaults:@{@"larptok.feed.enabled":@YES, @"larptok.feed.words":@"first"}];
    observeRuleChanges();
    assert(installResponse(@"LTFollowingFixture", @"mappedAwemeList", @"feed.following"));
    LTFollowingFixture *page = [LTFollowingFixture new];
    AWEAwemeModel *a = [AWEAwemeModel new], *b = [AWEAwemeModel new];
    a.descriptionString = @"first";
    b.descriptionString = @"second";
    page.mappedAwemeList = @[a, b];
    assert([page.mappedAwemeList isEqual:@[b]]);
    flushStats();
    NSInteger previous = hiddenCount;
    NSInteger examined = examinedCount;
    AWEAwemeModel *c = [AWEAwemeModel new];
    page.mappedAwemeList = @[a, b, c];
    assert(([page.mappedAwemeList isEqual:@[b, c]]));
    flushStats();
    assert(hiddenCount == previous && examinedCount == examined + 1);
    [prefs registerDefaults:@{@"larptok.feed.words":@"second"}];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTFeedRulesChanged" object:nil];
    assert(([page.mappedAwemeList isEqual:@[a, c]]));
    flushStats();
    assert(hiddenCount == previous);
    // A longer list with a different prefix is a replacement page.
    page.mappedAwemeList = @[b, a, c, [AWEAwemeModel new]];
    assert(page.mappedAwemeList.count == 3 && page.mappedAwemeList.firstObject == a);
    flushStats();
    assert(hiddenCount == previous + 1 && examinedCount == examined + 5);
    LTRecursivePost *nested = [LTRecursivePost new];
    nested.page = page;
    page.mappedAwemeList = @[nested];
    assert(!page.mappedAwemeList.count && nested.reads == 1);
    flushStats();
    assert(hiddenCount == previous + 2 && examinedCount == examined + 6);
}

static void checkAdPage(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    LTRegisterFeedLocations(prefs);
    [prefs registerDefaults:@{@"larptok.feed.ads":@YES, @"larptok.feed.enabled":@NO}];
    assert(installResponse(@"LTPageFixture", @"awemeList", @"feed.forYou"));
    LTPageFixture *page = [LTPageFixture new];
    SEL setter = @selector(setAwemeList:);
    original = (LTListSetter)class_getMethodImplementation(LTPageFixture.class, setter);
    AWEAwemeModel *first = [AWEAwemeModel new], *last = [AWEAwemeModel new], *ad = [AWEAwemeModel new];
    ad.isCPCAd = YES;
    NSMutableArray *backing = [NSMutableArray arrayWithObject:first];
    setList(page, setter, backing);
    [page.awemeList addObject:ad];
    assert(page.awemeList == backing && page.awemeList.count == 2);
    [page.awemeList addObject:last];
    for (id post in backing) {
        assert(page.awemeList == backing && [page.awemeList containsObject:post]);
    }
    assert(page.awemeList.lastObject == last && backing.count == 3);
    assert(page.awemeList.firstObject == first);
    AWEAwemeModel *shop = [AWEAwemeModel new], *reward = [AWEAwemeModel new];
    shop.isVSA = YES;
    shop.hasProductsOfVSA = YES;
    reward.originAdInfo = [LTFeedFixture new];
    reward.originAdInfo.rewardADData = [NSObject new];
    AWEAwemeModel *organic = [AWEAwemeModel new];
    organic.hasProductsOfVSA = YES;
    organic.originAdInfo = [LTFeedFixture new];
    organic.originAdInfo.rewardADData = NSNull.null;
    [backing addObjectsFromArray:@[shop, organic, reward]];
    setList(page, setter, backing);
    assert(([page.awemeList isEqual:@[first, last, organic]]));
    assert(backing.count == 6 && reportCalls == 0);
    flushStats();
    assert(hiddenCount == 3 && examinedCount == 7 && reportCalls == 1);
}

static void checkBatch(void) {
    NSInteger previous = hiddenCount, examined = examinedCount, reports = reportCalls;
    dispatch_apply(100, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t i) {
        queueStats(i % 2 ? @"feed.following" : @"feed.forYou", 2, @{@"total":@1, @"ads":@1});
    });
    assert(reportCalls == reports);
    assert([pendingLocations[@"feed.following"] integerValue] == 50);
    assert([pendingLocations[@"feed.forYou"] integerValue] == 50);
    assert([pendingReasons[@"ads"] integerValue] == 100);
    flushStats();
    assert(reportCalls == reports + 1 && hiddenCount == previous + 100 && examinedCount == examined + 200);
}

static void checkFeedSignals(void) {
    assert(!LTFeedAdvertisement(nil) && !LTFeedAdvertisement([NSObject new]));
    LTFeedFixture *organic = [LTFeedFixture new];
    organic.originAdInfo = [LTFeedFixture new];
    organic.isAdsOrPseudoAds = YES;
    assert(!LTFeedAdvertisement(organic));
    for (NSString *flag in @[@"isAds", @"isBiddingAdVideo", @"isCPCAd", @"isNoAccountAd", @"isSoftAds"]) {
        LTFeedFixture *sponsored = [LTFeedFixture new];
        [sponsored setValue:@YES forKey:flag];
        assert(LTFeedAdvertisement(sponsored));
        [sponsored setValue:@NO forKey:flag];
        assert(!LTFeedAdvertisement(sponsored));
    }

    LTFeedFixture *item = [LTFeedFixture new], *author = [LTFeedFixture new];
    author.userID = @"23";
    item.hybridLabels = @[[[NSAttributedString alloc] initWithString:@"Автор\u00a0получает\nКОМИССИЮ."]];
    assert(LTCommissionPost(item));
    item.hybridLabels = @[@"Commission", NSNull.null, @"Creator earns a commission?"];
    assert(!LTCommissionPost(item));
    item.i18nAnchorsExtras = [LTFeedFixture new];
    item.i18nAnchorsExtras.tips = [LTFeedFixture new];
    item.i18nAnchorsExtras.tips.keyID = @"creator_commission_label";
    assert(LTCommissionPost(item));
    item.i18nAnchorsExtras.tips = nil;
    item.i18nAnchorsExtras.panelTopDisclosureLabel = [LTFeedFixture new];
    item.i18nAnchorsExtras.panelTopDisclosureLabel.displayText = @"Creator may earn commission";
    assert(LTCommissionPost(item));
    item.repostFeedRecallUserID = @"23";
    assert(!LTFeedRepost(item, author));
    item.repostFeedRecallUserID = @"24";
    assert(LTFeedRepost(item, author));
    item.repostFeedRecallUserID = @"0";
    item.upvoteReason = [LTFeedFixture new];
    item.itemID = @"432";
    item.upvoteReason.itemId = 432;
    item.upvoteReason.userId = 24;
    assert(!LTFeedRepost(item, author));
    item.isRepost = YES;
    assert(LTFeedRepost(item, author));
    item.upvoteReason.userId = 23;
    assert(!LTFeedRepost(item, author));
    item.upvoteReason.userId = 24;
    item.upvoteReason.itemId = 433;
    assert(!LTFeedRepost(item, author));
    item.recentRepostedUid = @"24";
    item.upvoteReason.itemId = 434;
    item.repostedItemId = @"433";
    assert(!LTFeedRepost(item, author));
    item.upvoteReason.itemId = 433;
    assert(LTFeedRepost(item, author));
    item.upvoteReason.userId = 23;
    assert(!LTFeedRepost(item, author));
    item.upvoteReason.userId = 24;
    item.repostedItemId = @"432";
    assert(LTFeedRepost(item, author));
    item.recentRepostedUid = @"23";
    assert(!LTFeedRepost(item, author));
    item.isRepost = NO;
    item.recentRepostedUid = @"24";
    assert(!LTFeedRepost(item, author));
    assert(!LTFeedIdentifier(@"000") && !LTFeedIdentifier(@"23abc") && !LTFeedIdentifier(@(-1)));

    LTFeedFixture *ad = [LTFeedFixture new];
    assert(!LTAppPromotion(ad));
    ad.appID = @"123";
    assert(!LTAppPromotion(ad));
    ad.appName = @"Example";
    assert(LTAppPromotion(ad));
    ad.appName = @" ";
    ad.appStoreEnabled = YES;
    assert(LTAppPromotion(ad));
    ad.appID = nil;
    assert(!LTAppPromotion(ad));
    ad.linkModel = [LTFeedFixture new];
    ad.linkModel.openURL = @"https://apps.apple.com/us/app/example/id123?x=1";
    assert(LTAppPromotion(ad));
    assert(LTStoreDestination(@"itms-apps://itunes.apple.com/app/id123"));
    assert(!LTStoreDestination(@"https://apps.apple.com.example/app/id123"));
    assert(!LTStoreDestination(@"https://apps.apple.com/developer/id123"));
    assert(!LTStoreDestination(@"https://apps.apple.com/app/id123x"));
    assert(!LTMoviePromotion(item, ad));
    ad.linkModel.openURL = @"aweme://topic/movie/info/123";
    assert(LTMoviePromotion(item, ad));
    LTFeedFixture *anchor = [LTFeedFixture new];
    anchor.deepLink = @"aweme://topic/movie/456";
    item.i18nAnchors = @[NSNull.null, anchor];
    assert(LTMoviePromotion(item, nil));
    anchor.deepLink = @"aweme://topic/movie/search";
    assert(!LTMoviePromotion(item, nil));
    LTFeedFixture *action = [LTFeedFixture new];
    anchor.actions = @[action];
    action.schema = @"aweme://topic/movie/search?movie_id=123";
    assert(!LTMoviePromotion(item, nil));
    action.schema = @"aweme://topic/movie?movie_id=0";
    assert(!LTMoviePromotion(item, nil));
    action.schema = @"aweme://topic/movie?movie_id=123";
    assert(LTMoviePromotion(item, nil));
    anchor.actions = nil;
    item.adLinkModel = [LTFeedFixture new];
    item.adLinkModel.webURL = @"aweme://topic/movie/info/456";
    assert(LTMoviePromotion(item, nil));
}

int main(void) {
    @autoreleasepool {
        checkFeedSignals();
        checkAdPage();
        checkRuleChanges();
        checkBatch();
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        NSMutableDictionary *counts = [NSMutableDictionary dictionary];
        LTFeedRules rules = {.keywords = "match", .authors = "creator", .hidePhotos = true, .keepChatPosts = true};
        LTFeedPost post = {.caption = "match match", .username = "creator", .displayName = "creator", .photo = true};
        assert(LTCountRemoved(counts, rules, post));
        NSDictionary *expected = @{@"total": @1, @"words": @1, @"authors": @1, @"photos": @1};
        assert([counts isEqual:expected]);
        post.sharedInChat = true;
        assert(!LTCountRemoved(counts, rules, post));
        assert([counts isEqual:expected]);
        LTStoreRemoved(prefs, counts);
        [counts removeAllObjects];
        assert(!LTCountRemoved(counts, rules, (LTFeedPost){0}));
        LTStoreRemoved(prefs, counts);
        assert([[prefs dictionaryForKey:@"larptok.feed.removed"] isEqual:expected]);
        assert(LTCountRemoved(counts, rules, (LTFeedPost){.photo = true}));
        LTStoreRemoved(prefs, counts);
        expected = @{@"total": @2, @"words": @1, @"authors": @1, @"photos": @2};
        assert([[prefs dictionaryForKey:@"larptok.feed.removed"] isEqual:expected]);
    }
}
