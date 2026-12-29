#import "../Sources/Profile/FollowSearch.h"
#include <assert.h>

@interface LTFollowUser : NSObject
@property(nonatomic, copy) NSString *userID, *nickname, *mentionUniqueID, *uniqueIDForShow;
@end
@implementation LTFollowUser
@end

@interface TTKFanStarFollowerSectionModel : NSObject
@property(nonatomic, copy) NSArray *users;
@end
@implementation TTKFanStarFollowerSectionModel
@end

@interface TTKFanStarFollowingSectionModel : NSObject
@property(nonatomic, copy) NSArray *users;
@end
@implementation TTKFanStarFollowingSectionModel
@end

@interface LTFollowList : NSObject
@property(nonatomic, strong) id adapter;
@property(nonatomic, copy) NSArray *sections;
@end
@implementation LTFollowList
- (id)objectsForListAdapter:(id)adapter { return adapter == self.adapter ? self.sections : nil; }
@end

int main(void) {
    @autoreleasepool {
        LTFollowList *list = [LTFollowList new];
        TTKFanStarFollowerSectionModel *fans = [TTKFanStarFollowerSectionModel new];
        TTKFanStarFollowingSectionModel *following = [TTKFanStarFollowingSectionModel new];
        LTFollowUser *one = [LTFollowUser new], *two = [LTFollowUser new];
        one.userID = @"12";
        one.nickname = @"  Анна ";
        one.uniqueIDForShow = @"@alice";
        two.userID = @"34";
        two.nickname = @"Alice";
        two.mentionUniqueID = @"dora";
        fans.users = @[one, NSNull.null];
        following.users = @[one, two];
        list.sections = @[fans, NSNull.null, following];
        assert(!LTLoadedFollowRows(list).count);
        list.adapter = [NSObject new];
        NSArray *rows = LTLoadedFollowRows(list);
        assert(rows.count == 2);
        one.nickname = @"changed";
        assert(LTFilterFollowRows(rows, @" АННА ").count == 1);
        assert(LTFilterFollowRows(rows, @"Alice").count == 2);
        assert(LTFilterFollowRows(rows, @"@Ali").count == 1);
        assert(LTFilterFollowRows(rows, @"@dora").count == 1);
        assert(LTFilterFollowRows(rows, @"  ").count == 2);
        assert(!LTFilterFollowRows(rows, @"@missing").count);
        NSMutableArray *large = [NSMutableArray array];
        for (NSInteger i = 0; i < 5100; i++) [large addObject:rows.firstObject];
        [large addObject:rows.lastObject];
        assert(LTFilterFollowRows(large, @"@dora").count == 1);
    }
}
