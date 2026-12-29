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
    int64_t after, before; // Local day boundaries, exclusive upper bound.
    double minSeconds, maxSeconds;
    const char *sounds;
    bool hideAI, hideAds, hideReposts;
    bool hideRewards, hideRecommendations, hideTCM, hidePOI;
    bool keepChatPosts;
    bool hideShopAds, hideShopVideos;
    bool hideCommission;
    bool hideMovieAds;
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
    int64_t published;
    double seconds;
    const char *soundID;
    bool generated, advertisement, repost;
    bool rewardAd, recommendation, tcm, location;
    bool sharedInChat;
    bool shopAd, shopProducts;
    bool commission;
    bool movieLink;
} LTFeedPost;

bool LTCommissionDisclosure(const char *normalizedLabel);
bool LTMovieRoute(const char *route);
typedef void (*LTReasonHandler)(void *context, const char *reason);
bool LTFeedMatches(LTFeedRules rules, LTFeedPost post, LTReasonHandler notify, void *context);
bool LTShouldHide(LTFeedRules rules, LTFeedPost post);
