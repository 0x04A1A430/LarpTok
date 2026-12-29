#pragma once
#import "../ModelAccess.h"

// Keep a rolling one-minute budget across all visible reply threads.
typedef struct {
    NSTimeInterval next[12];
    NSUInteger index;
} LTReplyBudget;

static inline NSTimeInterval LTReplyWait(LTReplyBudget *budget, NSTimeInterval now) {
    NSTimeInterval delay = budget->next[budget->index] - now;
    if (delay > 0) return delay;
    budget->next[budget->index] = now + 60;
    budget->index = (budget->index + 1) % 12;
    return 0;
}

static inline BOOL LTRepliesLoading(id footer, id info) {
    return LTFlag(footer, @"isLoading") || LTFlag(info, @"isLoading") || LTFlag(info, @"isPreLoading");
}

static inline BOOL LTCanExpandReplies(id footer, id info, NSNumber *lastCount) {
    if (!info || LTObject(footer, @"subCommentInfo") != info) return NO;
    if (!LTFlag(footer, @"shouldExpandWhenTapped") || !LTFlag(info, @"canExpand")) return NO;
    if (LTRepliesLoading(footer, info)) return NO;
    id comments = LTObject(info, @"subComments");
    if (comments && ![comments isKindOfClass:NSArray.class]) return NO;
    // A failed request or a manual collapse must not trigger another tap.
    return !lastCount || [comments count] > lastCount.unsignedIntegerValue;
}

void LTInstallExpand(void);

#include "ReplyState.h"

LTReplyResult LTStepReply(id footer, NSObject *runToken);
void LTInstallReplyBatch(void);
BOOL LTBatchRunning(id view);
