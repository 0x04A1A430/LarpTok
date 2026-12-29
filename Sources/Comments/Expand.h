#pragma once
#import "../ModelAccess.h"

static inline BOOL LTCanExpandReplies(id footer, id info, NSNumber *lastCount) {
    if (!info || LTObject(footer, @"subCommentInfo") != info) return NO;
    if (!LTFlag(footer, @"shouldExpandWhenTapped") || !LTFlag(info, @"canExpand")) return NO;
    if (LTFlag(footer, @"isLoading") || LTFlag(info, @"isLoading") || LTFlag(info, @"isPreLoading")) return NO;
    id comments = LTObject(info, @"subComments");
    if (comments && ![comments isKindOfClass:NSArray.class]) return NO;
    // A failed request or a manual collapse must not trigger another tap.
    return !lastCount || [comments count] > lastCount.unsignedIntegerValue;
}

void LTInstallExpand(void);
