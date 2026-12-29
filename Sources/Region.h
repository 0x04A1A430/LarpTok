#pragma once
#import <Foundation/Foundation.h>

static inline NSString *LTRegionCode(id region) {
    if (![region isKindOfClass:NSString.class] || [region length] != 2 ||
        ![region canBeConvertedToEncoding:NSASCIIStringEncoding]) return nil;
    static NSSet *codes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ codes = [NSSet setWithArray:NSLocale.ISOCountryCodes]; });
    NSString *code = [region uppercaseString];
    return [codes containsObject:code] ? code : nil;
}

static inline NSString *LTRegionFlag(id region) {
    NSString *code = LTRegionCode(region);
    if (!code) return nil;
    uint32_t letters[] = {0x1f1e6 + [code characterAtIndex:0] - 'A',
                          0x1f1e6 + [code characterAtIndex:1] - 'A'};
    return [[NSString alloc] initWithBytes:letters length:sizeof(letters)
                                  encoding:NSUTF32LittleEndianStringEncoding];
}

typedef enum {
    LTRegionOff, LTRegionRussia, LTRegionBasic, LTRegionFull
} LTRegionMode;

static inline LTRegionMode LTReadRegionMode(NSString *mode) {
    if ([mode isEqual:@"ru"]) return LTRegionRussia;
    if ([mode isEqual:@"basic"]) return LTRegionBasic;
    if ([mode isEqual:@"full"]) return LTRegionFull;
    return LTRegionOff;
}

static inline id LTRegionAdjusted(id value, LTRegionMode mode, NSString *target) {
    if (mode == LTRegionOff || ![value isKindOfClass:NSString.class]) return value;
    NSString *destination = LTRegionCode(target);
    if (!destination) return value;
    NSString *code = LTRegionCode(value);
    if (!code && [value length] == 3 && [value caseInsensitiveCompare:@"RUS"] == NSOrderedSame)
        code = @"RU";
    if (!code || [code isEqual:destination] || (mode == LTRegionRussia && ![code isEqual:@"RU"])) return value;
    return destination;
}

static inline NSAttributedString *LTFeedName(NSAttributedString *source, id handle, id region) {
    if (!source.length) return source;
    NSString *flag = LTRegionFlag(region);
    BOOL username = [handle isKindOfClass:NSString.class] && [handle length] > 0;
    if (!username && !flag) return source;
    NSMutableAttributedString *result = [source mutableCopy];
    if (username) {
        NSString *name = [handle hasPrefix:@"@"] ? handle : [@"@" stringByAppendingString:handle];
        [result replaceCharactersInRange:NSMakeRange(0, result.length) withString:name];
    }
    if (flag && ![result.string hasSuffix:flag])
        [result appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:flag]]];
    return result;
}
