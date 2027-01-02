#include "../Sources/Limits/Budget.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    LTUsage s = {0};
    LTBudget cap = {2, 60};
    assert(LTCanWatch(s, cap, true));
    LTCredit(&s, true, 0);
    LTCredit(&s, false, 1);
    LTCredit(&s, false, 600);
    LTCredit(&s, false, -1);
    assert(s.used.posts == 1 && s.used.seconds == 1);
    LTCredit(&s, true, 0.5);
    assert(LTCanWatch(s, cap, false));
    assert(!LTCanWatch(s, cap, true));
    LTGrant(&s, cap, (LTBudget){1, 0});
    assert(LTCanWatch(s, cap, true));
    LTCredit(&s, true, 0);
    assert(!LTCanWatch(s, cap, true));
    assert(LTCanWatch(s, cap, false));
    s = (LTUsage){.used={1, 60}};
    assert(!LTCanWatch(s, cap, false));
    LTGrant(&s, cap, (LTBudget){0, 5});
    assert(LTCanWatch(s, cap, false));
    s.used.seconds += 5;
    assert(!LTCanWatch(s, cap, false));
    LTGrant(&s, cap, (LTBudget){3, 10});
    s.used.posts += 3;
    assert(!LTCanWatch(s, cap, true));
    assert(LTCanWatch(s, cap, false));
    s.used.seconds += 10;
    assert(!LTCanWatch(s, cap, false));
    s.unlocked = true;
    assert(LTCanWatch(s, cap, true));
    s.unlocked = false;
    assert(LTCanWatch(s, (LTBudget){0, 0}, true));
    assert(!LTCanWatch(s, (LTBudget){0, 30}, false));
    assert(!LTCanWatch(s, (LTBudget){1, 0}, true));
    puts("Daily budget OK");
}
