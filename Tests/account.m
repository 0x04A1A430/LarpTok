#import "../Sources/Menu/Account.h"
#include <assert.h>

@interface SectionFixture : NSObject
@property(nonatomic, copy) NSArray *pluginIdentifiers;
@end
@implementation SectionFixture
@end

@interface AccountFixture : NSObject
@end
@implementation AccountFixture
@end

int main(void) {
    @autoreleasepool {
        SectionFixture *section = [SectionFixture new];
        id account = [AccountFixture new];
        Class cls = AccountFixture.class;
        assert(!LTNeedsSettingsRow(section, account, @"Account", cls));
        section.pluginIdentifiers = @[];
        assert(LTNeedsSettingsRow(section, account, @"Account", cls));
        assert(!LTNeedsSettingsRow(section, account, @"Privacy", cls));
        assert(!LTNeedsSettingsRow(section, [NSObject new], @"Account", cls));
        assert(!LTNeedsSettingsRow(section, account, @"Account", Nil));
        section.pluginIdentifiers = @[LTSettingsID, @"Account"];
        assert(!LTNeedsSettingsRow(section, account, @"Account", cls));
    }
    return 0;
}
