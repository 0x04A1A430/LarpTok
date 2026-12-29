#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <string.h>
#import "Rules.h"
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
    NSString *label = [normalized(value) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return LTCommissionDisclosure(label.UTF8String);
}

static BOOL commissionPost(id item) {
    // Only platform labels qualify. Captions and product links are not disclosures.
    id extras = LTObject(item, @"i18nAnchorsExtras");
    if (commissionLabel(LTObject(LTObject(extras, @"i18nAdLabel"), @"adLabelName")) ||
        commissionLabel(LTObject(LTObject(extras, @"panelTopDisclosureLabel"), @"displayText")) ||
        commissionLabel(LTObject(LTObject(extras, @"tips"), @"text"))) return YES;
    for (NSString *key in @[@"tagLabels", @"topTagLabels", @"hybridLabels"]) {
        id labels = LTObject(item, key);
        if (![labels isKindOfClass:NSArray.class]) continue;
        for (id label in labels) {
            if (commissionLabel(LTObject(label, @"text"))) return YES;
        }
    }
    return NO;
}

static BOOL movieLink(id item) {
    id target = LTObject(LTObject(item, @"originAdInfo"), @"openURL");
    if ([target isKindOfClass:NSString.class] && LTMovieRoute([target UTF8String])) return YES;
    id anchors = LTObject(item, @"i18nAnchors");
    if (![anchors isKindOfClass:NSArray.class]) return NO;
    for (id anchor in anchors) {
        id schema = LTObject(anchor, @"schema");
        if ([schema isKindOfClass:NSString.class] && LTMovieRoute([schema UTF8String])) return YES;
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

static NSArray *filtered(NSArray *items) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![items isKindOfClass:NSArray.class] || ![prefs boolForKey:@"larptok.feed.enabled"]) return items;
    NSString *words = normalized([prefs stringForKey:@"larptok.feed.words"]);
    NSString *authors = normalized([prefs stringForKey:@"larptok.feed.authors"]);
    NSString *countries = normalized([prefs stringForKey:@"larptok.feed.countries"]);
    NSString *sounds = normalized([prefs stringForKey:@"larptok.feed.sounds"]);
    LTFeedRules rules = {
        .keepChatPosts = [prefs boolForKey:@"larptok.display.keepFriends"],
        .sounds = sounds.UTF8String,
        .hideAI = [prefs boolForKey:@"larptok.feed.ai"],
        .hideAds = [prefs boolForKey:@"larptok.feed.ads"],
        .hideReposts = [prefs boolForKey:@"larptok.feed.reposts"],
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
    NSUInteger index = 0;
    NSInteger examined = 0;
    BOOL checkShop = rules.hideShopAds || rules.hideShopVideos;
    for (id item in items) {
        NSUInteger current = index++;
        if (![item isKindOfClass:model]) continue;
        ++examined;
        id author = authors.length ? LTObject(item, @"author") : nil;
        id stats = rules.minimumLikes || rules.minimumViews ? LTObject(item, @"statistics") : nil;
        NSString *caption = words.length ? normalized(LTObject(item, @"descriptionString")) : nil;
        NSString *handle = normalized(LTObject(author, @"mentionUniqueID"));
        NSString *name = normalized(LTObject(author, @"nickname"));
        NSString *country = countries.length ? normalized(LTObject(item, @"region")) : nil;
        NSString *sound = sounds.length ? LTSoundID(LTObject(LTObject(item, @"music"), @"musicID")) : nil;
        BOOL advertised = (rules.hideAds || rules.hidePOI || rules.hideMovieAds || checkShop) && LTFlag(item, @"isAds");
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
            .movieLink = rules.hideMovieAds && advertised && movieLink(item),
            .rewardAd = rules.hideRewards && LTObject(LTObject(item, @"originAdInfo"), @"rewardADData") != nil,
            .recommendation = rules.hideRecommendations && (LTFlag(item, @"isRecommendUserCard") || LTFlag(item, @"isUserRecommendBigCard")),
            .tcm = rules.hideTCM && countValue(LTObject(item, @"TCMOrderID")) > 0,
            .location = rules.hidePOI && LTObject(LTObject(item, @"poiData"), @"poiId") != nil,
            .repost = rules.hideReposts && LTFlag(item, @"isRepost"),
            .caption = caption.UTF8String,
            .username = handle.UTF8String,
            .displayName = name.UTF8String,
            .country = country.UTF8String,
            .likes = countValue(LTObject(stats, @"diggCount")),
            .views = countValue(LTObject(stats, @"playCount")),
            .photo = (rules.hidePhotos || checkShop) && LTFlag(item, @"isPhotoClip"),
            .live = (rules.hideLive || checkShop) && LTFlag(item, @"isLive")
        };
        if (LTShouldHide(rules, post)) [hidden addIndex:current];
    }
    LTFeedReport(examined, hidden.count);
    if (!hidden.count) return items;
    NSMutableArray *visible = [items mutableCopy];
    [visible removeObjectsAtIndexes:hidden];
    return visible;
}

typedef void (*LTListSetter)(id, SEL, NSArray *);
static LTListSetter original;

static void setList(id object, SEL selector, NSArray *items) {
    original(object, selector, filtered(items));
}

void LTInstallFeed(void) {
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (![version isEqualToString:@"48.3.0"] || original) return;
    Class cls = NSClassFromString(@"TTKFeedDataResponseResult");
    if (!cls || !NSClassFromString(@"AWEAwemeModel")) return;
    SEL setter = NSSelectorFromString(@"setAwemeList:");
    Method method = class_getInstanceMethod(cls, setter);
    if (!method || method == class_getInstanceMethod(class_getSuperclass(cls), setter) ||
        strcmp(method_getTypeEncoding(method), "v24@0:8@16") != 0) return;
    original = (LTListSetter)method_getImplementation(method);
    method_setImplementation(method, (IMP)setList);
    LTFeedReport(0, 0);
}
