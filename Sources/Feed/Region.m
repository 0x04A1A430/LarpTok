#import "../ModelAccess.h"
#import "../Region.h"

extern void LTRecord(NSString *key, NSInteger delta);

static NSObject *regionLock;
static LTRegionMode mode;
static NSString *country;
static NSUInteger baseCount, extendedCount, reads, changes;

static void publishRegionStatus(void) {
    NSDictionary *stats;
    @synchronized (regionLock) {
        NSUInteger available = baseCount + (mode == LTRegionBasic ? 0 : extendedCount);
        stats = @{@"available": @(available), @"reads": @(reads), @"changes": @(changes)};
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

static BOOL hookRegionGetter(Class cls, NSString *name, BOOL extended) {
    SEL sel = NSSelectorFromString(name);
    Method method = LTMethod(cls, sel, "@16@0:8");
    if (!method) return NO;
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
    return YES;
}

void LTInstallRegion(void) {
    regionLock = [NSObject new];
    readRegionSettings();
    // Only read accessors. Avoid changing account data, stored values or URLs.
    for (NSArray *pair in @[
        @[@"TTKStoreRegionService", @"getStoreRegion", @"storeRegion"],
        @[@"AWEACCI18NConfigImpl", @"storeRegion", @"currentRegion"],
        @[@"AWEUserService", @"getStoreRegionUpperCase", @"getCurrentRegionUpperCase"]
    ]) {
        for (NSUInteger i = 1; i < pair.count; i++)
            baseCount += hookRegionGetter(NSClassFromString(pair[0]), pair[i], NO);
    }
    for (NSString *name in @[@"storeRegionFromCache", @"storeRegionFromTTNet"])
        extendedCount += hookRegionGetter(NSClassFromString(@"TTKStoreRegionManager"), name, YES);
    extendedCount += hookRegionGetter(NSClassFromString(@"TTKStoreRegionModel"), @"storeRegion", YES);
    LTRecord(@"region.basic", baseCount ? 0 : -1);
    LTRecord(@"region.full", extendedCount ? 0 : -1);
    LTRecord(@"region.russianFix", baseCount + extendedCount ? 0 : -1);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSString *event in @[@"LTRegionChanged", @"LTRegionQuery"]) {
        [center addObserverForName:event object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if ([note.name isEqual:@"LTRegionChanged"]) readRegionSettings();
            publishRegionStatus();
        }];
    }
}
