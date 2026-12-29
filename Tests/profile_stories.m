#import "../Sources/Profile/Stories.h"
#include <assert.h>

@interface AWEAwemeModel : NSObject
@property(nonatomic) _Bool isStory, isStoryPhoto, disableDownload, preventDownload;
@property(nonatomic) _Bool isPrivate, isNotPublic, isFriendVisible, deleted;
@property(nonatomic, copy) NSString *userID, *itemID;
@property(nonatomic, strong) NSNumber *createTime;
@property(nonatomic, copy) NSArray *URLList;
@end
@implementation AWEAwemeModel
- (id)aweme { return self; }
- (id)userStory { return self; }
- (id)stories { return @[self, self, NSNull.null]; }
- (id)items { return @[self]; }
- (id)author { return self; }
- (id)status { return self; }
- (id)video { return self; }
- (id)downloadURL { return self; }
- (id)photoAlbum { return self; }
- (id)photos { return @[self, self]; }
- (id)userWatermarkedPhotoURL { return self; }
@end

int main(void) {
    @autoreleasepool {
        AWEAwemeModel *post = [AWEAwemeModel new];
        post.itemID = @"01";
        post.userID = @"123";
        post.createTime = @(NSDate.date.timeIntervalSince1970 - 20);
        post.URLList = @[@"https://example.invalid/media"];
        assert(!LTProfileStories(post, @"123").count);
        post.isStory = 1;
        assert(!LTProfileStories(post, @"456").count);
        assert(LTProfileStories(post, @"123").count == 1);
        assert(LTProfileStoryURLs(post, @"123").count == 1);
        post.isStoryPhoto = 1;
        assert(LTProfileStoryURLs(post, @"123").count == 2);
        for (NSString *key in @[@"disableDownload", @"preventDownload", @"isPrivate", @"isNotPublic", @"isFriendVisible", @"deleted"]) {
            [post setValue:@YES forKey:key];
            assert(!LTProfileStories(post, @"123").count);
            [post setValue:@NO forKey:key];
        }
        post.createTime = @(NSDate.date.timeIntervalSince1970 - 86401);
        assert(!LTProfileStories(post, @"123").count);
        post.createTime = @(NSDate.date.timeIntervalSince1970 - 10);
        post.URLList = @[];
        assert(!LTProfileStories(post, @"123").count);
    }
}
