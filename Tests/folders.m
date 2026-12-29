#import "../Sources/Privacy/Folders.h"
#include <assert.h>

@interface FolderRow : NSObject
@property(nonatomic, copy) NSString *conversationID;
@end
@implementation FolderRow
- (id)model { return self; }
- (id)conversation { return self; }
@end

@interface FolderSection : NSObject
@property(nonatomic, copy) NSArray *items;
@end
@implementation FolderSection
- (NSInteger)numberOfItems { return self.items.count; }
- (id)modelAtIndex:(NSInteger)index { return self.items[index]; }
@end

int main(void) {
    @autoreleasepool {
        FolderSection *section = [FolderSection new];
        FolderRow *chat = [FolderRow new];
        chat.conversationID = @"a";
        section.items = @[NSNull.null, chat];
        assert(LTFolderIndex(section, @"a", FolderRow.class) == 1);
        assert(LTFolderIndex(section, @"b", FolderRow.class) == NSNotFound);
        section.items = @[chat];
        assert(LTFolderIndex(section, @"a", FolderRow.class) == 0);
        assert(LTFolderIndex(nil, @"a", FolderRow.class) == NSNotFound);
        NSMutableDictionary *folders = [@{@"One": @[@"a", @"b"], @"Two": @[]} mutableCopy];
        assert(!LTFolderName(@" ONE ", folders.allKeys));
        assert(!LTFolderName(@"  ", folders.allKeys));
        assert([LTFolderName(@" New ", folders.allKeys) isEqual:@"New"]);
        LTFolderMove(folders, @"a", @"Two");
        LTFolderMove(folders, @"a", @"Two");
        NSDictionary *index = LTFolderMembership(@[@"Two", @"One"], folders);
        assert([index[@"a"] isEqual:@0] && [index[@"b"] isEqual:@1]);
        assert(!index[@"unknown"]);
        assert([folders[@"One"] isEqual:@[@"b"]]);
        assert([folders[@"Two"] isEqual:@[@"a"]]);
        LTFolderMove(folders, @"a", @"Stale");
        assert([folders[@"Two"] isEqual:@[@"a"]]);
        LTFolderMove(folders, @"a", nil);
        assert(![folders[@"Two"] count]);
    }
}
