#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <string.h>
#import "Rules.h"
#import "Locations.h"
#import "PostSignals.h"
#import "Removed.h"
#import "../Post/SoundBlock.h"
#import "../Runtime.h"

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

static BOOL commissionLabel(id value) {
    NSString *label = normalized(value);
    if (!label.length || label.length > 200) return NO;
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [label componentsSeparatedByCharactersInSet:spaces])
        if (word.length) [words addObject:word];
    label = [words componentsJoinedByString:@" "];
    return LTCommissionDisclosure(label.UTF8String);
}

static BOOL commissionPost(id item) {
    // Only platform labels qualify. Captions and product links are not disclosures.
    id extras = LTObject(item, @"i18nAnchorsExtras");
    id tips = LTObject(extras, @"tips");
    id disclosure = LTObject(extras, @"panelTopDisclosureLabel");
    if (commissionLabel(LTObject(LTObject(extras, @"i18nAdLabel"), @"adLabelName")) ||
        commissionLabel(LTObject(disclosure, @"displayText")) || commissionLabel(LTObject(disclosure, @"truncatableText")) ||
        [LTObject(tips, @"keyID") isEqual:@"creator_commission_label"] ||
        commissionLabel(LTObject(tips, @"text"))) return YES;
    for (NSString *key in @[@"tagLabels", @"topTagLabels", @"hybridLabels"]) {
        id labels = LTObject(item, key);
        if (![labels isKindOfClass:NSArray.class]) continue;
        for (id label in labels) {
            if (commissionLabel(LTObject(label, @"text")) || commissionLabel(LTObject(label, @"byText"))) return YES;
        }
    }
    return NO;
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

static NSArray *filtered(NSArray *items, NSString *location, NSInteger *selection) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![items isKindOfClass:NSArray.class] || !LTFilterLocation(prefs, location)) return items;
    NSString *words = normalized([prefs stringForKey:@"larptok.feed.words"]);
    NSString *authors = normalized([prefs stringForKey:@"larptok.feed.authors"]);
    NSString *countries = normalized([prefs stringForKey:@"larptok.feed.countries"]);
    NSString *sounds = normalized([prefs stringForKey:@"larptok.feed.sounds"]);
    LTFeedRules rules = {
        .keepChatPosts = [prefs boolForKey:@"larptok.display.keepFriends"],
        .sounds = sounds.UTF8String,
        .hideAI = [prefs boolForKey:@"larptok.feed.ai"],
        .hideAds = [prefs boolForKey:@"larptok.feed.ads"],
        .hideReposts = LTRepostLocation(location) && [prefs boolForKey:@"larptok.feed.reposts"],
        .hideRewards = LTEnabled(@"display.rewards"),
        .hideRecommendations = LTEnabled(@"display.recommendations"),
        .hideTCM = LTEnabled(@"display.tcm"),
        .hidePOI = LTEnabled(@"display.poi"),
        .hideShopAds = LTEnabled(@"display.shopAds"),
        .hideShopVideos = LTEnabled(@"display.shopVideos"),
        .hideCommission = LTEnabled(@"display.commission"),
        .hideMovieAds = LTEnabled(@"display.movieAds"),
        .after = day(prefs, @"larptok.feed.from", NO),
        .before = day(prefs, @"larptok.feed.until", YES),
        .minSeconds = [prefs integerForKey:@"larptok.feed.minSeconds"],
        .maxSeconds = [prefs integerForKey:@"larptok.feed.maxSeconds"],
        .keywords = words.UTF8String,
        .authors = authors.UTF8String,
        .minimumLikes = [prefs integerForKey:@"larptok.feed.likes"],
        .minimumViews = [prefs integerForKey:@"larptok.feed.views"],
        .hidePhotos = [prefs boolForKey:@"larptok.feed.photos"],
        .hideLive = [prefs boolForKey:@"larptok.feed.live"],
        .countries = countries.UTF8String,
        .onlySelected = [prefs boolForKey:@"larptok.feed.onlySelected"]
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
        id author = authors.length || rules.hideReposts ? LTObject(item, @"author") : nil;
        id stats = rules.minimumLikes || rules.minimumViews ? LTObject(item, @"statistics") : nil;
        NSString *caption = words.length ? normalized(LTObject(item, @"descriptionString")) : nil;
        NSString *handle = normalized(LTObject(author, @"mentionUniqueID"));
        NSString *name = normalized(LTObject(author, @"nickname"));
        NSString *country = countries.length ? normalized(LTObject(item, @"region")) : nil;
        NSString *sound = sounds.length ? LTSoundID(LTObject(LTObject(item, @"music"), @"musicID")) : nil;
        BOOL advertised = (rules.hideAds || rules.hidePOI || rules.hideMovieAds || rules.hideTCM || checkShop) && LTFlag(item, @"isAds");
        id ad = advertised && (rules.hideMovieAds || rules.hideTCM) ? LTObject(item, @"originAdInfo") : nil;
        LTFeedPost post = {
            .sharedInChat = rules.keepChatPosts && sharedInChat(item),
            .soundID = sound.UTF8String,
            .published = rules.after || rules.before ? publication(item) : 0,
            .seconds = rules.minSeconds || rules.maxSeconds ? durationSeconds(LTObject(item, @"video")) : 0,
            .generated = rules.hideAI && LTFlag(LTObject(item, @"aigcInfoModel"), @"createByAI"),
            .advertisement = advertised,
            .shopAd = checkShop && shopAd(item, advertised),
            .shopProducts = rules.hideShopVideos && shopProducts(item),
            .commission = rules.hideCommission && commissionPost(item),
            .movieLink = rules.hideMovieAds && advertised && LTMoviePromotion(item, ad),
            .rewardAd = rules.hideRewards && LTObject(LTObject(item, @"originAdInfo"), @"rewardADData") != nil,
            .recommendation = rules.hideRecommendations && (LTFlag(item, @"isRecommendUserCard") || LTFlag(item, @"isUserRecommendBigCard")),
            .tcm = rules.hideTCM && advertised && LTAppPromotion(ad),
            .location = rules.hidePOI && LTObject(LTObject(item, @"poiData"), @"poiId") != nil,
            .repost = rules.hideReposts && LTFeedRepost(item, author),
            .caption = caption.UTF8String,
            .username = handle.UTF8String,
            .displayName = name.UTF8String,
            .country = country.UTF8String,
            .likes = countValue(LTObject(stats, @"diggCount")),
            .views = countValue(LTObject(stats, @"playCount")),
            .photo = (rules.hidePhotos || checkShop) && LTFlag(item, @"isPhotoClip"),
            .live = (rules.hideLive || checkShop) && LTFlag(item, @"isLive")
        };
        if (LTCountRemoved(removed, rules, post)) [hidden addIndex:current];
    }
    LTStoreRemoved(prefs, removed);
    LTFeedReport(examined, hidden.count);
    if (examined) LTRecord(@"feed.checked", examined);
    if (hidden.count) LTRecord(@"feed.hidden", hidden.count);
    if (!hidden.count) return items;
    if (selection) *selection = LTShiftSelection(*selection, hidden);
    LTRecord(location, (NSInteger)hidden.count);
    NSMutableArray *visible = [items mutableCopy];
    [visible removeObjectsAtIndexes:hidden];
    return visible;
}

typedef void (*LTListSetter)(id, SEL, NSArray *);
static LTListSetter original;

static void setList(id object, SEL selector, NSArray *items) {
    id response = LTObject(object, @"response");
    // Social responses have their own mapped lists. Do not apply For You rules twice.
    BOOL social = [response isKindOfClass:NSClassFromString(@"TTKFriendsFeedResponseModel")] ||
        [response isKindOfClass:NSClassFromString(@"AWESmartFeedResponseModel")] ||
        [response isKindOfClass:NSClassFromString(@"_TtC14TikTokFeedImpl26FollowingFeedInnerResponse")];
    original(object, selector, social ? items : filtered(items, @"feed.forYou", NULL));
}

static void installResponse(NSString *name, NSString *getter, NSString *location) {
    static char cacheKey;
    Class cls = NSClassFromString(name);
    SEL selector = NSSelectorFromString(getter);
    Method method = LTMethod(cls, selector, "@16@0:8");
    if (!method) { LTRecord(location, -1); return; }
    id (*prior)(id, SEL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, selector, imp_implementationWithBlock(^id(id response) {
        id items = prior(response, selector);
        if (![items isKindOfClass:NSArray.class] || !LTFilterLocation(NSUserDefaults.standardUserDefaults, location)) return items;
        // Locate responses carry an absolute index into the unmodified post list.
        if ([location isEqual:@"feed.profiles"] && LTFlag(response, @"hasLocateItem")) return items;
        // A layout pass can read a response repeatedly. Count the same page only once.
        @synchronized (response) {
            NSArray *cache = objc_getAssociatedObject(response, &cacheKey);
            BOOL mutable = [items isKindOfClass:NSMutableArray.class];
            NSArray *snapshot = cache.firstObject;
            BOOL same = snapshot == items;
            if (mutable && snapshot && snapshot.count == [items count]) {
                same = YES;
                for (NSUInteger i = 0; i < snapshot.count; i++) {
                    if (snapshot[i] != [items objectAtIndex:i]) { same = NO; break; }
                }
            }
            if (!same) {
                snapshot = [items copy];
                NSArray *visible = [filtered(snapshot, location, NULL) copy];
                cache = @[snapshot, visible];
                objc_setAssociatedObject(response, &cacheKey, cache, OBJC_ASSOCIATION_RETAIN);
            }
            if (snapshot == cache.lastObject) return items;
            return mutable ? [cache.lastObject mutableCopy] : cache.lastObject;
        }
    }), method_getTypeEncoding(method));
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
        if (![items isKindOfClass:NSArray.class] || !LTFilterLocation(NSUserDefaults.standardUserDefaults, @"feed.chat")) {
            prior(owner, setter, items);
            return;
        }
        NSInteger selected = ((NSInteger (*)(id, SEL))method_getImplementation(getter))(owner, read);
        if (selected < 0 || (NSUInteger)selected >= items.count) { prior(owner, setter, items); return; }
        NSInteger position = selected;
        NSArray *visible = filtered(items, @"feed.chat", &position);
        if (position != selected) ((void (*)(id, SEL, NSInteger))method_getImplementation(update))(owner, write, position);
        prior(owner, setter, visible);
    }), method_getTypeEncoding(method));
}

void LTInstallFeed(void) {
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (![version isEqualToString:@"48.3.0"] || original) return;
    LTRegisterFeedLocations(NSUserDefaults.standardUserDefaults);
    Class cls = NSClassFromString(@"TTKFeedDataResponseResult");
    if (!cls || !NSClassFromString(@"AWEAwemeModel")) return;
    SEL setter = NSSelectorFromString(@"setAwemeList:");
    Method method = class_getInstanceMethod(cls, setter);
    if (!method || method == class_getInstanceMethod(class_getSuperclass(cls), setter) ||
        strcmp(method_getTypeEncoding(method), "v24@0:8@16") != 0) return;
    original = (LTListSetter)method_getImplementation(method);
    method_setImplementation(method, (IMP)setList);
    installResponse(@"AWESmartFeedResponseModel", @"mappedAwemeList", @"feed.following");
    installResponse(@"TTKFriendsFeedResponseModel", @"mappedAwemeList", @"feed.friends");
    installResponse(@"_TtC14TikTokFeedImpl26FollowingFeedInnerResponse", @"mappedAwemeList", @"feed.following");
    installResponse(@"AWEUserPostsResponseModel", @"awemes", @"feed.profiles");
    installChat(@"AWEIMFeedListDataController");
    installChat(@"AWEIMLazyFeedListDataController");
    LTFeedReport(0, 0);
}
