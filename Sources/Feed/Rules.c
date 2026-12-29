#include "Rules.h"
#include <string.h>

static bool matches(const char *list, const char *value, bool exact) {
    if (!list || !value || !*value) return false;
    if (exact && *value == '@') ++value;
    const size_t length = strlen(value);
    while (*list) {
        size_t count = strcspn(list, "\r\n");
        const char *term = list;
        list += count;
        list += strspn(list, "\r\n");
        if (exact && count && *term == '@') {
            ++term;
            --count;
        }
        if (!count || count > length || (exact && count != length)) continue;
        for (size_t i = 0; i <= length - count; ++i) {
            if (memcmp(value + i, term, count) == 0) return true;
        }
    }
    return false;
}

bool LTCommissionDisclosure(const char *label) {
    return label && (!strcmp(label, "creator earns a commission") ||
                     !strcmp(label, "автор получает комиссию"));
}

bool LTMovieRoute(const char *route) {
    static const char prefix[] = "aweme://topic/movie/";
    if (!route || strncmp(route, prefix, sizeof(prefix) - 1)) return false;
    const char *id = route + sizeof(prefix) - 1;
    if (!strncmp(id, "info/", 5)) id += 5;
    size_t n = strcspn(id, "/?#");
    if (!n || (n == 6 && !strncmp(id, "search", n)) || (n == 4 && !strncmp(id, "info", n))) return false;
    const char *end = id + n;
    if (*end == '/') ++end;
    return !*end || *end == '?' || *end == '#';
}

bool LTShouldHide(LTFeedRules rules, LTFeedPost post) {
    if (rules.keepChatPosts && post.sharedInChat) return false;
    if (rules.hideCommission && post.commission) return true;
    if (rules.hideMovieAds && post.advertisement && post.movieLink) return true;
    if (!post.live && !post.photo) {
        if (rules.hideShopAds && post.shopAd) return true;
        if (rules.hideShopVideos && post.shopProducts && !post.advertisement && !post.shopAd) return true;
    }
    if (post.published > 0 && (!rules.before || rules.before > rules.after)) {
        if (post.published < rules.after || (rules.before && post.published >= rules.before)) return true;
    }
    if (post.seconds > 0 && (!rules.maxSeconds || rules.maxSeconds >= rules.minSeconds)) {
        if (post.seconds < rules.minSeconds || (rules.maxSeconds && post.seconds > rules.maxSeconds)) return true;
    }
    if (matches(rules.sounds, post.soundID, true)) return true;
    if (rules.countries && *rules.countries && post.country &&
        strlen(post.country) == 2 && strspn(post.country, "abcdefghijklmnopqrstuvwxyz") == 2) {
        bool selected = matches(rules.countries, post.country, true);
        if (selected != rules.onlySelected) return true;
    }
    return (rules.hidePhotos && post.photo)
        || (rules.hideRewards && post.rewardAd)
        || (rules.hideRecommendations && post.recommendation)
        || (rules.hideTCM && post.tcm)
        || (rules.hidePOI && post.location && post.advertisement)
        || (rules.hideAI && post.generated)
        || (rules.hideAds && post.advertisement)
        || (rules.hideReposts && post.repost)
        || (rules.hideLive && post.live)
        || (post.likes >= 0 && post.likes < rules.minimumLikes)
        || (post.views >= 0 && post.views < rules.minimumViews)
        || matches(rules.authors, post.username, true)
        || matches(rules.authors, post.displayName, true)
        || matches(rules.keywords, post.caption, false);
}
