#pragma once
#include <stdbool.h>
#include <stdint.h>

// Inputs are normalized UTF-8. Lists contain one term per line.
typedef struct {
    const char *keywords;
    const char *authors;
    int64_t minimumLikes;
    int64_t minimumViews;
    bool hidePhotos;
    bool hideLive;
    const char *countries;
    bool onlySelected;
} LTFeedRules;

typedef struct {
    const char *caption;
    const char *username;
    const char *displayName;
    int64_t likes;  // Negative means unavailable.
    int64_t views;
    bool photo;
    bool live;
    const char *country;
} LTFeedPost;

bool LTShouldHide(LTFeedRules rules, LTFeedPost post);
