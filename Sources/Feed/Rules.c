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

bool LTShouldHide(LTFeedRules rules, LTFeedPost post) {
    if (rules.countries && *rules.countries && post.country &&
        strlen(post.country) == 2 && strspn(post.country, "abcdefghijklmnopqrstuvwxyz") == 2) {
        bool selected = matches(rules.countries, post.country, true);
        if (selected != rules.onlySelected) return true;
    }
    return (rules.hidePhotos && post.photo)
        || (rules.hideLive && post.live)
        || (post.likes >= 0 && post.likes < rules.minimumLikes)
        || (post.views >= 0 && post.views < rules.minimumViews)
        || matches(rules.authors, post.username, true)
        || matches(rules.authors, post.displayName, true)
        || matches(rules.keywords, post.caption, false);
}
