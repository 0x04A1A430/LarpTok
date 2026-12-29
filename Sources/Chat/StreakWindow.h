#pragma once
#import "../ModelAccess.h"

static inline NSTimeInterval LTStreakTime(id model, NSString *field) {
    SEL sel = NSSelectorFromString(field);
    Method method = LTMethod(object_getClass(model), sel, "q16@0:8");
    if (!method) return 0;
    NSInteger raw = ((NSInteger (*)(id, SEL))method_getImplementation(method))(model, sel);
    double seconds = raw >= 1000000000000LL ? raw / 1000.0 : (double)raw;
    return seconds >= 1e9 && seconds < 4102444800.0 ? seconds : 0;
}

// Only the app's own reminder interval is eligible. Ignore stale or inconsistent models.
static inline NSTimeInterval LTStreakDeadline(id model, NSTimeInterval now) {
    NSTimeInterval reminder = LTStreakTime(model, @"remindAtTime");
    NSTimeInterval end = LTStreakTime(model, @"endAtTime");
    if (!reminder || reminder > now || end <= now || end - reminder > 86400 ||
        LTFlag(model, @"isFakeModel") || LTFlag(model, @"isEmptyModel")) return 0;
    NSTimeInterval mine = LTStreakTime(model, @"selfTimestamp");
    return mine >= reminder ? 0 : end;
}

static inline BOOL LTClaimStreakReminder(NSUserDefaults *prefs, NSString *account, NSString *chat,
                                         NSTimeInterval now, NSTimeInterval end) {
    if (![account isKindOfClass:NSString.class] || !account.length || [account isEqual:@"0"] ||
        ![chat isKindOfClass:NSString.class] || !chat.length || end <= now || end > now + 86400) return NO;
    NSString *key = [@"larptok.streak.reminders." stringByAppendingString:account];
    NSDictionary *prior = [prefs dictionaryForKey:key];
    NSMutableDictionary *live = [NSMutableDictionary dictionary];
    for (NSString *identifier in prior) {
        NSNumber *deadline = prior[identifier];
        if ([deadline isKindOfClass:NSNumber.class] && deadline.doubleValue > now && deadline.doubleValue <= now + 86400)
            live[identifier] = deadline;
    }
    if (live[chat]) return NO;
    live[chat] = @(end);
    [prefs setObject:live forKey:key];
    return YES;
}
