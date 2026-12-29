#pragma once
#import <Foundation/Foundation.h>

typedef enum { LTNoticeOther, LTNoticeSensitive, LTNoticeStunt } LTNoticeType;

static inline LTNoticeType LTNoticeKind(NSString *text) {
    if (![text isKindOfClass:NSString.class] || !text.length) return LTNoticeOther;
    NSString *line = [text.lowercaseString stringByReplacingOccurrencesOfString:@"\u00a0" withString:@" "];
    for (NSString *phrase in @[@"inappropriate content", @"sensitive content", @"неприемлемый контент",
        @"неприемлемом контенте", @"чувствительный контент", @"контент может быть неприятен"])
        if ([line containsString:phrase]) return LTNoticeSensitive;
    for (NSString *phrase in @[@"performed by professionals", @"performed by trained professionals",
        @"dangerous activity", @"dangerous actions", @"опасные действия", @"опасные трюки",
        @"выполнены профессионалами", @"выполняют профессионалы", @"не пытайтесь повторить"])
        if ([line containsString:phrase]) return LTNoticeStunt;
    return LTNoticeOther;
}

static inline BOOL LTHideNotice(id text, BOOL all, BOOL sensitive, BOOL stunt) {
    if (![text isKindOfClass:NSString.class] || ![text length]) return NO;
    if (all) return YES;
    LTNoticeType kind = LTNoticeKind(text);
    return (kind == LTNoticeSensitive && sensitive) || (kind == LTNoticeStunt && stunt);
}
