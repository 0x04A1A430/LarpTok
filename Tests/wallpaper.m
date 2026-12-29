#import "../Sources/Profile/Wallpaper.h"
#include <assert.h>

@interface WallpaperFixture : NSObject
@property(nonatomic) NSInteger group;
@end
@implementation WallpaperFixture
- (NSInteger)profileBgInAllowList { return self.group; }
+ (NSInteger)profileBgInAllowList { return 0; }
@end

@interface WallpaperWrongType : NSObject @end
@implementation WallpaperWrongType
- (_Bool)profileBgInAllowList { return 0; }
@end

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        WallpaperFixture *view = [WallpaperFixture new];
        assert(!LTEnableWallpaper(Nil, prefs));
        assert(!LTEnableWallpaper(WallpaperWrongType.class, prefs));
        assert(LTEnableWallpaper(WallpaperFixture.class, prefs));
        assert(LTEnableWallpaper(object_getClass(WallpaperFixture.class), prefs));
        [prefs setBool:YES forKey:@"larptok.profile.background"];
        assert([view profileBgInAllowList] == 0 && [WallpaperFixture profileBgInAllowList] == 0);
        [prefs setBool:YES forKey:@"larptok.profile.enableBackground"];
        assert([view profileBgInAllowList] == 1 && [WallpaperFixture profileBgInAllowList] == 1);
        view.group = 3;
        assert([view profileBgInAllowList] == 3);
        [prefs setBool:NO forKey:@"larptok.profile.enableBackground"];
        assert([view profileBgInAllowList] == 3 && [WallpaperFixture profileBgInAllowList] == 0);
        view.group = 0;
        assert([view profileBgInAllowList] == 0);
    }
}
