#pragma once
#import "../ModelAccess.h"

// Only the displayed controller is overridden. Retain the latest request from
// TikTok so leaving pause mode never forces looping on a single-play item.
static __weak id stoppedPlayer;
static BOOL requestedLoop;
static void (*nativeSetLoop)(id, SEL, _Bool);

static void LTSetSinglePlay(id player) {
    if (!nativeSetLoop || player == stoppedPlayer) return;
    SEL setter = NSSelectorFromString(@"setLoop:");
    id previous = stoppedPlayer;
    stoppedPlayer = nil;
    if (previous) nativeSetLoop(previous, setter, requestedLoop);
    if (!player) return;
    requestedLoop = LTFlag(player, @"loop");
    stoppedPlayer = player;
    nativeSetLoop(player, setter, NO);
}

static BOOL LTInstallSinglePlay(Class cls) {
    SEL setter = NSSelectorFromString(@"setLoop:");
    Method method = LTMethod(cls, setter, "v20@0:8B16");
    if (!method || !LTMethod(cls, NSSelectorFromString(@"loop"), "B16@0:8")) return NO;
    nativeSetLoop = (void *)method_getImplementation(method);
    IMP replacement = imp_implementationWithBlock(^(id player, _Bool loop) {
        if (NSThread.isMainThread && player == stoppedPlayer) {
            requestedLoop = loop;
            loop = NO;
        }
        nativeSetLoop(player, setter, loop);
    });
    class_replaceMethod(cls, setter, replacement, method_getTypeEncoding(method));
    return YES;
}
