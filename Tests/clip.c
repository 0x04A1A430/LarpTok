#include "../Sources/Voice/Clip.h"
#include <assert.h>

int main(void) {
    assert(!LTVoiceClipboardSize(0));
    assert(LTVoiceClipboardSize(16ULL * 1024 * 1024));
    assert(!LTVoiceClipboardSize(16ULL * 1024 * 1024 + 1));
    assert(LTVoiceButtonFits(156, 32, 100, 44));
    assert(!LTVoiceButtonFits(155, 32, 100, 44));
    assert(!LTVoiceButtonFits(260, 28, 100, 44));
    assert(!LTVoiceButtonFits(260, 32, NAN, 44));
    assert(!LTVoiceButtonFits(260, 32, 100, 43));
    assert(!LTUsableVoiceDuration(NAN));
    assert(!LTUsableVoiceDuration(INFINITY));
    assert(!LTUsableVoiceDuration(0.19));
    assert(LTUsableVoiceDuration(0.2));
    assert(LTClipDuration((LTClip){2, 8, 1.5, 0}, 9) == 4);
    assert(LTClipDuration((LTClip){1, 3, 0.5, 1}, 3) == 4);
    assert(fabs(LTClipDuration((LTClip){0, 3, 1, 2}, 3) - 3.18) < 0.0001);
    assert(!LTClipDuration((LTClip){0, 4, 1, 0}, 3));
    assert(!LTClipDuration((LTClip){4, 2, 1, 0}, 9));
    assert(!LTClipDuration((LTClip){0, 1, NAN, 0}, 3));
    assert(!LTClipDuration((LTClip){0, 1, 0, 0}, 3));
    assert(!LTClipDuration((LTClip){0, 1, 1, 3}, 3));
}
