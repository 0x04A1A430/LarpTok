#import "../Runtime.h"
#import "../Runtime/Visibility.h"

void LTInstallPublishQuality(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSDictionary *flags = @{
        @"AWEVideoPublishViewModel": @"enableHDPublish",
        @"TTKPublishPageContext": @"enableHDPublish",
        @"TTKPublishPagePresenter": @"hdPublishSettingValue",
        @"TTKStoryPublishServiceImpl": @"hdPublishSettingValue"
    };
    for (NSString *name in flags) {
        BOOL available = LTOverrideFlag(NSClassFromString(name), flags[name], @"media.hdPublish", YES, prefs);
        LTRecord([@"media.hdPublish." stringByAppendingString:name], available ? 0 : -1);
    }
}
