#import "../ModelAccess.h"
#import "../Region.h"
#import <stdlib.h>

extern void LTRecord(NSString *key, NSInteger delta);

static NSObject *regionLock;
static LTRegionMode mode;
static NSString *country;
static NSUInteger baseCount, extendedCount, reads, changes;
static NSUInteger extraCount;
static NSMutableSet<NSString *> *hookedRegion;

static void publishRegionStatus(void) {
    NSDictionary *stats;
    @synchronized (regionLock) {
        NSUInteger available = baseCount + (mode == LTRegionBasic ? 0 : extendedCount);
        stats = @{@"available": @(available), @"reads": @(reads), @"changes": @(changes),
                  @"extra": @(extraCount)};
    }
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTRegionStatus" object:nil userInfo:stats];
}

static void readRegionSettings(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSString *target = LTRegionCode([prefs stringForKey:@"larptok.region.country"] ?: @"US");
    LTRegionMode next = LTReadRegionMode([prefs stringForKey:@"larptok.region.mode"]);
    if (!target || (next == LTRegionRussia && [target isEqual:@"RU"])) next = LTRegionOff;
    @synchronized (regionLock) {
        if (next != mode || ![target isEqual:country]) {
            country = target;
            mode = next;
            reads = changes = 0;
        }
    }
}

static BOOL regionKeyHooked(Class cls, NSString *name) {
    if (!hookedRegion) hookedRegion = [NSMutableSet set];
    NSString *key = [NSString stringWithFormat:@"%p.%@", cls, name];
    if ([hookedRegion containsObject:key]) return YES;
    [hookedRegion addObject:key];
    return NO;
}

static BOOL regionKeyContains(Class cls, NSString *name) {
    if (!hookedRegion) return NO;
    return [hookedRegion containsObject:[NSString stringWithFormat:@"%p.%@", cls, name]];
}

static BOOL hookRegionGetter(Class cls, NSString *name, BOOL extended, NSUInteger *counter) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "@16@0:8");
    if (!method) return NO;
    if (regionKeyHooked(cls, name)) return NO;
    id (*original)(id, SEL) = (void *)method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^id(id owner) {
        // Getters may call each other. Never invoke application code under the lock.
        id value = original(owner, sel);
        LTRegionMode current;
        NSString *target;
        @synchronized (regionLock) {
            current = mode;
            if (current == LTRegionOff || (extended && current == LTRegionBasic)) return value;
            target = country;
            reads++;
        }
        id result = LTRegionAdjusted(value, current, target);
        if (result != value) {
            @synchronized (regionLock) {
                if (current == mode && target == country) changes++;
                else return value;
            }
            LTRecord(current == LTRegionRussia ? @"region.russianFix" :
                     current == LTRegionFull ? @"region.full" : @"region.basic", 1);
        }
        return result;
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
    if (counter) *counter += 1;
    return YES;
}

static BOOL regionNameCandidate(NSString *name) {
    if (!name.length) return NO;
    NSString *lower = name.lowercaseString;
    if ([lower hasPrefix:@"lt"] || [lower hasPrefix:@"larptok"]) return NO;
    for (NSString *prefix in @[@"ttk", @"awe", @"tiktok", @"bytedance", @"ttnet", @"tthttp",
                               @"ies", @"acc", @"i18n", @"bd"]) {
        if ([lower hasPrefix:prefix]) return YES;
    }
    return [lower containsString:@"region"] || [lower containsString:@"i18n"];
}

static BOOL regionSelectorCandidate(NSString *name) {
    if (!name.length || [name containsString:@":"]) return NO;
    NSString *lower = name.lowercaseString;
    if ([lower hasPrefix:@"set"] || [lower hasPrefix:@"_"] || [lower hasPrefix:@"lt"]) return NO;
    if ([lower containsString:@"region"]) return YES;
    return [@[@"countrycode", @"getcountrycode", @"storecountry", @"currentcountry", @"registercountry"]
        containsObject:lower];
}

// Hook every own zero-argument region getter on TikTok/AWE/TTNet classes, including
// names not known at build time (different builds rename their region services).
static void hookDynamicRegionGetters(void) {
    int total = objc_getClassList(NULL, 0);
    if (total <= 0 || total > 200000) return;
    Class *classes = (Class *)malloc((size_t)total * sizeof(Class));
    if (!classes) return;
    total = objc_getClassList(classes, total);
    NSUInteger hooked = 0;
    for (int i = 0; i < total && hooked < 240; i++) {
        Class cls = classes[i];
        NSString *className = [NSString stringWithUTF8String:class_getName(cls)] ?: @"";
        if (!regionNameCandidate(className)) continue;
        Class targets[] = {cls, object_getClass(cls)};
        for (NSUInteger t = 0; t < 2 && hooked < 240; t++) {
            Class target = targets[t];
            if (!target) continue;
            unsigned int count = 0;
            Method *methods = class_copyMethodList(target, &count);
            if (!methods) continue;
            for (unsigned int m = 0; m < count && hooked < 240; m++) {
                SEL sel = method_getName(methods[m]);
                NSString *name = NSStringFromSelector(sel);
                if (!regionSelectorCandidate(name)) continue;
                const char *encoding = method_getTypeEncoding(methods[m]);
                if (!encoding || strcmp(encoding, "@16@0:8") != 0) continue;
                if (regionKeyContains(target, name)) continue;
                if (hookRegionGetter(target, name, NO, NULL)) {
                    hooked++;
                    extraCount++;
                }
            }
            free(methods);
        }
    }
    free(classes);
}

static NSDictionary *adjustParamsDictionary(NSDictionary *source) {
    if (![source isKindOfClass:NSDictionary.class] || source.count == 0 || source.count > 400) return nil;
    LTRegionMode current;
    NSString *target;
    @synchronized (regionLock) {
        current = mode;
        target = country;
    }
    if (current == LTRegionOff || !target.length) return nil;
    NSMutableDictionary *copy = nil;
    NSUInteger visited = 0;
    for (id key in source) {
        if (visited++ >= 400) break;
        if (![key isKindOfClass:NSString.class]) continue;
        NSString *lower = ((NSString *)key).lowercaseString;
        BOOL regional = [lower containsString:@"region"] ||
            [lower isEqual:@"country"] || [lower isEqual:@"countrycode"] ||
            [lower isEqual:@"country_code"] || [lower hasSuffix:@"_country"];
        if (!regional) continue;
        id value = source[key];
        if (![value isKindOfClass:NSString.class]) continue;
        id adjusted = LTRegionAdjusted(value, current, target);
        if (adjusted == value) continue;
        if (!copy) copy = [source mutableCopy];
        copy[key] = adjusted;
    }
    if (!copy) return nil;
    @synchronized (regionLock) {
        if (current != mode || target != country) return nil;
        changes++;
    }
    LTRecord(current == LTRegionRussia ? @"region.russianFix" :
             current == LTRegionFull ? @"region.full" : @"region.basic", 1);
    return copy.copy;
}

static BOOL hookParamGetter(Class cls, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "@16@0:8");
    if (!method) return NO;
    if (regionKeyHooked(cls, name)) return NO;
    id (*original)(id, SEL) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^id(id owner) {
        id value = original(owner, sel);
        NSDictionary *adjusted = adjustParamsDictionary(value);
        return adjusted ?: value;
    }), method_getTypeEncoding(method));
    return YES;
}

static BOOL hookHeaderSetter(Class cls, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "v32@0:8@16@24");
    if (!method) return NO;
    if (regionKeyHooked(cls, name)) return YES;
    void (*original)(id, SEL, id, id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, id value, id field) {
        id adjusted = value;
        if ([field isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) {
            NSString *lower = ((NSString *)field).lowercaseString;
            if ([lower containsString:@"region"] || [lower containsString:@"country"]) {
                LTRegionMode current;
                NSString *target;
                @synchronized (regionLock) { current = mode; target = country; }
                if (current != LTRegionOff && target.length) {
                    adjusted = LTRegionAdjusted(value, current, target);
                    if (adjusted != value) {
                        @synchronized (regionLock) { if (current == mode && target == country) changes++; }
                    }
                }
            }
        }
        original(owner, sel, adjusted, field);
    }), method_getTypeEncoding(method));
    return YES;
}

static BOOL hookAllHeaderFields(Class cls) {
    SEL sel = NSSelectorFromString(@"setAllHTTPHeaderFields:");
    Method method = LTMethod(cls, sel, "v24@0:8@16");
    if (!method || regionKeyHooked(cls, @"setAllHTTPHeaderFields:")) return NO;
    void (*original)(id, SEL, id) = (void *)method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^(id owner, id headers) {
        NSDictionary *adjusted = adjustParamsDictionary([headers isKindOfClass:NSDictionary.class] ? headers : nil);
        original(owner, sel, adjusted ?: headers);
    }), method_getTypeEncoding(method));
    return YES;
}

static void hookLocaleAndCarrier(void) {
    Class locale = NSLocale.class;
    for (NSString *name in @[@"countryCode", @"regionCode", @"region"]) {
        if (hookRegionGetter(locale, name, NO, NULL)) extraCount++;
    }
    SEL keySel = NSSelectorFromString(@"objectForKey:");
    Method keyMethod = LTMethod(locale, keySel, "@24@0:8@16");
    if (keyMethod && !regionKeyHooked(locale, @"objectForKey:")) {
        id (*original)(id, SEL, id) = (void *)method_getImplementation(keyMethod);
        class_replaceMethod(locale, keySel, imp_implementationWithBlock(^id(id owner, id key) {
            id value = original(owner, keySel, key);
            if (![key isKindOfClass:NSString.class] || ![value isKindOfClass:NSString.class]) return value;
            NSString *lower = ((NSString *)key).lowercaseString;
            if (![lower containsString:@"country"] && ![lower containsString:@"region"]) return value;
            LTRegionMode current;
            NSString *target;
            @synchronized (regionLock) { current = mode; target = country; }
            if (current == LTRegionOff || !target.length) return value;
            id adjusted = LTRegionAdjusted(value, current, target);
            if (adjusted != value) {
                @synchronized (regionLock) {
                    if (current == mode && target == country) changes++;
                }
            }
            return adjusted;
        }), method_getTypeEncoding(keyMethod));
        extraCount++;
    }
    Class carrier = NSClassFromString(@"CTCarrier");
    if (carrier && hookRegionGetter(carrier, @"isoCountryCode", NO, NULL)) extraCount++;
    Class request = NSMutableURLRequest.class;
    if (hookHeaderSetter(request, @"setValue:forHTTPHeaderField:")) extraCount++;
    if (hookAllHeaderFields(request)) extraCount++;
}

// Some builds keep request parameters in dedicated view-model dictionaries.
static void hookDynamicParamGetters(void) {
    int total = objc_getClassList(NULL, 0);
    if (total <= 0 || total > 200000) return;
    Class *classes = (Class *)malloc((size_t)total * sizeof(Class));
    if (!classes) return;
    total = objc_getClassList(classes, total);
    NSUInteger hooked = 0;
    for (int i = 0; i < total && hooked < 80; i++) {
        Class cls = classes[i];
        NSString *className = [NSString stringWithUTF8String:class_getName(cls)] ?: @"";
        if (!regionNameCandidate(className)) continue;
        NSString *lowerClass = className.lowercaseString;
        if (![lowerClass containsString:@"param"] && ![lowerClass containsString:@"common"] &&
            ![lowerClass containsString:@"request"] && ![lowerClass containsString:@"network"] &&
            ![lowerClass containsString:@"setting"]) continue;
        Class targets[] = {cls, object_getClass(cls)};
        for (NSUInteger t = 0; t < 2 && hooked < 80; t++) {
            Class target = targets[t];
            if (!target) continue;
            unsigned int count = 0;
            Method *methods = class_copyMethodList(target, &count);
            if (!methods) continue;
            for (unsigned int m = 0; m < count && hooked < 80; m++) {
                SEL sel = method_getName(methods[m]);
                NSString *name = NSStringFromSelector(sel);
                if ([name containsString:@":"]) continue;
                NSString *lower = name.lowercaseString;
                if ([lower hasPrefix:@"set"] || [lower hasPrefix:@"_"] || [lower hasPrefix:@"lt"]) continue;
                if (![lower containsString:@"param"] && ![lower containsString:@"common"] &&
                    ![lower containsString:@"header"] && ![lower containsString:@"query"]) continue;
                const char *encoding = method_getTypeEncoding(methods[m]);
                if (!encoding || strcmp(encoding, "@16@0:8") != 0) continue;
                if (regionKeyContains(target, name)) continue;
                if (hookParamGetter(target, name)) {
                    hooked++;
                    extraCount++;
                }
            }
            free(methods);
        }
    }
    free(classes);
}

void LTInstallRegion(void) {
    regionLock = [NSObject new];
    hookedRegion = [NSMutableSet set];
    readRegionSettings();
    // Only read accessors. Avoid changing account data, stored values or URLs.
    for (NSArray *pair in @[
        @[@"TTKStoreRegionService", @"getStoreRegion", @"storeRegion"],
        @[@"AWEACCI18NConfigImpl", @"storeRegion", @"currentRegion"],
        @[@"AWEUserService", @"getStoreRegionUpperCase", @"getCurrentRegionUpperCase"]
    ]) {
        for (NSUInteger i = 1; i < pair.count; i++)
            baseCount += hookRegionGetter(NSClassFromString(pair[0]), pair[i], NO, NULL) ? 1 : 0;
    }
    for (NSString *name in @[@"storeRegionFromCache", @"storeRegionFromTTNet"])
        extendedCount += hookRegionGetter(NSClassFromString(@"TTKStoreRegionManager"), name, YES, NULL) ? 1 : 0;
    extendedCount += hookRegionGetter(NSClassFromString(@"TTKStoreRegionModel"), @"storeRegion", YES, NULL) ? 1 : 0;
    hookLocaleAndCarrier();
    hookDynamicRegionGetters();
    hookDynamicParamGetters();
    LTRecord(@"region.basic", baseCount ? 0 : -1);
    LTRecord(@"region.full", extendedCount ? 0 : -1);
    LTRecord(@"region.russianFix", baseCount + extendedCount + extraCount ? 0 : -1);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSString *event in @[@"LTRegionChanged", @"LTRegionQuery"]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.name isEqual:@"LTRegionChanged"]) readRegionSettings();
            publishRegionStatus();
        }];
    }
}
