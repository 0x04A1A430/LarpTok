#pragma once
#import "../ModelAccess.h"

// Keep UIKit's own font factories unchanged. Resolve TikTok's type scale
// and weight first, including its Dynamic Type adjustment.
static inline BOOL LTInstallFontFactories(Class fonts, Class descriptor, id (^convert)(id)) {
    Class owner = object_getClass(fonts);
    BOOL installed = NO;
    SEL resolve = NSSelectorFromString(@"resolvedFont");
    Method getter = LTMethod(descriptor, resolve, "@16@0:8");
    if (getter) {
        id (*original)(id, SEL) = (void *)method_getImplementation(getter);
        class_replaceMethod(descriptor, resolve, imp_implementationWithBlock(^id(id value) {
            return convert(original(value, resolve));
        }), method_getTypeEncoding(getter));
        installed = YES;
    }
    SEL config = NSSelectorFromString(@"tux_fontWithConfiguration:");
    Method factory = LTMethod(owner, config, "@24@0:8@16");
    if (factory) {
        id (*original)(id, SEL, id) = (void *)method_getImplementation(factory);
        class_replaceMethod(owner, config, imp_implementationWithBlock(^id(id cls, id value) {
            return convert(original(cls, config, value));
        }), method_getTypeEncoding(factory));
        installed = YES;
    }
    for (NSString *name in @[@"tux_fontOfClass:weight:", @"tux_oldFontOfClass:weight:"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = LTMethod(owner, sel, "@32@0:8q16q24");
        if (!method) continue;
        id (*original)(id, SEL, NSInteger, NSInteger) = (void *)method_getImplementation(method);
        class_replaceMethod(owner, sel, imp_implementationWithBlock(^id(id cls, NSInteger style, NSInteger weight) {
            return convert(original(cls, sel, style, weight));
        }), method_getTypeEncoding(method));
        installed = YES;
    }
    SEL scale = NSSelectorFromString(@"tux_fontOfClass:weight:scalingOption:");
    Method scaled = LTMethod(owner, scale, "@40@0:8q16q24q32");
    if (scaled) {
        id (*original)(id, SEL, NSInteger, NSInteger, NSInteger) = (void *)method_getImplementation(scaled);
        class_replaceMethod(owner, scale, imp_implementationWithBlock(^id(id cls, NSInteger style, NSInteger weight, NSInteger option) {
            return convert(original(cls, scale, style, weight, option));
        }), method_getTypeEncoding(scaled));
        installed = YES;
    }
    return installed;
}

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
