#include "../Sources/Feed/Rules.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    LTFeedPost post = {.caption = "лето в горах", .username = "@alex",
                       .displayName = "алексей", .likes = 5, .views = 80};
    LTFeedRules r = {0};
    assert(!LTShouldHide(r, post));
    r.keywords = "\n\r\n";
    assert(!LTShouldHide(r, post));
    r.keywords = "снег\nгорах";
    assert(LTShouldHide(r, post));
    r.keywords = "лето в горах!";
    assert(!LTShouldHide(r, post));
    r.authors = "ale\nalexander\n@";
    assert(!LTShouldHide(r, post));
    r.authors = "@alex";
    assert(LTShouldHide(r, post));
    r.authors = "alex";
    assert(LTShouldHide(r, post));
    r.authors = "mary\r\nалексей";
    assert(LTShouldHide(r, post));
    r.authors = NULL;
    r.minimumLikes = 5;
    r.minimumViews = 80;
    assert(!LTShouldHide(r, post));
    post.likes = 4;
    assert(LTShouldHide(r, post));
    post.likes = -1;
    post.views = 79;
    assert(LTShouldHide(r, post));
    post.views = -1;
    assert(!LTShouldHide(r, post));
    r.hidePhotos = true;
    post.photo = true;
    assert(LTShouldHide(r, post));
    post.photo = false;
    post.live = true;
    assert(!LTShouldHide(r, post));
    r.hideLive = true;
    assert(LTShouldHide(r, post));
    assert(!LTShouldHide(r, ((LTFeedPost){.likes = -1, .views = -1})));
    r = (LTFeedRules){.countries = "de\nfr"};
    post = (LTFeedPost){.country = "fr"};
    assert(LTShouldHide(r, post));
    r.onlySelected = true;
    assert(!LTShouldHide(r, post));
    post.country = "es";
    assert(LTShouldHide(r, post));
    post.country = "unknown";
    assert(!LTShouldHide(r, post));
    post.country = NULL;
    assert(!LTShouldHide(r, post));
    post.country = "es";
    r.countries = "";
    assert(!LTShouldHide(r, post));
    r.countries = "es";
    r.keywords = "test";
    post.caption = "a test post";
    assert(LTShouldHide(r, post));
    puts("Feed rules OK");
}
