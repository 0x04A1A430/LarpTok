#import "../Sources/Feed/Warnings.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(!LTHideNotice(nil, YES, YES, YES));
        assert(!LTHideNotice(NSNull.null, YES, YES, YES));
        assert(!LTHideNotice(@"Inappropriate content", NO, NO, YES));
        assert(LTHideNotice(@"Sensitive Content", NO, YES, NO));
        assert(LTHideNotice(@"Неприемлемый контент", NO, YES, NO));
        assert(!LTHideNotice(@"Обычная подпись", NO, YES, YES));
        assert(LTHideNotice(@"Обычная подпись", YES, NO, NO));
        assert(LTHideNotice(@"Действия выполнены профессионалами.", NO, NO, YES));
        assert(LTHideNotice(@"Performed by trained professionals", NO, NO, YES));
        assert(!LTHideNotice(@"Dangerous actions", NO, NO, NO));
        assert(LTHideNotice(@"Dangerous acts", NO, NO, YES));
        assert(LTHideNotice(@"Не повторяйте эти действия", NO, NO, YES));
        assert(LTHideNotice(@"sensitive_content_inline", NO, YES, NO));
        assert(LTHidePassiveNotice(@"…", @"inappropriate_content", NO, YES, NO));
        assert(!LTHidePassiveNotice(@"18+", @"inappropriate_content", YES, YES, YES));
        assert(!LTHideNotice(@"The actions in this video are fictional", NO, NO, YES));
        assert(LTLocalizedNotice(@"sensible", @"Autre", @"Sensible") == LTNoticeSensitive);
        assert(LTLocalizedNotice(@"deporte", @"DEPORTE", nil) == LTNoticeStunt);
        assert(LTLocalizedNotice(@"", @"", @"") == LTNoticeOther);
        assert(LTHideNotice(@"Contenido\n  sensible", NO, YES, NO));
        assert(LTHideNotice(@"ACTIVITÉS\u00a0DANGEREUSES", NO, NO, YES));
        assert(LTHideNotice(@"민감한 콘텐츠", NO, YES, NO));
        assert(LTHideNotice(@"危険な行為", NO, NO, YES));
        assert(!LTHideNotice(@"Photosensitive content", YES, YES, YES));
        assert(!LTHideNotice(@"Age-restricted sensitive content", YES, YES, YES));
        assert(!LTHidePassiveNotice(@"…", @"photosensitiveWarning_fyf_body1", YES, YES, YES));
        assert(!LTHideNotice(@"   \n", YES, YES, YES));
        assert(LTHidePassiveNotice(@"…", @"info_bar_dangerous_acts", NO, NO, YES));
        assert(!LTHidePassiveNotice(@"…", @"info_bar_dangerous_acts", NO, YES, NO));
        assert(LTHidePassiveNotice(@"…", @"sensitive_content_inline", NO, YES, NO));
    }
}
