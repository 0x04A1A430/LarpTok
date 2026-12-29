#pragma once
#include <math.h>

typedef struct {
    double start, end, rate;
    int effect;
} LTClip;

static inline int LTUsableVoiceDuration(double duration) {
    return isfinite(duration) && duration >= 0.2;
}

static inline double LTClipDuration(LTClip clip, double duration) {
    if (!isfinite(duration) || !isfinite(clip.start) || !isfinite(clip.end) || !isfinite(clip.rate) ||
        clip.start < 0 || clip.end > duration || clip.end - clip.start < 0.1 ||
        clip.rate < 0.5 || clip.rate > 2 || clip.effect < 0 || clip.effect > 2) return 0;
    return (clip.end - clip.start) / clip.rate + (clip.effect == 2 ? 0.18 : 0);
}
