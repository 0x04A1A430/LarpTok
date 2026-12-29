#import "../Runtime.h"
#import "../Runtime/Visibility.h"
#import "Activity.h"

static char recallKey;

static void markRecalled(UIView *cell, BOOL reuse) {
    UILabel *label = objc_getAssociatedObject(cell, &recallKey);
    if (reuse || !LTEnabled(@"chat.recalled") || !LTFlag(LTObject(cell, @"message"), @"recalled") ||
        cell.bounds.size.width < 100 || cell.bounds.size.height < 22) {
        label.hidden = YES;
        return;
    }
    if (!label) {
        label = [UILabel new];
        label.userInteractionEnabled = NO;
        label.textAlignment = NSTextAlignmentCenter;
        label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        label.backgroundColor = UIColor.secondarySystemBackgroundColor;
        label.textColor = UIColor.secondaryLabelColor;
        label.layer.cornerRadius = 9;
        label.clipsToBounds = YES;
        objc_setAssociatedObject(cell, &recallKey, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell addSubview:label];
    }
    NSString *title = LTTitle(@"Отозвано", @"Recalled");
    if (![label.text isEqual:title]) label.text = title;
    CGFloat width = ceil(label.intrinsicContentSize.width) + 12;
    label.frame = CGRectMake(CGRectGetMaxX(cell.bounds) - width - 6, CGRectGetMinY(cell.bounds) + 2, width, 18);
    label.hidden = NO;
    if (cell.subviews.lastObject != label) [cell bringSubviewToFront:label];
}

void LTInstallChatOptions(void) {
    NSString *cell = @"AWEIMMessageBaseCellView";
    LTAfter(cell, @"layoutSubviews", ^(id view) { markRecalled(view, NO); });
    LTAfter(cell, @"prepareForReuse", ^(id view) { markRecalled(view, YES); });
    Class config = NSClassFromString(@"AWEIMConfigManager");
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    BOOL typing = LTOverrideFlag(config, @"enableReportTypingIndicator", @"chat.noTyping", NO, prefs);
    LTRecord(@"chat.noTyping", typing ? 0 : -1);
    BOOL dates = LTInstallActivityLabelsForClass(NSClassFromString(@"AWEIMActivityStatusModel"), prefs);
    LTRecord(@"chat.fullLastSeen", dates ? 0 : -1);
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
