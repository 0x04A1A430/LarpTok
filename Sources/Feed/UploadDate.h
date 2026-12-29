#pragma once
#import <Foundation/Foundation.h>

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
