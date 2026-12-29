#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <string.h>
#import "Rules.h"

extern void LTFeedReport(NSInteger examined, NSInteger hidden);

@protocol LTItem
- (BOOL)isPhotoClip;
- (BOOL)isLive;
@end

static id field(id object, NSString *name) {
    if (![object respondsToSelector:NSSelectorFromString(name)]) return nil;
    return [object valueForKey:name];
}

static NSString *normalized(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    return [[value lowercaseString] precomposedStringWithCanonicalMapping];
}

static int64_t countValue(id value) {
    return [value isKindOfClass:NSNumber.class] ? [value longLongValue] : -1;
}

static NSArray *filtered(NSArray *items) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![items isKindOfClass:NSArray.class] || ![prefs boolForKey:@"larptok.feed.enabled"]) return items;
    NSString *words = normalized([prefs stringForKey:@"larptok.feed.words"]);
    NSString *authors = normalized([prefs stringForKey:@"larptok.feed.authors"]);
    NSString *countries = normalized([prefs stringForKey:@"larptok.feed.countries"]);
    LTFeedRules rules = {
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
    for (id item in items) {
        NSUInteger current = index++;
        if (![item isKindOfClass:model]) continue;
        ++examined;
        id author = authors.length ? field(item, @"author") : nil;
        id stats = rules.minimumLikes || rules.minimumViews ? field(item, @"statistics") : nil;
        NSString *caption = words.length ? normalized(field(item, @"descriptionString")) : nil;
        NSString *handle = normalized(field(author, @"mentionUniqueID"));
        NSString *name = normalized(field(author, @"nickname"));
        NSString *country = countries.length ? normalized(field(item, @"region")) : nil;
        LTFeedPost post = {
            .caption = caption.UTF8String,
            .username = handle.UTF8String,
            .displayName = name.UTF8String,
            .country = country.UTF8String,
            .likes = countValue(field(stats, @"diggCount")),
            .views = countValue(field(stats, @"playCount")),
            .photo = rules.hidePhotos && [item respondsToSelector:@selector(isPhotoClip)] && [(id<LTItem>)item isPhotoClip],
            .live = rules.hideLive && [item respondsToSelector:@selector(isLive)] && [(id<LTItem>)item isLive]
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
