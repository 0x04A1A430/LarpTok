#include "../Sources/Post/Formats.h"
#include <assert.h>
#include <stdio.h>
#define DETECT(t, x) LTMediaExtension(t, (const unsigned char *)(x), sizeof(x) - 1)

int main(void) {
    assert(!DETECT(LTVideo, "<html>error</html>"));
    assert(!DETECT(LTVideo, "tiny"));
    assert(!DETECT(LTImage, "0000ftypisom"));
    assert(!DETECT(LTVideo, "0000ftypavif"));
    assert(!DETECT(LTAudio, "0000ftypisom"));
    assert(!strcmp(DETECT(LTVideo, "0000ftypisom"), "mp4"));
    assert(!strcmp(DETECT(LTVideo, "0000ftypqt  "), "mov"));
    assert(!strcmp(DETECT(LTImage, "RIFFxxxxWEBP"), "webp"));
    assert(!strcmp(DETECT(LTImage, "GIF89a000000"), "gif"));
    assert(!strcmp(DETECT(LTImage, "\x89PNG\r\n\x1a\nxxxx"), "png"));
    assert(!strcmp(DETECT(LTImage, "\xff\xd8\xffxxxxxxxxx"), "jpg"));
    assert(!strcmp(DETECT(LTAudio, "ID3xxxxxxxxx"), "mp3"));
    assert(!strcmp(DETECT(LTAudio, "0000ftypM4A "), "m4a"));
    puts("Media types OK");
}
