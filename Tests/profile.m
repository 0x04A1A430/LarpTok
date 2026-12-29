#import "../Sources/Profile/Background.h"
#include <assert.h>

@interface LTProfileFixture : NSObject
@property(nonatomic, copy) NSString *userID;
// Match the iPhone's B encoding even on Intel macOS where BOOL is signed char.
@property(nonatomic) _Bool isPrivateAccount, privateAccount, forcePrivateAccount, isGeoBlockedProfile;
@property(nonatomic) _Bool isCurrentUser, isPhoto;
@property(nonatomic, strong) LTProfileFixture *bgInfo;
@property(nonatomic, copy) NSArray *imageUrlList, *previewURLStrings;
@end
@implementation LTProfileFixture
@end

int main(void) {
    @autoreleasepool {
        LTProfileFixture *user = [LTProfileFixture new], *request = [LTProfileFixture new];
        user.userID = request.userID = @"123";
        request.bgInfo = [LTProfileFixture new];
        request.bgInfo.isPhoto = YES;
        request.bgInfo.imageUrlList = @[@"file:///photo", @"http://example.invalid/photo", @"https://example.invalid/photo"];
        request.bgInfo.previewURLStrings = @[@"https://example.invalid/thumb"];
        assert([LTBackgroundPhoto(request, user).path isEqual:@"/photo"]);
        for (NSString *flag in @[@"privateAccount", @"isPrivateAccount", @"forcePrivateAccount", @"isGeoBlockedProfile"]) {
            [user setValue:@YES forKey:flag];
            assert(!LTBackgroundPhoto(request, user));
            [user setValue:@NO forKey:flag];
        }
        request.isCurrentUser = YES;
        assert(!LTBackgroundPhoto(request, user));
        request.isCurrentUser = NO;
        request.userID = @"456";
        assert(!LTBackgroundPhoto(request, user));
        request.userID = user.userID;
        request.bgInfo.isPhoto = NO;
        assert(!LTBackgroundPhoto(request, user));
        request.bgInfo.isPhoto = YES;
        request.bgInfo.imageUrlList = @[];
        assert([LTBackgroundPhoto(request, user).path isEqual:@"/thumb"]);
        request.bgInfo.previewURLStrings = @[];
        assert(!LTBackgroundPhoto(request, user));
    }
}
