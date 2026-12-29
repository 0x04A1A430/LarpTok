#pragma once
#import <Foundation/Foundation.h>

typedef void (^LTLinkResult)(BOOL opened);

// Two navigation delegates can report one tap. Share the result until the
// caller clears the entry, including failures that need an in-app fallback.
static inline BOOL LTBeginLink(NSMutableDictionary *requests, NSURL *url, LTLinkResult result) {
    id pending = requests[url];
    if ([pending isKindOfClass:NSNumber.class]) {
        result([pending boolValue]);
        return NO;
    }
    if (pending) {
        [pending addObject:[result copy]];
        return NO;
    }
    requests[url] = [NSMutableArray arrayWithObject:[result copy]];
    return YES;
}

static inline void LTFinishLink(NSMutableDictionary *requests, NSURL *url, BOOL opened) {
    NSArray *callbacks = requests[url];
    if (![callbacks isKindOfClass:NSArray.class]) return;
    requests[url] = @(opened);
    for (LTLinkResult callback in callbacks) callback(opened);
}
