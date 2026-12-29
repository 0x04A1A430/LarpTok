#import "../Sources/Feed/Region.m"
#include <assert.h>

void LTRecord(NSString *key, NSInteger delta) { (void)key; (void)delta; }

@interface TTKStoreRegionService : NSObject
@property(nonatomic, copy) NSString *storeRegion;
@end
@implementation TTKStoreRegionService
- (NSString *)getStoreRegion { return self.storeRegion; }
@end

@interface TTKStoreRegionManager : NSObject
@end
@implementation TTKStoreRegionManager
- (NSString *)storeRegionFromCache { return @"RU"; }
- (NSInteger)storeRegionFromTTNet { return 7; } // incompatible version
@end

static void selectMode(NSString *setting, NSString *code) {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        @"larptok.region.mode":setting, @"larptok.region.country":code
    }];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LTRegionChanged" object:nil];
}

static void checkRegionGetters(void) {
    TTKStoreRegionService *service = [TTKStoreRegionService new];
    service.storeRegion = @"RU";
    TTKStoreRegionManager *manager = [TTKStoreRegionManager new];
    selectMode(@"off", @"US");
    LTInstallRegion();
    assert([service.getStoreRegion isEqual:@"RU"]);
    assert(baseCount == 2 && extendedCount == 1);
    selectMode(@"ru", @"de");
    assert([service.getStoreRegion isEqual:@"DE"]);
    assert([manager.storeRegionFromCache isEqual:@"DE"]);
    assert(manager.storeRegionFromTTNet == 7);
    service.storeRegion = @"BY";
    assert([service.getStoreRegion isEqual:@"BY"]);
    selectMode(@"basic", @"FR");
    assert([service.storeRegion isEqual:@"FR"]);
    assert([manager.storeRegionFromCache isEqual:@"RU"]);
    assert(reads == 1 && changes == 1);
    selectMode(@"full", @"JP");
    assert([service.storeRegion isEqual:@"JP"]);
    assert([manager.storeRegionFromCache isEqual:@"JP"]);
    __block NSDictionary *stats;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id token = [center addObserverForName:@"LTRegionStatus" object:nil queue:nil
        usingBlock:^(NSNotification *note) { stats = note.userInfo; }];
    [center postNotificationName:@"LTRegionQuery" object:nil];
    assert([stats[@"available"] intValue] == 3 && [stats[@"changes"] intValue] == 2);
    selectMode(@"off", @"JP");
    assert([service.getStoreRegion isEqual:@"BY"] && [manager.storeRegionFromCache isEqual:@"RU"]);
    assert([stats[@"reads"] intValue] == 0 && [stats[@"changes"] intValue] == 0);
    [center removeObserver:token];
}

int main(void) {
    @autoreleasepool {
        assert([LTRegionFlag(@"by") isEqual:@"🇧🇾"]);
        assert([LTRegionFlag(@"US") isEqual:@"🇺🇸"]);
        assert(!LTRegionFlag(nil) && !LTRegionFlag(@42) && !LTRegionFlag(@"ZZ"));
        assert(!LTRegionFlag(@"RUS") && !LTRegionFlag(@"1A") && !LTRegionFlag(@"ЬУ"));
        NSAttributedString *source = [[NSAttributedString alloc] initWithString:@"Автор" attributes:@{@"test": @1}];
        assert(LTFeedName(source, nil, nil) == source);
        assert(LTFeedName(source, NSNull.null, @"ZZ") == source);
        NSAttributedString *flagged = LTFeedName(source, nil, @"by");
        assert([flagged.string isEqual:@"Автор 🇧🇾"]);
        assert([[flagged attribute:@"test" atIndex:0 effectiveRange:NULL] isEqual:@1]);
        assert([LTFeedName(flagged, nil, @"BY").string isEqual:flagged.string]);
        assert([LTFeedName(source, @"name", @"by").string isEqual:@"@name 🇧🇾"]);
        assert([LTFeedName(source, @"@name", nil).string isEqual:@"@name"]);
        assert([source.string isEqual:@"Автор"]);
        assert([LTRegionAdjusted(@"RUS", LTRegionRussia, @"us") isEqual:@"US"]);
        assert([LTRegionAdjusted(@"ru", LTRegionRussia, @"GB") isEqual:@"GB"]);
        assert([LTRegionAdjusted(@"BY", LTRegionRussia, @"US") isEqual:@"BY"]);
        assert([LTRegionAdjusted(@"RU", LTRegionOff, @"US") isEqual:@"RU"]);
        assert([LTRegionAdjusted(@"BY", LTRegionFull, @"ZZ") isEqual:@"BY"]);
        assert([LTRegionAdjusted(@"unknown", LTRegionFull, @"US") isEqual:@"unknown"]);
        assert(LTRegionAdjusted(NSNull.null, LTRegionFull, @"US") == NSNull.null);
        assert([LTRegionAdjusted(@"", LTRegionFull, @"US") isEqual:@""]);
        assert(LTRegionAdjusted(nil, LTRegionFull, @"US") == nil);
        assert(LTReadRegionMode(@"invalid") == LTRegionOff);
        checkRegionGetters();
    }
}
