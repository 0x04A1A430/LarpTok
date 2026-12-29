#pragma once
#import <Foundation/Foundation.h>

typedef enum { LTNoticeOther, LTNoticeSensitive, LTNoticeStunt } LTNoticeType;

static inline NSString *LTNoticeLine(NSString *text) {
    if (![text isKindOfClass:NSString.class] || !text.length || text.length > 1024) return nil;
    NSArray *parts = [text.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *part in parts) if (part.length) [words addObject:part];
    return [words componentsJoinedByString:@" "];
}

static inline LTNoticeType LTNoticeKind(NSString *line) {
    if (!line.length) return LTNoticeOther;
    if ([line isEqual:@"info_bar_dangerous_acts"]) return LTNoticeStunt;
    if ([line isEqual:@"sensitive_content_inline"] || [line isEqual:@"inappropriate_content"]) return LTNoticeSensitive;
    for (NSString *phrase in @[@"inappropriate content", @"sensitive content", @"неприемлемый контент",
        @"неприемлемом контенте", @"чувствительный контент", @"контент может быть неприятен",
        @"делікатний контент", @"неприйнятний контент", @"contenido sensible", @"contenido inapropiado",
        @"conteúdo sensível", @"conteúdo impróprio", @"contenu sensible", @"contenu inapproprié",
        @"sensible inhalte", @"unangemessene inhalte", @"contenuti sensibili", @"wrażliwe treści",
        @"hassas içerik", @"konten sensitif", @"محتوى حساس", @"センシティブなコンテンツ",
        @"민감한 콘텐츠", @"敏感内容", @"敏感內容"])
        if ([line containsString:phrase]) return LTNoticeSensitive;
    for (NSString *phrase in @[@"performed by professionals", @"performed by trained professionals",
        @"dangerous activity", @"dangerous actions", @"dangerous acts", @"do not attempt",
        @"could result in serious injury", @"опасные действия", @"опасные трюки",
        @"трюки выполнены", @"не повторяйте", @"профессиональными спортсменами",
        @"выполнены профессионалами", @"выполняют профессионалы", @"не пытайтесь повторить",
        @"небезпечні дії", @"не намагайтеся повторити", @"realizadas por profesionales",
        @"actividades peligrosas", @"realizadas por profissionais", @"ações perigosas",
        @"réalisées par des professionnels", @"activités dangereuses", @"gefährliche handlungen",
        @"von profis durchgeführt", @"azioni pericolose", @"niebezpieczne czynności",
        @"tehlikeli hareketler", @"tindakan berbahaya", @"أفعال خطيرة", @"危険な行為",
        @"위험한 행동", @"危险动作", @"危險動作"])
        if ([line containsString:phrase]) return LTNoticeStunt;
    return LTNoticeOther;
}

static inline LTNoticeType LTLocalizedNotice(NSString *line, NSString *danger, NSString *sensitive) {
    if (!line.length) return LTNoticeOther;
    if ([line isEqual:LTNoticeLine(danger)]) return LTNoticeStunt;
    if ([line isEqual:LTNoticeLine(sensitive)]) return LTNoticeSensitive;
    return LTNoticeKind(line);
}

static inline BOOL LTHidePassiveNotice(id text, NSString *identifier, BOOL all, BOOL sensitive, BOOL stunt) {
    if (!all && !sensitive && !stunt) return NO;
    NSString *line = LTNoticeLine(text);
    if (!line.length) return NO;
    if ([identifier localizedCaseInsensitiveContainsString:@"photosensitive"] ||
        [identifier localizedCaseInsensitiveContainsString:@"age_restrict"] ||
        [identifier localizedCaseInsensitiveContainsString:@"consent"]) return NO;
    // Never confuse photosensitivity with the generic sensitive-content label.
    for (NSString *phrase in @[@"photosensitive", @"photosensitivity", @"flashing lights", @"seizure",
        @"эпилеп", @"фоточувствитель", @"вспышки света", @"возрастн", @"age-restricted", @"age restricted",
        @"18+", @"confirm your age", @"подтвердите возраст", @"watch anyway", @"всё равно посмотреть",
        @"restricción de edad", @"restrição de idade", @"limite d’âge", @"altersbeschränkung",
        @"fotosensib", @"photosensib", @"epilep", @"光敏", @"年齢制限", @"연령 제한"])
        if ([line containsString:phrase]) return NO;
    if (all) return YES;
    if ([identifier isEqual:@"info_bar_dangerous_acts"]) return stunt;
    if ([identifier isEqual:@"sensitive_content_inline"] || [identifier isEqual:@"inappropriate_content"]) return sensitive;
    NSBundle *bundle = NSBundle.mainBundle;
    if ([line isEqual:LTNoticeLine([bundle localizedStringForKey:@"inappropriate_content" value:nil table:nil])])
        return sensitive;
    LTNoticeType kind = LTLocalizedNotice(line,
        [bundle localizedStringForKey:@"info_bar_dangerous_acts" value:nil table:nil],
        [bundle localizedStringForKey:@"sensitive_content_inline" value:nil table:nil]);
    return (kind == LTNoticeSensitive && sensitive) || (kind == LTNoticeStunt && stunt);
}

static inline BOOL LTHideNotice(id text, BOOL all, BOOL sensitive, BOOL stunt) {
    return LTHidePassiveNotice(text, nil, all, sensitive, stunt);
}
