#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>
#import <string.h>
#include <stdatomic.h>
#import "Rules.h"
#import "Locations.h"
#import "PostSignals.h"
#import "Removed.h"
#import "../Post/SoundBlock.h"
extern void LTRecord(NSString *key, NSInteger delta);

extern void LTFeedReport(NSInteger examined, NSInteger hidden);

static NSString *normalized(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    return [[value lowercaseString] precomposedStringWithCanonicalMapping];
}

static int64_t countValue(id value) {
    return [value isKindOfClass:NSNumber.class] ? [value longLongValue] : -1;
}

static BOOL sharedInChat(id item) {
    id conversation = LTObject(item, @"awe_conversationID");
    return [conversation isKindOfClass:NSString.class] &&
        [conversation stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
}

static BOOL shopAd(id item, BOOL advertised) {
    if (LTFlag(item, @"isVSA") && LTFlag(item, @"hasProductsOfVSA")) return YES;
    if (!advertised) return NO;
    id payload = LTObject(LTObject(item, @"originAdInfo"), @"shopAdDataString");
    if (![payload isKindOfClass:NSString.class]) return NO;
    NSString *data = [payload stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return data.length && ![@[@"{}", @"[]", @"null"] containsObject:data];
}

static BOOL shopProducts(id item) {
    id anchors = LTObject(item, @"i18nAnchorsExtras");
    if (![LTObject(anchors, @"ecAnchorInfo") isKindOfClass:NSClassFromString(@"AWEI18nAnchorsExtrasEcAnchorModel")]) return NO;
    SEL selector = NSSelectorFromString(@"productCount");
    Method getter = LTMethod(object_getClass(anchors), selector, "q16@0:8");
    return getter && ((NSInteger (*)(id, SEL))method_getImplementation(getter))(anchors, selector) > 0;
}

static double durationSeconds(id video) {
    SEL sel = NSSelectorFromString(@"durationS");
    Method m = LTMethod(object_getClass(video), sel, "d16@0:8");
    return m ? ((double (*)(id, SEL))method_getImplementation(m))(video, sel) : 0;
}

static int64_t publication(id item) {
    int64_t value = countValue(LTObject(item, @"createTime"));
    if (value >= 1000000000000LL) value /= 1000;
    return value >= 1000000000 && value <= 4102444800LL ? value : 0;
}

static int64_t day(NSUserDefaults *prefs, NSString *key, BOOL end) {
    double stamp = [prefs doubleForKey:key];
    if (stamp <= 0) return 0;
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSDate *date = [calendar startOfDayForDate:[NSDate dateWithTimeIntervalSince1970:stamp]];
    if (end) date = [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:date options:0];
    return (int64_t)date.timeIntervalSince1970;
}

static NSMutableDictionary *pendingReasons, *pendingLocations;
static NSInteger pendingChecked;
static _Thread_local BOOL evaluatingFeed;

static NSObject *statsLock(void) {
    static NSObject *token;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ token = [NSObject new]; });
    return token;
}

static void flushStats(void) {
    NSDictionary *reasons, *locations;
    NSInteger checked;
    @synchronized (statsLock()) {
        if (!pendingReasons) return;
        reasons = pendingReasons;
        locations = pendingLocations;
        checked = pendingChecked;
        pendingReasons = pendingLocations = nil;
        pendingChecked = 0;
    }
    NSInteger hidden = [reasons[@"total"] integerValue];
    LTStoreRemoved(NSUserDefaults.standardUserDefaults, reasons);
    LTFeedReport(checked, hidden);
    if (checked) LTRecord(@"feed.checked", checked);
    if (hidden) LTRecord(@"feed.hidden", hidden);
    for (NSString *location in locations) LTRecord(location, [locations[location] integerValue]);
}

static void queueStats(NSString *location, NSInteger checked, NSDictionary *removed) {
    BOOL schedule;
    @synchronized (statsLock()) {
        schedule = !pendingReasons;
        if (schedule) {
            pendingReasons = [NSMutableDictionary dictionary];
            pendingLocations = [NSMutableDictionary dictionary];
        }
        pendingChecked += MIN(NSIntegerMax - pendingChecked, checked);
        LTMergeRemoved(pendingReasons, removed);
        if (removed[@"total"]) LTMergeRemoved(pendingLocations, @{location:removed[@"total"]});
    }
    if (schedule) dispatch_async(dispatch_get_main_queue(), ^{ flushStats(); });
}

static NSArray *selectPosts(NSArray *items, NSString *location, NSInteger *selection, NSUInteger mask, BOOL report) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (!mask || ![items isKindOfClass:NSArray.class]) return items;
    NSUserDefaults *content = mask & LTFilterContent ? prefs : nil;
    NSString *words = normalized([content stringForKey:@"larptok.feed.words"]);
    NSString *authors = normalized([content stringForKey:@"larptok.feed.authors"]);
    NSString *countries = normalized([content stringForKey:@"larptok.feed.countries"]);
    NSString *sounds = normalized([content stringForKey:@"larptok.feed.sounds"]);
    LTFeedRules rules = {
        .keepChatPosts = [prefs boolForKey:@"larptok.display.keepFriends"],
        .sounds = sounds.UTF8String,
        .hideAI = [content boolForKey:@"larptok.feed.ai"],
        .hideAds = (mask & LTFilterAds) != 0,
        .hideReposts = (mask & LTFilterReposts) != 0,
        .hideRewards = (mask & LTFilterRewards) != 0,
        .hideRecommendations = (mask & LTFilterSuggestions) != 0,
        .hideTCM = (mask & LTFilterApps) != 0,
        .hidePOI = (mask & LTFilterPOI) != 0,
        .hideShopAds = (mask & LTFilterShopAds) != 0,
        .hideShopVideos = (mask & LTFilterShopVideos) != 0,
        .hideCommission = (mask & LTFilterCommission) != 0,
        .hideMovieAds = (mask & LTFilterMovieAds) != 0,
        .after = day(content, @"larptok.feed.from", NO),
        .before = day(content, @"larptok.feed.until", YES),
        .minSeconds = [content integerForKey:@"larptok.feed.minSeconds"],
        .maxSeconds = [content integerForKey:@"larptok.feed.maxSeconds"],
        .keywords = words.UTF8String,
        .authors = authors.UTF8String,
        .minimumLikes = [content integerForKey:@"larptok.feed.likes"],
        .minimumViews = [content integerForKey:@"larptok.feed.views"],
        .hidePhotos = [content boolForKey:@"larptok.feed.photos"],
        .hideLive = [content boolForKey:@"larptok.feed.live"],
        .countries = countries.UTF8String,
        .onlySelected = [content boolForKey:@"larptok.feed.onlySelected"]
    };
    Class model = NSClassFromString(@"AWEAwemeModel");
    if (!model) return items;
    NSMutableIndexSet *hidden = [NSMutableIndexSet indexSet];
    NSMutableDictionary *removed = [NSMutableDictionary dictionary];
    NSUInteger index = 0;
    NSInteger examined = 0;
    BOOL checkShop = rules.hideShopAds || rules.hideShopVideos;
    for (id item in items) {
        NSUInteger current = index++;
        if (selection && (NSInteger)current == *selection) continue;
        if (![item isKindOfClass:model]) continue;
        ++examined;
        if (rules.keepChatPosts && sharedInChat(item)) continue;
        id author = authors.length || rules.hideReposts ? LTObject(item, @"author") : nil;
        id stats = rules.minimumLikes || rules.minimumViews ? LTObject(item, @"statistics") : nil;
        NSString *caption = words.length ? normalized(LTObject(item, @"descriptionString")) : nil;
        NSString *handle = authors.length ? normalized(LTObject(author, @"mentionUniqueID")) : nil;
        NSString *name = authors.length ? normalized(LTObject(author, @"nickname")) : nil;
        NSString *country = countries.length ? normalized(LTObject(item, @"region")) : nil;
        NSString *sound = sounds.length ? LTSoundID(LTObject(LTObject(item, @"music"), @"musicID")) : nil;
        BOOL advertised = (rules.hideAds || rules.hidePOI || rules.hideMovieAds || rules.hideTCM || checkShop) && LTFeedAdvertisement(item);
        // VSA and rewarded placements can omit all generic ad flags.
        BOOL fallback = rules.hideAds && !advertised;
        BOOL shopping = (checkShop || fallback) && shopAd(item, advertised);
        BOOL checkReward = rules.hideRewards || (fallback && !shopping);
        id ad = checkReward || (advertised && (rules.hideMovieAds || rules.hideTCM)) ? LTObject(item, @"originAdInfo") : nil;
        id reward = checkReward ? LTObject(ad, @"rewardADData") : nil;
        LTFeedPost post = {
            .soundID = sound.UTF8String,
            .published = rules.after || rules.before ? publication(item) : 0,
            .seconds = rules.minSeconds || rules.maxSeconds ? durationSeconds(LTObject(item, @"video")) : 0,
            .generated = rules.hideAI && LTFlag(LTObject(item, @"aigcInfoModel"), @"createByAI"),
            .advertisement = advertised,
            .shopAd = shopping,
            .shopProducts = rules.hideShopVideos && shopProducts(item),
            .commission = rules.hideCommission && LTCommissionPost(item),
            .movieLink = rules.hideMovieAds && advertised && LTMoviePromotion(item, ad),
            .rewardAd = reward != nil && reward != NSNull.null,
            .recommendation = rules.hideRecommendations && (LTFlag(item, @"isRecommendUserCard") || LTFlag(item, @"isUserRecommendBigCard")),
            .tcm = rules.hideTCM && advertised && LTAppPromotion(ad),
            .location = rules.hidePOI && LTObject(LTObject(item, @"poiData"), @"poiId") != nil,
            .repost = rules.hideReposts && LTFeedRepost(item, author),
            .caption = caption.UTF8String,
            .username = handle.UTF8String,
            .displayName = name.UTF8String,
            .country = country.UTF8String,
            .likes = rules.minimumLikes ? countValue(LTObject(stats, @"diggCount")) : -1,
            .views = rules.minimumViews ? countValue(LTObject(stats, @"playCount")) : -1,
            .photo = (rules.hidePhotos || checkShop) && LTFlag(item, @"isPhotoClip"),
            .live = (rules.hideLive || checkShop) && LTFlag(item, @"isLive")
        };
        if (report ? LTCountRemoved(removed, rules, post) : LTShouldHide(rules, post)) [hidden addIndex:current];
    }
    if (report && examined) queueStats(location, examined, removed);
    if (!hidden.count) return items;
    if (selection) *selection = LTShiftSelection(*selection, hidden);
    NSMutableArray *visible = [items mutableCopy];
    [visible removeObjectsAtIndexes:hidden];
    return visible;
}

static NSArray *filtered(NSArray *items, NSString *location, NSInteger *selection, NSUInteger mask, BOOL report) {
    if (evaluatingFeed) return items;
    evaluatingFeed = YES;
    @try {
        return selectPosts(items, location, selection, mask, report);
    } @finally {
        evaluatingFeed = NO;
    }
}

typedef void (*LTListSetter)(id, SEL, NSArray *);
static LTListSetter original;
static char cacheKey;
static atomic_ulong rulesRevision;

static void observeRuleChanges(void) {
    // Text, thresholds and dates do not fit in the boolean rule mask.
    // Ignore unrelated preferences, especially our own statistics writes.
    for (NSString *name in @[@"LTFeedRulesChanged", @"LTOptionChanged"]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
            usingBlock:^(NSNotification *note) {
                if ([name isEqual:@"LTOptionChanged"] &&
                    ![note.object isEqual:@"display.keepFriends"] &&
                    !([note.object isKindOfClass:NSString.class] && [note.object hasPrefix:@"feed."])) return;
                atomic_fetch_add(&rulesRevision, 1);
            }];
    }
}

static BOOL socialList(id object) {
    id response = LTObject(object, @"response");
    // Social responses have their own mapped lists. Do not apply For You rules twice.
    return [response isKindOfClass:NSClassFromString(@"TTKFriendsFeedResponseModel")] ||
        [response isKindOfClass:NSClassFromString(@"AWESmartFeedResponseModel")] ||
        [response isKindOfClass:NSClassFromString(@"_TtC14TikTokFeedImpl26FollowingFeedInnerResponse")];
}

static void setList(id object, SEL selector, NSArray *items) {
    if (evaluatingFeed) { original(object, selector, items); return; }
    unsigned long revision = atomic_load(&rulesRevision);
    NSUInteger mask = socialList(object) ? 0 : LTFilterLocation(NSUserDefaults.standardUserDefaults, @"feed.forYou");
    NSArray *visible = filtered(items, @"feed.forYou", NULL, mask, YES);
    // Seed the getter cache so reading a freshly assigned page does not
    // count its surviving posts twice. Mutable For You pages use only the setter.
    if (mask && [visible isKindOfClass:NSArray.class] && ![visible isKindOfClass:NSMutableArray.class]) {
        NSArray *snapshot = [visible copy];
        objc_setAssociatedObject(object, &cacheKey, @[snapshot, @(mask), @(revision), snapshot], OBJC_ASSOCIATION_RETAIN);
    } else {
        objc_setAssociatedObject(object, &cacheKey, nil, OBJC_ASSOCIATION_RETAIN);
    }
    original(object, selector, visible);
}

static BOOL installResponse(NSString *name, NSString *getter, NSString *location) {
    Class cls = NSClassFromString(name);
    SEL selector = NSSelectorFromString(getter);
    Method method = LTMethod(cls, selector, "@16@0:8");
    if (!method) { LTRecord(location, -1); return NO; }
    id (*prior)(id, SEL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, selector, imp_implementationWithBlock(^id(id response) {
        id items = prior(response, selector);
        // The app appends via the mutable For You getter. Never replace that
        // list or mutate it during an in-progress enumeration.
        if (evaluatingFeed || ([location isEqual:@"feed.forYou"] &&
            [items isKindOfClass:NSMutableArray.class])) return items;
        NSUInteger mask = LTFilterLocation(NSUserDefaults.standardUserDefaults, location);
        if (!mask || ![items isKindOfClass:NSArray.class] ||
            ([location isEqual:@"feed.forYou"] && socialList(response))) return items;
        // Locate responses carry an absolute index into the unmodified post list.
        if ([location isEqual:@"feed.profiles"] && LTFlag(response, @"hasLocateItem")) return items;
        // A layout pass can read a response repeatedly. Count the same page only once.
        @synchronized (response) {
            NSArray *cache = objc_getAssociatedObject(response, &cacheKey);
            BOOL mutable = [items isKindOfClass:NSMutableArray.class];
            NSArray *snapshot = cache.firstObject;
            BOOL prefix = snapshot && snapshot.count <= [items count];
            if (prefix && snapshot != items) {
                for (NSUInteger i = 0; i < snapshot.count; i++) {
                    if (snapshot[i] != [items objectAtIndex:i]) { prefix = NO; break; }
                }
            }
            BOOL same = prefix && snapshot.count == [items count];
            unsigned long revision = atomic_load(&rulesRevision);
            BOOL unchanged = [cache[1] unsignedIntegerValue] == mask && [cache[2] unsignedLongValue] == revision;
            if (!same || !unchanged) {
                NSUInteger start = prefix && unchanged ? snapshot.count : 0;
                snapshot = [items copy];
                NSArray *visible;
                if (start) {
                    // Paging can append one item per getter call. The prefix has
                    // already contributed to both examined and removal counters.
                    NSArray *tail = [snapshot subarrayWithRange:NSMakeRange(start, snapshot.count - start)];
                    NSArray *added = filtered(tail, location, NULL, mask, YES);
                    NSArray *priorVisible = cache.lastObject;
                    visible = priorVisible.count + added.count == snapshot.count
                        ? snapshot : [priorVisible arrayByAddingObjectsFromArray:added];
                } else {
                    visible = [filtered(snapshot, location, NULL, mask, !same) copy];
                }
                cache = @[snapshot, @(mask), @(revision), visible];
                objc_setAssociatedObject(response, &cacheKey, cache, OBJC_ASSOCIATION_RETAIN);
            }
            if (snapshot == cache.lastObject) return items;
            return mutable ? [cache.lastObject mutableCopy] : cache.lastObject;
        }
    }), method_getTypeEncoding(method));
    return YES;
}

static void installChat(NSString *name) {
    Class cls = NSClassFromString(name);
    SEL setter = NSSelectorFromString(@"setDataSource:");
    SEL read = NSSelectorFromString(@"initialIndex"), write = NSSelectorFromString(@"setInitialIndex:");
    Method method = LTMethod(cls, setter, "v24@0:8@16");
    Method getter = LTMethod(cls, read, "q16@0:8"), update = LTMethod(cls, write, "v24@0:8q16");
    if (!method || !getter || !update) { LTRecord(@"feed.chat", -1); return; }
    LTListSetter prior = (LTListSetter)method_getImplementation(method);
    // Override the two video lists only. The inherited setter also serves unrelated screens.
    class_replaceMethod(cls, setter, imp_implementationWithBlock(^(id owner, NSArray *items) {
        NSUInteger mask = LTFilterLocation(NSUserDefaults.standardUserDefaults, @"feed.chat");
        if (!mask || ![items isKindOfClass:NSArray.class]) {
            prior(owner, setter, items);
            return;
        }
        NSInteger selected = ((NSInteger (*)(id, SEL))method_getImplementation(getter))(owner, read);
        if (selected < 0 || (NSUInteger)selected >= items.count) { prior(owner, setter, items); return; }
        NSInteger position = selected;
        NSArray *visible = filtered(items, @"feed.chat", &position,
            mask, YES);
        if (position != selected) ((void (*)(id, SEL, NSInteger))method_getImplementation(update))(owner, write, position);
        prior(owner, setter, visible);
    }), method_getTypeEncoding(method));
}

void LTInstallFeed(void) {
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    static BOOL installed;
    if (![version isEqualToString:@"48.3.0"] || installed || !NSClassFromString(@"AWEAwemeModel")) return;
    installed = YES;
    LTRegisterFeedLocations(NSUserDefaults.standardUserDefaults);
    observeRuleChanges();
    Class cls = NSClassFromString(@"TTKFeedDataResponseResult");
    SEL setter = NSSelectorFromString(@"setAwemeList:");
    Method method = class_getInstanceMethod(cls, setter);
    if (method && method != class_getInstanceMethod(class_getSuperclass(cls), setter) &&
        strcmp(method_getTypeEncoding(method), "v24@0:8@16") == 0) {
        original = (LTListSetter)method_getImplementation(method);
        method_setImplementation(method, (IMP)setList);
    }
    BOOL getter = installResponse(@"TTKFeedDataResponseResult", @"awemeList", @"feed.forYou");
    LTRecord(@"feed.forYou", getter || original ? 0 : -1);
    installResponse(@"AWESmartFeedResponseModel", @"mappedAwemeList", @"feed.following");
    installResponse(@"TTKFriendsFeedResponseModel", @"mappedAwemeList", @"feed.friends");
    installResponse(@"_TtC14TikTokFeedImpl26FollowingFeedInnerResponse", @"mappedAwemeList", @"feed.following");
    installResponse(@"AWEUserPostsResponseModel", @"awemes", @"feed.profiles");
    installChat(@"AWEIMFeedListDataController");
    installChat(@"AWEIMLazyFeedListDataController");
    if (getter || original) queueStats(@"feed.forYou", 0, @{});
}
