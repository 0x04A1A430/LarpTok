#include "../Sources/Privacy/TabAccess.h"
#include <assert.h>

int main(void) {
    LTTabAccess state = {0};
    assert(!LTReturnToTab(&state, 0, 60));
    state.granted = true;
    LTLeaveTab(&state, 1, 0);
    assert(!LTReturnToTab(&state, 1, 0));
    state.granted = true;
    LTLeaveTab(&state, 10, 60);
    assert(LTReturnToTab(&state, 69, 60));
    LTLeaveTab(&state, 100, 60);
    LTLeaveTab(&state, 150, 60);
    assert(!LTReturnToTab(&state, 160, 60));
    state.granted = true;
    LTLeaveTab(&state, 1000, 300);
    assert(LTReturnToTab(&state, 1299, 300));
    LTLeaveTab(&state, 1300, 300);
    assert(!LTReturnToTab(&state, 1100, 300));
    state.granted = true;
    LTLeaveTab(&state, 1500, 999);
    assert(!LTReturnToTab(&state, 1501, 999));
}
