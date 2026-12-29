#import "../Runtime.h"
#import "../Runtime/Visibility.h"

void LTInstallPublishQuality(void) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    Class classes[] = {object_getClass(NSClassFromString(@"TTKABTest")), NSClassFromString(@"ABTestCodeGen")};
    for (NSUInteger i = 0; i < sizeof(classes) / sizeof(*classes); i++) {
        LTOverrideFlag(classes[i], @"enableRepostAddDescText", @"media.repostText", YES, prefs);
        LTOverrideFlag(classes[i], @"friendsV3EnableRepostCommentInput", @"media.repostText", YES, prefs);
    }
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
