#import "../Runtime.h"
#import "PhotoPosition.h"

static __weak id visibleAlbum;

id LTVisibleAlbumController(void) { return visibleAlbum; }

static void saveSlide(id controller) {
    if (!controller || !LTEnabled(@"display.photoPosition")) return;
    id post = LTObject(controller, @"model");
    NSUInteger count = LTSlideCount(post);
    if (count < 2) return;
    SEL sel = NSSelectorFromString(@"currentIndex");
    Method getter = LTMethod(object_getClass(controller), sel, "Q16@0:8");
    if (!getter) return;
    NSUInteger index = ((NSUInteger (*)(id, SEL))method_getImplementation(getter))(controller, sel);
    LTRememberSlide(NSUserDefaults.standardUserDefaults, LTObject(post, @"itemID"), count, index);
}

static BOOL installInitialSlide(Class cls, BOOL section) {
    SEL sel = NSSelectorFromString(@"initialIndex");
    Method method = LTMethod(cls, sel, "q16@0:8");
    if (!method) return NO;
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, sel, imp_implementationWithBlock(^NSInteger(id owner) {
        NSInteger index = ((NSInteger (*)(id, SEL))prior)(owner, sel);
        if (index != 0 || !LTEnabled(@"display.photoPosition")) return index;
        id source = section ? owner : LTObject(owner, @"photoAlbumSectionViewModel");
        id post = LTObject(source, @"aweme");
        NSString *key = LTObject(post, @"itemID");
        if (!section && ![key isEqual:LTObject(owner, @"itemID")]) return index;
        return LTInitialSlide(NSUserDefaults.standardUserDefaults, key, LTSlideCount(post), index);
    }), method_getTypeEncoding(method));
    return YES;
}

void LTInstallPhotoPosition(void) {
    NSString *name = @"AWEPlayPhotoAlbumViewController";
    Class cls = NSClassFromString(name);
    SEL end = NSSelectorFromString(@"containerDidEndDisplaying");
    Method method = LTMethod(cls, end, "v16@0:8");
    if (!method || !LTMethod(cls, NSSelectorFromString(@"currentIndex"), "Q16@0:8")) {
        LTRecord(@"display.photoPosition", -1);
        return;
    }
    BOOL main = installInitialSlide(NSClassFromString(@"AWEPlayPhotoAlbumViewModel"), NO);
    BOOL section = installInitialSlide(NSClassFromString(@"AWEPlayPhotoAlbumSectionViewModel"), YES);
    LTRecord(@"display.photoPosition", main || section ? 0 : -1);
    if (!main && !section) return;
    LTAfter(name, @"containerWillDisplay", ^(id owner) { visibleAlbum = owner; });
    IMP prior = method_getImplementation(method);
    class_replaceMethod(cls, end, imp_implementationWithBlock(^(id owner) {
        // Read before reuse can reset the controller to its first page.
        saveSlide(owner);
        if (visibleAlbum == owner) visibleAlbum = nil;
        ((void (*)(id, SEL))prior)(owner, end);
    }), method_getTypeEncoding(method));
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { saveSlide(visibleAlbum); }];
    [center addObserverForName:@"LTOptionChanged" object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) {
            if ([note.object isEqual:@"display.photoPosition"] && !LTEnabled(@"display.photoPosition"))
                [NSUserDefaults.standardUserDefaults removeObjectForKey:LTPositionsKey];
        }];
}
