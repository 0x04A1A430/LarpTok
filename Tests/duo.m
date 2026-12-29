#import "../Sources/Glass/Duo.h"
#include <assert.h>

// Match the iOS "B" return type on Intel macOS as well.
@interface TestAdaptiveGate : NSObject
@end
@implementation TestAdaptiveGate
+ (_Bool)isEnabled { return 1; }
+ (double)appWidthThreshold { return 450.0; }
+ (_Bool)isEnabledForView:(NSNumber *)width {
    return width != nil && width.doubleValue >= [self appWidthThreshold];
}
@end

@interface TestIncompleteGate : NSObject
@end
@implementation TestIncompleteGate
+ (_Bool)isEnabled { return 1; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
        NSString *key = @"larptok.tabs.adaptive";
        assert(!LTInstallAdaptiveFold(nil));
        assert(!LTInstallAdaptiveFold(TestIncompleteGate.class));
        assert(LTInstallAdaptiveFold(TestAdaptiveGate.class));
        assert(LTDuoChoice(@"tabs.adaptive") == nil);
        assert([TestAdaptiveGate isEnabled]);
        assert(![TestAdaptiveGate isEnabledForView:@390]);
        assert([TestAdaptiveGate isEnabledForView:@450]);
        [settings setBool:NO forKey:key];
        assert([TestIncompleteGate isEnabled]);
        assert(![TestAdaptiveGate isEnabled]);
        assert(![TestAdaptiveGate isEnabledForView:@768]);
        assert([TestAdaptiveGate appWidthThreshold] == 450);
        [settings setBool:YES forKey:key];
        assert([TestAdaptiveGate isEnabled]);
        assert([TestAdaptiveGate appWidthThreshold] == 0);
        assert([TestAdaptiveGate isEnabledForView:@390]);
        assert(![TestAdaptiveGate isEnabledForView:nil]);
        [settings setObject:@"malformed" forKey:key];
        assert([TestAdaptiveGate appWidthThreshold] == 450);
        assert(![TestAdaptiveGate isEnabledForView:@390]);
        [settings removeObjectForKey:key];
        assert([TestAdaptiveGate isEnabledForView:@768]);
    }
}
