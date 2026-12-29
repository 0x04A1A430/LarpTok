#import "../Sources/Profile/FollowSearch.h"
#include <assert.h>

@interface LTFollowUser : NSObject
@property(nonatomic, copy) NSString *userID, *nickname, *mentionUniqueID, *uniqueIDForShow, *displayName;
@end
@implementation LTFollowUser
@end

@interface TTKFanStarFollowerSectionModel : NSObject
@property(nonatomic, copy) NSArray *users, *loadedUsers;
@property(nonatomic) _Bool showFollowerTruncationNoticeInOtherFollowerList;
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
@property(nonatomic, strong) id director;
@property(nonatomic) _Bool isRequesting, isSortChanging, isSearching, hasReachedListEnd;
@property(nonatomic) _Bool hasListMore, reachMaximumUserCount;
@property(nonatomic) NSInteger requests;
@property(nonatomic, copy) NSArray *sections;
@end
@implementation LTFollowList
- (void)loadMore { self.requests++; self.isRequesting = YES; }
- (id)objectsForListAdapter:(id)adapter { return adapter == self.adapter ? self.sections : nil; }
@end

int main(void) {
    @autoreleasepool {
        LTFollowList *list = [LTFollowList new];
        LTFollowList *director = [LTFollowList new];
        assert(!LTLoadFollowPage(list, nil));
        list.director = director;
        assert(LTFollowPageState(list, director) == LTFollowEnd);
        director.hasListMore = YES;
        assert(!LTLoadFollowPage(list, [LTFollowList new]));
        director.reachMaximumUserCount = YES;
        assert(LTFollowPageState(list, director) == LTFollowLimit);
        assert(!LTLoadFollowPage(list, director));
        director.reachMaximumUserCount = NO;
        list.hasReachedListEnd = YES;
        assert(!LTLoadFollowPage(list, director));
        list.hasReachedListEnd = NO;
        list.isSearching = YES;
        assert(!LTLoadFollowPage(list, director));
        list.isSearching = NO;
        list.isSortChanging = YES;
        assert(!LTLoadFollowPage(list, director));
        list.isSortChanging = NO;
        assert(LTLoadFollowPage(list, director));
        assert(LTFollowPageState(list, director) == LTFollowBusy);
        assert(!LTLoadFollowPage(list, director));
        assert(list.requests == 1);
        list.isRequesting = NO;
        list.director = [NSObject new];
        assert(!LTLoadFollowPage(list, director));
        assert(!LTLoadFollowPage(list, list.director));
        assert(list.requests == 1);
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
        list.director = director;
        director.isSearching = YES;
        assert(!LTLoadFollowPage(list, director));
        director.isSearching = NO;
        list.sections = @[fans];
        NSMutableArray *large = [NSMutableArray array];
        for (NSInteger i = 1; i <= 5001; i++) {
            LTFollowUser *user = [LTFollowUser new];
            user.userID = @(i).stringValue;
            user.mentionUniqueID = [@"user" stringByAppendingString:user.userID];
            user.nickname = @"Анна";
            [large addObject:user];
        }
        fans.users = [large subarrayWithRange:NSMakeRange(0, 5000)];
        assert(!LTFilterFollowRows(LTLoadedFollowRows(list), @"@user5001").count);
        assert(LTLoadFollowPage(list, director));
        list.isRequesting = NO;
        fans.loadedUsers = large;
        fans.users = [large subarrayWithRange:NSMakeRange(4999, 2)];
        NSArray *all = LTLoadedFollowRows(list);
        assert(all.count == 5001 && list.requests == 2);
        assert(LTFilterFollowRows(all, @"@USER5001").count == 1);
        assert(LTFilterFollowRows(all, @"анна").count == 5001);
        assert([LTFilterFollowRows(all, @"@user5").firstObject[1] isEqual:@"user5"]);
        assert([LTFilterFollowRows(all, @"@user1").firstObject[1] isEqual:@"user1"]);
        fans.showFollowerTruncationNoticeInOtherFollowerList = YES;
        assert(LTLoadedFollowRows(list).count == 2);
        fans.showFollowerTruncationNoticeInOtherFollowerList = NO;
        director.reachMaximumUserCount = YES;
        assert(LTLoadedFollowRows(list).count == 2);
        assert(!LTLoadFollowPage(list, director));
        fans.users = large;
        assert(LTFilterFollowRows(LTLoadedFollowRows(list), @"@user5001").count == 1);
        director.reachMaximumUserCount = NO;
        one.userID = two.userID = @"0";
        one.nickname = nil;
        one.displayName = @"José";
        fans.loadedUsers = @[two, one];
        fans.users = @[one, two];
        NSArray *anonymous = LTLoadedFollowRows(list);
        assert(anonymous.count == 2);
        assert(LTFilterFollowRows(anonymous, @"Jose").count == 1);
        assert(!LTFilterFollowRows(anonymous, @"@Jose").count);
    }
}
