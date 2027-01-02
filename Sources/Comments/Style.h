#pragma once
#import "../Runtime/Visibility.h"

// Bound comment for cells without a native commentModel getter. Declared here
// because both CommentPhotos.h (binding) and style resolution need the key.
static char LTBoundCommentKey;

typedef enum {
    LTCommentPlain, LTCommentRoot, LTCommentReply
} LTCommentStyle;

static inline LTCommentStyle LTCommentStyleForCell(id cell, BOOL enabled) {
    if (!enabled) return LTCommentPlain;
    id model = LTObject(cell, @"commentModel") ?: objc_getAssociatedObject(cell, &LTBoundCommentKey);
    SEL reply = NSSelectorFromString(@"isSubComment");
    Method getter = LTMethod(object_getClass(model), reply, "B16@0:8");
    if (!getter) return LTCommentPlain;
    return ((_Bool (*)(id, SEL))method_getImplementation(getter))(model, reply) ? LTCommentReply : LTCommentRoot;
}
