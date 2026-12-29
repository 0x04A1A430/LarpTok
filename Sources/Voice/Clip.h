#pragma once
#include <math.h>

typedef struct {
    double start, end, rate;
    int effect;
} LTClip;

static inline int LTUsableVoiceDuration(double duration) {
    return isfinite(duration) && duration >= 0.2;
}

static inline double LTTrimValue(double value, double other, double duration, int start) {
    return start ? fmax(0, fmin(value, other - 0.15)) : fmin(duration, fmax(value, other + 0.15));
}

static inline int LTVoiceClipboardSize(unsigned long long bytes) {
    return bytes > 0 && bytes <= 16ULL * 1024 * 1024;
}

static inline int LTVoiceButtonFits(double width, double height, double reserved, double button) {
    return isfinite(width) && isfinite(height) && isfinite(reserved) && isfinite(button) &&
        height >= 32 && reserved >= 0 && button >= 44 && width >= reserved + button + 12;
}

static inline double LTClipDuration(LTClip clip, double duration) {
    if (!isfinite(duration) || !isfinite(clip.start) || !isfinite(clip.end) || !isfinite(clip.rate) ||
        clip.start < 0 || clip.end > duration || clip.end - clip.start < 0.1 ||
        clip.rate < 0.5 || clip.rate > 2 || clip.effect < 0 || clip.effect > 2) return 0;
    return (clip.end - clip.start) / clip.rate + (clip.effect == 2 ? 0.18 : 0);
}
