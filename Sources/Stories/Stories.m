#import "../Runtime.h"
#import "Report.h"

extern void LTInstallStoryButton(void);

void LTInstallStories(void) {
    LTInstallStoryButton();
    BOOL available = LTBindStoryReports(NSClassFromString(@"TTKStoryManager"), ^BOOL{
        if (!LTStoryLocalOnly(NSUserDefaults.standardUserDefaults)) return NO;
        LTRecord(@"story.noReport", 1);
        return YES;
    });
    LTRecord(@"story.noReport", available ? 0 : -1);
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"larptok.story.reportAvailable": @(available)}];
    Class gestures = NSClassFromString(@"TTKStoryFeedGestureManager");
    SEL tap = NSSelectorFromString(@"onDoubleTap:");
    Method m = LTMethod(gestures, tap, "v24@0:8@16");
    LTRecord(@"story.doubleTap", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        class_replaceMethod(gestures, tap, imp_implementationWithBlock(^(id owner, id gesture) {
            if (LTEnabled(@"story.doubleTap")) LTRecord(@"story.doubleTap", 1);
            else ((void(*)(id,SEL,id))prior)(owner, tap, gesture);
        }), method_getTypeEncoding(m));
    }
    Class photos = NSClassFromString(@"TTKStoryPhotoPlayerController");
    SEL begin = NSSelectorFromString(@"progressControllerShouldBegin:");
    m = LTMethod(photos, begin, "B24@0:8@16");
    LTRecord(@"story.freeze", m ? 0 : -1);
    if (m) {
        IMP prior = method_getImplementation(m);
        class_replaceMethod(photos, begin, imp_implementationWithBlock(^BOOL(id owner, id controller) {
            if (LTEnabled(@"story.freeze")) {
                LTRecord(@"story.freeze", 1);
                return NO;
            }
            return ((BOOL(*)(id,SEL,id))prior)(owner, begin, controller);
        }), method_getTypeEncoding(m));
    }
    Class videos = NSClassFromString(@"TTKStoryVideoPlayerControllerWrapper");
    SEL loop = NSSelectorFromString(@"playerWillLoopPlaying:");
    SEL restart = NSSelectorFromString(@"restartPlay");
    m = LTMethod(videos, loop, "v24@0:8@16");
    Method replay = LTMethod(videos, restart, "v16@0:8");
    LTRecord(@"story.loop", m && replay ? 0 : -1);
    if (m && replay) {
        IMP prior = method_getImplementation(m);
        class_replaceMethod(videos, loop, imp_implementationWithBlock(^(id owner, id player) {
            if (LTEnabled(@"story.loop") && NSThread.isMainThread) {
                LTRecord(@"story.loop", 1);
                ((void(*)(id,SEL))method_getImplementation(replay))(owner, restart);
                return;
            }
            ((void(*)(id,SEL,id))prior)(owner, loop, player);
        }), method_getTypeEncoding(m));
    }
}
