#pragma once
#import <Foundation/Foundation.h>

static inline NSCharacterSet *LTProtectedGlyphs(void) {
    static NSCharacterSet *glyphs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *set = [NSMutableCharacterSet characterSetWithCharactersInString:@"\uFFFC\uFE0E\uFE0F\u20E3\u200D"];
        [set addCharactersInRange:NSMakeRange(0xE000, 0x1900)];
        [set addCharactersInRange:NSMakeRange(0xF0000, 0x20000)];
        [set addCharactersInRange:NSMakeRange(0x1F000, 0x1000)];
        [set addCharactersInRange:NSMakeRange(0x2600, 0x200)];
        glyphs = set.copy;
    });
    return glyphs;
}

static inline NSAttributedString *LTFontRuns(NSAttributedString *source, NSString *key, NSString *attachment,
                                            id fallback, id (^replace)(id)) {
    if (!source.length) return source;
    __block NSMutableAttributedString *result = nil;
    NSString *text = source.string;
    [source enumerateAttributesInRange:NSMakeRange(0, text.length) options:0
        usingBlock:^(NSDictionary *attrs, NSRange range, BOOL *stop) {
            (void)stop;
            if (attrs[attachment] || attrs[@"YYTextAttachment"] || attrs[@"CTRunDelegate"]) return;
            id original = attrs[key] ?: fallback;
            id font = replace(original);
            if (!font || [font isEqual:original]) return;
            NSUInteger end = NSMaxRange(range);
            // A color or link boundary can fall between a keycap and its selector.
            // Inspect the entire cluster but only edit within the original run.
            NSRange search = [text rangeOfComposedCharacterSequencesForRange:range];
            while (range.location < end) {
                NSRange match = [text rangeOfCharacterFromSet:LTProtectedGlyphs() options:0 range:search];
                NSRange cluster = match.location == NSNotFound ? NSMakeRange(end, 0)
                    : [text rangeOfComposedCharacterSequencesForRange:match];
                if (cluster.location > range.location) {
                    if (!result) result = source.mutableCopy;
                    [result addAttribute:key value:font range:NSMakeRange(range.location, cluster.location - range.location)];
                }
                NSUInteger next = NSMaxRange(cluster);
                if (next >= end) break;
                search = NSMakeRange(next, NSMaxRange(search) - next);
                range = NSMakeRange(next, end - next);
            }
        }];
    return result ?: source;
}
