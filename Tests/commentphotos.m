#import "../Sources/Comments/CommentPhotos.h"
#include <assert.h>

@interface CommentPhotoFixture : NSObject
@property(nonatomic, copy) NSArray *imageList, *URLList;
@property(nonatomic, strong) CommentPhotoFixture *originUrl, *cropUrl;
@end
@implementation CommentPhotoFixture
@end

static CommentPhotoFixture *address(NSString *url) {
    CommentPhotoFixture *item = [CommentPhotoFixture new];
    item.URLList = @[NSNull.null, url];
    return item;
}

int main(void) {
    @autoreleasepool {
        CommentPhotoFixture *comment = [CommentPhotoFixture new];
        assert(!LTCommentPhotos(nil).count && !LTCommentPhotos(comment).count);
        CommentPhotoFixture *first = [CommentPhotoFixture new], *second = [CommentPhotoFixture new];
        first.originUrl = address(@"https://example.invalid/original");
        first.cropUrl = address(@"https://example.invalid/preview");
        second.originUrl = address(@"file:///private");
        second.cropUrl = address(@"https://example.invalid/fallback");
        comment.imageList = @[first, NSNull.null, second, first];
        NSArray<NSURL *> *photos = LTCommentPhotos(comment);
        assert(photos.count == 2);
        assert([photos[0].absoluteString isEqual:@"https://example.invalid/original"]);
        assert([photos[1].absoluteString isEqual:@"https://example.invalid/fallback"]);
        second.cropUrl = address(@"https://user@example.invalid/invalid");
        comment.imageList = @[second];
        assert(!LTCommentPhotos(comment).count);
    }
}
