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

@interface CommentCollectionFixture : NSObject
@property(nonatomic) NSInteger updates;
@end
@implementation CommentCollectionFixture
- (void)configWithComment:(id)model { self.updates++; }
@end

@interface CommentTableFixture : NSObject
@property(nonatomic, strong) id commentModel;
@end
@implementation CommentTableFixture
- (void)configWithComment:(id)model { self.commentModel = model; }
@end

static void checkReuse(void) {
    CommentCollectionFixture *collection = [CommentCollectionFixture new];
    CommentTableFixture *table = [CommentTableFixture new];
    __block NSUInteger refreshes = 0;
    void (^refresh)(id) = ^(id cell) { assert(cell); refreshes++; };
    Class model = CommentPhotoFixture.class;
    assert(!LTWatchCommentBinding(NSObject.class, model, refresh));
    assert(LTWatchCommentBinding(collection.class, model, refresh));
    assert(LTWatchCommentBinding(table.class, model, refresh));
    id first = [CommentPhotoFixture new], second = [CommentPhotoFixture new];
    [collection configWithComment:first];
    assert(LTCellComment(collection) == first);
    [collection configWithComment:second];
    assert(LTCellComment(collection) == second);
    LTClearCellComment(collection);
    assert(!LTCellComment(collection));
    [collection configWithComment:first];
    [collection configWithComment:NSNull.null];
    assert(!LTCellComment(collection) && collection.updates == 4);
    [table configWithComment:first];
    assert(LTCellComment(table) == first);
    table.commentModel = second;
    assert(LTCellComment(table) == second);
    table.commentModel = nil;
    assert(!LTCellComment(table) && refreshes == 5);
}

int main(void) {
    @autoreleasepool {
        checkReuse();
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
