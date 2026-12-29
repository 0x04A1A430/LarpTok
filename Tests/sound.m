#import "../Sources/Post/SoundBlock.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(!LTSoundID(nil) && !LTSoundID(NSNull.null));
        assert(!LTSoundID(@"") && !LTSoundID(@"0") && !LTSoundID(@(-1)));
        assert(!LTSoundID(@"12\n34") && !LTSoundID(@"12a3"));
        assert([LTSoundID(@12345) isEqual:@"12345"]);
        assert([LTSoundID(@"18446744073709551615") isEqual:@"18446744073709551615"]);
        assert(!LTSoundID(@"18446744073709551616"));
        assert([LTUpdateSounds(nil, @"42", YES) isEqual:@"42"]);
        assert([LTUpdateSounds(@"42\n420", @"42", YES) isEqual:@"42\n420"]);
        assert([LTUpdateSounds(@"42\r\n420\n42", @"42", NO) isEqual:@"420"]);
        assert([LTUpdateSounds(@"420", @"42", YES) isEqual:@"420\n42"]);
        assert([LTUpdateSounds(@"42", @"42", NO) isEqual:@""]);
        assert([LTUpdateSounds(@"42", @"7\n8", YES) isEqual:@"42"]);
    }
}
