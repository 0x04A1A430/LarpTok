#include "../Sources/API/Version.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(LTNewer("0.12.3", "0.9.9"));
    assert(LTNewer("2.0.0", "1.99.999"));
    assert(!LTNewer("1.0.0", "1.0.0"));
    assert(!LTNewer("1.2.3", "1.2.4"));
    const char *bad[] = {NULL, "", "1.2", "1.0.01", "beta", "1.2.3.4", "1.2.3-beta", "1234567.0.0"};
    int parts[3];
    for (int i = 0; i < 8; ++i) assert(!LTParseVersion(bad[i], parts));
    puts("Release versions OK");
}
