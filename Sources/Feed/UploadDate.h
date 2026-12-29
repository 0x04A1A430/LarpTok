#pragma once
#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

static inline NSDate *LTUploadDate(id raw) {
    if (![raw isKindOfClass:NSNumber.class]) return nil;
    NSTimeInterval epoch = [raw doubleValue];
    if (epoch >= 1e12) epoch /= 1000;
    if (!(epoch >= 1e9 && epoch < 4102444800.0)) return nil;
    return [NSDate dateWithTimeIntervalSince1970:epoch];
}

static inline NSString *LTUploadLabel(NSDate *date, BOOL compact) {
    if (!date) return nil;
    return [NSDateFormatter localizedStringFromDate:date
        dateStyle:compact ? NSDateFormatterShortStyle : NSDateFormatterMediumStyle
        timeStyle:compact ? NSDateFormatterNoStyle : NSDateFormatterShortStyle];
}

static inline NSString *LTFeedTimestamp(NSDate *date, NSDate *now, NSTimeZone *zone,
                                        NSTimeInterval *next) {
    if (next) *next = 0;
    if (!date || !now) return nil;
    NSTimeInterval age = [now timeIntervalSinceDate:date];
    if (!isfinite(age) || age < -60) return nil;
    const NSInteger week = 7 * 86400;
    if (age <= week) {
        NSInteger unit = age < 3600 ? 60 : (age < 86400 ? 3600 : 86400);
        NSInteger count = MAX(0, (NSInteger)age / unit);
        if (next) *next = MIN((count + 1) * unit, week + 1) - age;
        if (!count) return @"<1m";
        NSString *suffix = unit == 60 ? @"m" : (unit == 3600 ? @"h" : @"d");
        return [NSString stringWithFormat:@"%ld%@", (long)count, suffix];
    }
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = zone;
    NSDateComponents *parts = [calendar components:NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear fromDate:date];
    if (parts.year == [calendar component:NSCalendarUnitYear fromDate:now])
        return [NSString stringWithFormat:@"%02ld.%02ld", (long)parts.day, (long)parts.month];
    return [NSString stringWithFormat:@"%02ld.%02ld.%04ld", (long)parts.day, (long)parts.month, (long)parts.year];
}
