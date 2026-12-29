#import "../Runtime.h"
#import "../Runtime/Visibility.h"

void LTInstallChatOptions(void) {
    Class config = NSClassFromString(@"AWEIMConfigManager");
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSDictionary *options = @{
        @"chat.pin": @"enableSingleChatPinTop",
        @"chat.voice": @"isVoiceMessageEntranceEnabled",
        @"chat.showStreak": @"enableStreak"
    };
    for (NSString *key in options) {
        BOOL installed = LTOverrideFlag(config, options[key], key, YES, prefs);
        LTRecord(key, installed ? 0 : -1);
    }
}
