#pragma once
#import "../ModelAccess.h"
#import <limits.h>

static inline NSString *LTPreviewKey(id identifier) {
    if (![identifier isKindOfClass:NSString.class] || ![identifier length] ||
        [identifier length] > 64 || [identifier isEqual:@"0"]) return nil;
    return [@"larptok.profile.preview." stringByAppendingString:identifier];
}

static inline NSString *LTPreviewAccountKey(id displayed, id current) {
    NSString *key = LTPreviewKey(displayed);
    return [key isEqual:LTPreviewKey(current)] ? key : nil;
}

static inline NSString *LTCurrentPreviewKey(id user) {
    id account = LTObject(NSClassFromString(@"AWEUser"), @"currentUser");
    return LTPreviewAccountKey(LTObject(user, @"userID"), LTObject(account, @"userID"));
}

// The generic relation component can also display friends. Never infer a field by position.
static inline NSString *LTPreviewFieldForTitle(NSString *title) {
    if (![title isKindOfClass:NSString.class]) return nil;
    NSString *key = [title.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([key isEqual:@"following"] || [key isEqual:@"подписки"]) return @"followingCount";
    if ([key isEqual:@"followers"] || [key isEqual:@"подписчики"]) return @"followerCount";
    if ([key isEqual:@"likes"] || [key isEqual:@"лайки"]) return @"favoritedCount";
    return nil;
}

static inline NSNumber *LTPreviewNumber(NSString *text) {
    if (![text isKindOfClass:NSString.class] || !text.length || text.length > 19) return nil;
    long long value = 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        int digit = [text characterAtIndex:i] - '0';
        if (digit < 0 || digit > 9 || value > (LLONG_MAX - digit) / 10) return nil;
        value = value * 10 + digit;
    }
    return @(value);
}

static inline BOOL LTPreviewOn(NSDictionary *settings, NSString *field) {
    return [settings[field] isKindOfClass:NSNumber.class] && [settings[field] boolValue];
}

static inline NSString *LTPreviewCountString(NSNumber *number) {
    NSString *digits = number.stringValue;
    if (digits.length <= 4) return digits;
    NSArray *units = @[@"", @"K", @"M", @"B", @"T", @"Q", @"Qi"];
    NSUInteger group = (digits.length - 1) / 3;
    if (group >= units.count) return digits;
    NSUInteger n = digits.length - 3 * group;
    NSString *fraction = [digits substringWithRange:NSMakeRange(n, 1)];
    return [NSString stringWithFormat:@"%@%@%@", [digits substringToIndex:n],
        [fraction isEqual:@"0"] ? @"" : [@"." stringByAppendingString:fraction], units[group]];
}

static inline NSNumber *LTPreviewValue(NSDictionary *settings, NSString *field, id original) {
    id replacement = settings[field];
    if (LTPreviewOn(settings, @"enabled") && [replacement isKindOfClass:NSNumber.class]) {
        NSNumber *number = LTPreviewNumber([replacement stringValue]);
        if (number) return number;
    }
    return [original isKindOfClass:NSNumber.class] && [original longLongValue] >= 0 ? original : nil;
}
