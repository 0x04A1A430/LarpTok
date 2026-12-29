#import "../Sources/Profile/Background.h"
#include <assert.h>

@interface LTProfileFixture : NSObject
@property(nonatomic, copy) NSString *userID;
// Match the iPhone's B encoding even on Intel macOS where BOOL is signed char.
@property(nonatomic) _Bool isPrivateAccount, privateAccount, forcePrivateAccount, isGeoBlockedProfile;
@property(nonatomic) _Bool isCurrentUser, isPhoto, isVideo;
@property(nonatomic, strong) LTProfileFixture *bgInfo, *videoAweme, *video, *downloadURL, *playURL;
@property(nonatomic, copy) NSArray *imageUrlList, *previewURLStrings, *URLList;
@end
@implementation LTProfileFixture
@end

int main(void) {
    @autoreleasepool {
        assert(LTBackgroundSlot(NO, YES, YES, YES) == LTEditorHidden);
        assert(LTBackgroundSlot(YES, YES, YES, YES) == LTEditorFooter);
        assert(LTBackgroundSlot(YES, NO, YES, YES) == LTEditorBar);
        assert(LTBackgroundSlot(YES, NO, NO, YES) == LTEditorHeader);
        assert(LTBackgroundSlot(YES, NO, NO, NO) == LTEditorHidden);
        LTProfileFixture *user = [LTProfileFixture new], *request = [LTProfileFixture new];
        LTMediaType type = LTVideo;
        user.userID = request.userID = @"123";
        request.bgInfo = [LTProfileFixture new];
        request.bgInfo.isPhoto = YES;
        request.bgInfo.imageUrlList = @[@"file:///photo", @"http://example.invalid/photo", @"https://example.invalid/photo"];
        request.bgInfo.previewURLStrings = @[@"https://example.invalid/thumb"];
        assert([LTBackgroundMedia(request, user, &type).path isEqual:@"/photo"]);
        assert(type == LTImage);
        for (NSString *flag in @[@"privateAccount", @"isPrivateAccount", @"forcePrivateAccount", @"isGeoBlockedProfile"]) {
            [user setValue:@YES forKey:flag];
            assert(!LTBackgroundMedia(request, user, &type));
            [user setValue:@NO forKey:flag];
        }
        request.isCurrentUser = YES;
        assert(!LTBackgroundMedia(request, user, &type));
        request.isCurrentUser = NO;
        request.userID = @"456";
        assert(!LTBackgroundMedia(request, user, &type));
        request.userID = user.userID;
        request.bgInfo.isPhoto = NO;
        assert(!LTBackgroundMedia(request, user, &type));
        request.bgInfo.isPhoto = YES;
        request.bgInfo.isVideo = YES;
        assert(!LTBackgroundMedia(request, user, &type));
        request.bgInfo.isPhoto = NO;
        assert(!LTBackgroundMedia(request, user, &type));
        request.bgInfo.videoAweme = [LTProfileFixture new];
        LTProfileFixture *video = [LTProfileFixture new];
        request.bgInfo.videoAweme.video = video;
        video.playURL = [LTProfileFixture new];
        video.playURL.URLList = @[@"file:///clip", @"https://example.invalid/stream"];
        assert([LTBackgroundMedia(request, user, &type).path isEqual:@"/stream"]);
        assert(type == LTVideo);
        video.downloadURL = [LTProfileFixture new];
        video.downloadURL.URLList = @[@"https://example.invalid/movie"];
        assert([LTBackgroundMedia(request, user, &type).path isEqual:@"/movie"]);
        user.isPrivateAccount = YES;
        assert(!LTBackgroundMedia(request, user, &type));
        user.isPrivateAccount = NO;
        video.downloadURL.URLList = video.playURL.URLList = @[];
        assert(!LTBackgroundMedia(request, user, &type));
        request.bgInfo.isVideo = NO;
        request.bgInfo.isPhoto = YES;
        request.bgInfo.imageUrlList = @[];
        assert([LTBackgroundMedia(request, user, &type).path isEqual:@"/thumb"]);
        request.bgInfo.previewURLStrings = @[];
        assert(!LTBackgroundMedia(request, user, &type));
    }
}
