#import "../Sources/Feed/TopTabs.h"
#include <assert.h>

@interface TabFixture : NSObject
@property(nonatomic, copy) NSString *tabKey, *trackName, *starlingKey, *title;
@property(nonatomic, strong) id slidingViewController, contentScrollView, panGestureRecognizer;
@property(nonatomic) NSInteger selectedIndex;
@end
@implementation TabFixture
@end

int main(void) {
    @autoreleasepool {
        TabFixture *item = [TabFixture new], *following = [TabFixture new];
        assert(LTTopTabRole(nil, nil) == 0);
        assert(LTTopTabRole(following, following) == LTTopFollowing);
        item.title = @" Community ";
        assert(LTTopTabRole(item, following) == LTTopCommunity);
        item.title = @"Подписки";
        assert(LTTopTabRole(item, following) == LTTopFollowing);
        item.title = @"For You";
        assert(LTTopTabRole(item, following) == LTTopForYou);
        item.title = @"Рекомендации";
        assert(LTTopTabRole(item, following) == LTTopForYou);
        item.title = @"Сообщество";
        assert(LTTopTabRole(item, following) == LTTopCommunity);
        item.title = @"Community Guidelines";
        assert(!LTTopTabRole(item, following));
        item.title = @"Friends";
        assert(!LTTopTabRole(item, following));
        item.starlingKey = @"topTabs_forYou_spotlight";
        assert(LTTopTabRole(item, following) == LTTopForYou);
        item.trackName = @"homepage_follow";
        assert(LTTopTabRole(item, following) == LTTopFollowing);
        item.tabKey = @"community";
        assert(LTTopTabRole(item, following) == LTTopCommunity);
        item.selectedIndex = 5;
        assert(LTSelectedTopTab(item) == 5);
        assert(LTSelectedTopTab(NSObject.new) == NSNotFound);

        TabFixture *owner = [TabFixture new], *slider = [TabFixture new];
        TabFixture *pager = [TabFixture new], *carousel = [TabFixture new];
        owner.slidingViewController = slider;
        slider.contentScrollView = pager;
        pager.panGestureRecognizer = NSObject.new;
        carousel.panGestureRecognizer = NSObject.new;
        assert(LTIsFeedPagerPan(owner, pager, pager.panGestureRecognizer));
        assert(!LTIsFeedPagerPan(owner, carousel, carousel.panGestureRecognizer));
        assert(!LTIsFeedPagerPan(owner, pager, carousel.panGestureRecognizer));
        assert(!LTIsFeedPagerPan(owner, pager, nil));
        assert(LTFeedHorizontalDirection(5, 1) == 1);
        assert(LTFeedHorizontalDirection(-5, 1) == -1);
        assert(LTFeedHorizontalDirection(5, -1) == 1);
        assert(LTFeedHorizontalDirection(1, 5) == 0);
        assert(LTFeedHorizontalDirection(-1, -5) == 0);
        assert(LTFeedHorizontalDirection(0, 0) == 0);
        assert(LTFeedHorizontalDirection(0.5, 0) == 0);
        assert(LTFeedHorizontalDirection(-0.5, 0.1) == 0);
        slider.contentScrollView = nil;
        assert(!LTIsFeedPagerPan(owner, pager, pager.panGestureRecognizer));
    }
    return 0;
}
