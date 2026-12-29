#import "../Sources/Privacy/SearchHistory.h"
#include <assert.h>

@interface HistoryFixture : NSObject
@property(nonatomic, copy) NSString *searchHistoryKey, *cleared;
@end
@implementation HistoryFixture
- (NSString *)p_searchHistoryKey { return @"guest"; }
- (void)clearHistoryForHistoryKey:(NSString *)key { self.cleared = key; }
- (void)deleteAllSearchWord { assert(0); }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        HistoryFixture *manager = [HistoryFixture new];
        manager.searchHistoryKey = @"first";
        assert(!LTClearLocalHistory(manager, prefs));
        [prefs setObject:@"first" forKey:LTHistorySetting];
        assert(!LTClearLocalHistory(nil, prefs));
        assert(!LTClearLocalHistory([NSObject new], prefs));
        manager.searchHistoryKey = @"second";
        assert(!LTClearLocalHistory(manager, prefs));
        manager.searchHistoryKey = @"guest";
        [prefs setObject:@"guest" forKey:LTHistorySetting];
        assert(!LTClearLocalHistory(manager, prefs));
        assert(!manager.cleared);
        manager.searchHistoryKey = @"first";
        [prefs setObject:@"first" forKey:LTHistorySetting];
        assert(LTClearLocalHistory(manager, prefs));
        assert([manager.cleared isEqual:@"first"]);
        [prefs removeObjectForKey:LTHistorySetting];
        assert(!LTClearLocalHistory(manager, prefs));
    }
}
