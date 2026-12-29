#import "../Sources/Profile/Wallpaper.h"
#include <assert.h>

@interface WallpaperFixture : NSObject
@property(nonatomic, copy) NSString *userID;
@property(nonatomic) NSUInteger launches;
@property(nonatomic) _Bool busy, retry;
@end
@implementation WallpaperFixture
- (id)profileBackgroundChangeButton { return nil; }
- (_Bool)p_isProfileBackgroundChangeButtonSpinnerVisible { return self.busy; }
- (_Bool)p_isSocialAvatarGenerationFailed { return self.retry; }
- (void)p_didTapProfileBackgroundChangeButton { self.launches++; }
- (void)p_runProfileBackgroundFlowWithBgInfo:(id)info sourceView:(id)view {}
@end

@interface WallpaperWrongType : NSObject @end
@implementation WallpaperWrongType
- (_Bool)p_didTapProfileBackgroundChangeButton { return 0; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        WallpaperFixture *view = [WallpaperFixture new];
        assert(!LTWallpaperEditorSupported(Nil));
        assert(!LTWallpaperEditorSupported(WallpaperWrongType.class));
        assert(LTWallpaperEditorSupported(WallpaperFixture.class));
        view.userID = @"123";
        [prefs setBool:YES forKey:@"larptok.profile.background"];
        assert(!LTStartWallpaperEditor(view, @"123", prefs));
        [prefs setBool:YES forKey:@"larptok.profile.enableBackground"];
        assert(!LTStartWallpaperEditor(view, nil, prefs));
        assert(!LTStartWallpaperEditor(view, @"456", prefs));
        view.userID = @"0";
        assert(!LTStartWallpaperEditor(view, @"0", prefs));
        view.userID = @"123";
        view.busy = 1;
        assert(!LTStartWallpaperEditor(view, @"123", prefs));
        view.busy = 0;
        view.retry = 1;
        assert(!LTStartWallpaperEditor(view, @"123", prefs));
        view.retry = 0;
        assert(view.launches == 0);
        assert(LTStartWallpaperEditor(view, @"123", prefs));
        assert(view.launches == 1);
        [prefs setBool:NO forKey:@"larptok.profile.enableBackground"];
        assert(!LTStartWallpaperEditor(view, @"123", prefs));
        assert(view.launches == 1);
    }
}
