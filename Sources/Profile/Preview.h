#pragma once
#import "../ModelAccess.h"
#import <limits.h>

static inline NSString *LTPreviewKey(id identifier) {
    if (![identifier isKindOfClass:NSString.class] || ![identifier length] ||
        [identifier length] > 64 || [identifier isEqual:@"0"]) return nil;
    return [@"larptok.profile.preview." stringByAppendingString:identifier];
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
