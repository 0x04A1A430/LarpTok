#pragma once
#import "../Runtime/Visibility.h"

static inline BOOL LTCommentSpacing(Class cls, NSUserDefaults *prefs) {
    // Both versions are read independently. Don't mix alignment modes on a partial implementation.
    for (NSString *name in @[@"cellSpacingAlignV1", @"cellSpacingAlignV2"]) {
        if (!LTMethod(cls, NSSelectorFromString(name), "B16@0:8")) return NO;
    }
    LTOverrideFlag(cls, @"cellSpacingAlignV1", @"comments.typography", NO, prefs);
    LTOverrideFlag(cls, @"cellSpacingAlignV2", @"comments.typography", YES, prefs);
    LTOverrideFlag(cls, @"fixCommentUserNameLabel", @"comments.typography", YES, prefs);
    return YES;
}

typedef enum {
    LTCommentPlain, LTCommentRoot, LTCommentReply
} LTCommentStyle;

static inline LTCommentStyle LTCommentStyleForCell(id cell, BOOL enabled) {
    if (!enabled) return LTCommentPlain;
    id model = LTObject(cell, @"commentModel");
    SEL reply = NSSelectorFromString(@"isSubComment");
    Method getter = LTMethod(object_getClass(model), reply, "B16@0:8");
    if (!getter) return LTCommentPlain;
    return ((_Bool (*)(id, SEL))method_getImplementation(getter))(model, reply) ? LTCommentReply : LTCommentRoot;
}
