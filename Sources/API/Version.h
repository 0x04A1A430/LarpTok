#pragma once
#include <stdbool.h>

// The release endpoint only publishes stable versions with three decimal fields.
static inline bool LTParseVersion(const char *text, int parts[3]) {
    if (!text) return false;
    for (int i = 0; i < 3; i++) {
        const char *start = text;
        int n = 0;
        while (*text >= '0' && *text <= '9') {
            if (text - start >= 6) return false;
            n = n * 10 + (*text++ - '0');
        }
        if (start == text || (text - start > 1 && *start == '0')) return false;
        parts[i] = n;
        if (i < 2 && *text++ != '.') return false;
    }
    return !*text;
}

static inline bool LTNewer(const char *remote, const char *installed) {
    int a[3], b[3];
    if (!LTParseVersion(remote, a) || !LTParseVersion(installed, b)) return false;
    for (int i = 0; i < 3; i++) if (a[i] != b[i]) return a[i] > b[i];
    return false;
}

// Hooks validate classes and method signatures individually, so a newer TikTok
// should not disable the entire mod just because the patch version moved.
static inline bool LTAtLeastVersion(const char *installed, const char *minimum) {
    int a[3], b[3];
    if (!LTParseVersion(installed, a) || !LTParseVersion(minimum, b)) return false;
    for (int i = 0; i < 3; i++) if (a[i] != b[i]) return a[i] > b[i];
    return true;
}
