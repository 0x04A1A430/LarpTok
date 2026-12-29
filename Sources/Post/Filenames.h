#pragma once
#import <Foundation/Foundation.h>

static inline NSString *LTPostName(id author, id caption) {
    NSMutableArray *parts = [NSMutableArray array];
    NSCharacterSet *unsafe = NSCharacterSet.alphanumericCharacterSet.invertedSet;
    for (id text in @[author ?: @"", caption ?: @""]) {
        if (![text isKindOfClass:NSString.class]) continue;
        for (NSString *part in [text componentsSeparatedByCharactersInSet:unsafe]) {
            if (parts.count >= 8) break;
            if (part.length) [parts addObject:part];
        }
    }
    NSString *name = [parts componentsJoinedByString:@"-"];
    if (name.length > 56) name = [name substringToIndex:[name rangeOfComposedCharacterSequenceAtIndex:56].location];
    return name.length ? name : @"LarpTok";
}

static inline NSString *LTExportName(NSString *base, NSUInteger index, NSUInteger total, NSString *extension) {
    NSString *stem = total > 1 ? [NSString stringWithFormat:@"%@-%03lu", base, (unsigned long)index + 1] : base;
    return [stem stringByAppendingPathExtension:extension];
}
