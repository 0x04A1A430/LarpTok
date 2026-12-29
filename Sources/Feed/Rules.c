#include "Rules.h"
#include <string.h>

static bool matches(const char *list, const char *value, bool exact) {
    if (!list || !*list || !value || !*value) return false;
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
        if (exact) {
            if (!memcmp(value, term, count)) return true;
            continue;
        }
        const char *limit = value + (length - count) + 1;
        const char *cursor = value;
        while (cursor < limit) {
            const char *candidate = memchr(cursor, (unsigned char)*term, (size_t)(limit - cursor));
            if (!candidate) break;
            if (count == 1 || !memcmp(candidate + 1, term + 1, count - 1)) return true;
            cursor = candidate + 1;
        }
    }
    return false;
}

bool LTCommissionDisclosure(const char *label) {
    if (!label || !*label) return false;
    static const char *const phrases[] = {
        "creator earns a commission", "creator earns commission", "creator may earn a commission",
        "creator may earn commission", "автор получает комиссию", "автор может получить комиссию",
        "автор получает комиссионные", "автор отримує комісію", "el creador gana una comisión",
        "el creador recibe una comisión", "o criador ganha uma comissão", "o criador recebe comissão",
        "le créateur touche une commission", "le créateur reçoit une commission",
        "creator erhält eine provision", "il creator riceve una commissione", "twórca otrzymuje prowizję",
        "kreator mendapat komisi", "kreator mendapatkan komisi", "ผู้สร้างได้รับค่าคอมมิชชัน",
        "クリエイターはコミッションを獲得します", "创作者赚取佣金", "創作者賺取佣金"
    };
    for (size_t i = 0; i < sizeof phrases / sizeof *phrases; ++i)
        if (!strcmp(label, phrases[i])) return true;
    return false;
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

bool LTFeedMatches(LTFeedRules rules, LTFeedPost post, LTReasonHandler notify, void *context) {
    if (rules.keepChatPosts && post.sharedInChat) return false;
    bool video = !post.live && !post.photo;
    bool country = false;
    if (rules.countries && *rules.countries && post.country &&
        strlen(post.country) == 2 && strspn(post.country, "abcdefghijklmnopqrstuvwxyz") == 2) {
        country = matches(rules.countries, post.country, true) != rules.onlySelected;
    }
    // Stable keys describe rules, never the values that matched.
    const struct { const char *reason; bool hit; } checks[] = {
        {"commission", rules.hideCommission && post.commission},
        {"movieAds", rules.hideMovieAds && post.advertisement && post.movieLink},
        {"shopAds", video && rules.hideShopAds && post.shopAd},
        {"shopVideos", video && rules.hideShopVideos && post.shopProducts && !post.advertisement && !post.shopAd},
        {"date", post.published > 0 && (!rules.before || rules.before > rules.after) &&
            (post.published < rules.after || (rules.before && post.published >= rules.before))},
        {"duration", post.seconds > 0 && (!rules.maxSeconds || rules.maxSeconds >= rules.minSeconds) &&
            (post.seconds < rules.minSeconds || (rules.maxSeconds && post.seconds > rules.maxSeconds))},
        {"sounds", matches(rules.sounds, post.soundID, true)},
        {"countries", country},
        {"photos", rules.hidePhotos && post.photo},
        {"rewards", rules.hideRewards && post.rewardAd},
        {"recommendations", rules.hideRecommendations && post.recommendation},
        {"tcm", rules.hideTCM && post.advertisement && post.tcm},
        {"poi", rules.hidePOI && post.location && post.advertisement},
        {"ai", rules.hideAI && post.generated},
        {"ads", rules.hideAds && (post.advertisement || post.shopAd || post.rewardAd)},
        {"reposts", rules.hideReposts && post.repost},
        {"live", rules.hideLive && post.live},
        {"likes", post.likes >= 0 && post.likes < rules.minimumLikes},
        {"views", post.views >= 0 && post.views < rules.minimumViews},
        {"authors", matches(rules.authors, post.username, true) || matches(rules.authors, post.displayName, true)},
        {"words", matches(rules.keywords, post.caption, false)}
    };
    bool hidden = false;
    for (size_t i = 0; i < sizeof(checks) / sizeof(*checks); ++i) {
        if (!checks[i].hit) continue;
        hidden = true;
        if (notify) notify(context, checks[i].reason);
    }
    return hidden;
}

bool LTShouldHide(LTFeedRules rules, LTFeedPost post) {
    return LTFeedMatches(rules, post, NULL, NULL);
}
