#import "../Runtime.h"

static NSString *metric(id model, NSString *getter, NSString *label) {
    SEL sel = NSSelectorFromString(getter);
    Method method = LTMethod(object_getClass(model), sel, "q16@0:8");
    if (!method) return nil;
    NSInteger number = ((NSInteger(*)(id,SEL))method_getImplementation(method))(model, sel);
    if (number < 0) return nil;
    return [NSString stringWithFormat:@"%@ · %ld", label, (long)number];
}

void LTInstallStreak(void) {
    Class cls = NSClassFromString(@"AWEIMChatRoomStreakComponent");
    SEL sel = NSSelectorFromString(@"didTapStreakView");
    Method method = LTMethod(cls, sel, "v16@0:8");
    LTRecord(@"chat.streak", method ? 0 : -1);
    if (!method) return;
    IMP prior = method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id owner) {
        id model = LTEnabled(@"chat.streak") && LTFlag(owner, @"hasValidStreak")
            ? LTObject(owner, @"streakModel") : nil;
        UIViewController *top = model ? LTTopController(nil) : nil;
        NSString *days = metric(model, @"days", LTTitle(@"Дней подряд", @"Days in a row"));
        if (!top || !days || [top isKindOfClass:UIAlertController.class]) {
            ((void(*)(id,SEL))prior)(owner, sel);
            return;
        }
        NSMutableArray *details = [NSMutableArray arrayWithObject:days];
        NSString *level = metric(model, @"streakLevel", LTTitle(@"Уровень", @"Level"));
        NSString *restores = metric(model, @"remainRestoreCount", LTTitle(@"Осталось восстановлений", @"Restores left"));
        if (level) [details addObject:level];
        if (restores) [details addObject:restores];
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:LTTitle(@"Серия", @"Streak")
            message:[details componentsJoinedByString:@"\n"] preferredStyle:UIAlertControllerStyleAlert];
        [sheet addAction:[UIAlertAction actionWithTitle:LTTitle(@"Открыть в TikTok", @"Open in TikTok")
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                if (LTObject(owner, @"streakModel") == model) ((void(*)(id,SEL))prior)(owner, sel);
            }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:sheet animated:YES completion:nil];
        LTRecord(@"chat.streak", 1);
    });
    class_replaceMethod(cls, sel, hook, method_getTypeEncoding(method));
}
