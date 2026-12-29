#pragma once
#include <stddef.h>
#include <string.h>

typedef enum { LTVideo, LTImage, LTAudio, LTHD } LTMediaType;

static inline const char *LTMediaExtension(LTMediaType type, const unsigned char *p, size_t n) {
    if (!p || n < 12) return NULL;
    if (type == LTImage) {
        if (!memcmp(p, "\xff\xd8\xff", 3)) return "jpg";
        if (!memcmp(p, "\x89PNG\r\n\x1a\n", 8)) return "png";
        if (!memcmp(p, "GIF89a", 6) || !memcmp(p, "GIF87a", 6)) return "gif";
        if (!memcmp(p, "RIFF", 4) && !memcmp(p + 8, "WEBP", 4)) return "webp";
        if (!memcmp(p + 4, "ftypheic", 8)) return "heic";
        if (!memcmp(p + 4, "ftypavif", 8)) return "avif";
    }
    if (type == LTAudio) {
        if (!memcmp(p, "ID3", 3) || (p[0] == 0xff && (p[1] & 0xfe) == 0xfa)) return "mp3";
        if (p[0] == 0xff && (p[1] & 0xf6) == 0xf0) return "aac";
        if (!memcmp(p + 4, "ftypM4A ", 8)) return "m4a";
        if (!memcmp(p, "RIFF", 4) && !memcmp(p + 8, "WAVE", 4)) return "wav";
    }
    if (type == LTVideo && !memcmp(p + 4, "ftyp", 4)) {
        if (!memcmp(p + 8, "qt  ", 4)) return "mov";
        if (!memcmp(p + 8, "iso", 3) || !memcmp(p + 8, "mp4", 3) || !memcmp(p + 8, "avc1", 4)
            || !memcmp(p + 8, "M4V ", 4)) return "mp4";
    }
    return NULL;
}
