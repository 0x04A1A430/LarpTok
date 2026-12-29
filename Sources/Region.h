#pragma once
#import <Foundation/Foundation.h>

static inline NSString *LTRegionFlag(id region) {
    if (![region isKindOfClass:NSString.class] || [region length] != 2 ||
        ![region canBeConvertedToEncoding:NSASCIIStringEncoding]) return nil;
    static NSSet *codes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ codes = [NSSet setWithArray:NSLocale.ISOCountryCodes]; });
    NSString *code = [region uppercaseString];
    if (![codes containsObject:code]) return nil;
    uint32_t letters[] = {0x1f1e6 + [code characterAtIndex:0] - 'A',
                          0x1f1e6 + [code characterAtIndex:1] - 'A'};
    return [[NSString alloc] initWithBytes:letters length:sizeof(letters)
                                  encoding:NSUTF32LittleEndianStringEncoding];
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
