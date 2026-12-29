#import "../Sources/Post/ExternalLinks.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSString *article = @"https://journal.example.org/articles/123";
        NSURL *url = [NSURL URLWithString:article];
        assert([LTDirectWebLink(article) isEqual:url]);
        assert([LTDirectWebLink(url) isEqual:url]);
        assert([LTStickerDestination(nil, url) isEqual:url]);
        assert([LTStickerDestination(@"", article) isEqual:url]);
        assert([LTStickerDestination(article, url) isEqual:url]);
        assert(!LTStickerDestination(@"app://article/1", article));
        assert(!LTStickerDestination(@"https://other.example.org/articles/1", article));
        assert(!LTStickerDestination(article, nil));
        assert(!LTDirectWebLink([NSURL URLWithString:@"story" relativeToURL:url]));
        assert(!LTDirectWebLink(nil));
        assert(!LTDirectWebLink(NSNull.null));
        assert(!LTExternalProfileURL(@"https://x.com/go"));
        assert(!LTExternalProfileURL(@"https://instagram.com/reset"));
        for (NSString *value in @[@"https://journal.example.org/go/123", @"https://journal.example.org/out/site",
            @"https://redirect.example.org", @"https://journal.example.org/linkout/site",
            @"https://journal.example.org/articles/123?next=abc", @"https://journal.example.org//other.example.org",
            @"https://l.instagram.com/test", @"https://example.page.link/abcd", @"https://journal.example.org/buy",
            @"https://journal.example.org/recover/abcd", @"https://journal.example.org/invoice/123",
            @"https://journal.example.org/2fa", @"https://journal.example.org/transfer/something",
            @"https://journal.example.org/%61uth", @"https://journal.example.org/checkout",
            @"https://journal.example.org/auth/callback", @"https://www.tiktok.com/@author/video/123"]) {
            assert(!LTDirectWebLink(value));
            assert(!LTStickerDestination(nil, value));
        }
        NSURLRequest *source = [NSURLRequest requestWithURL:[NSURL URLWithString:@"https://journal.example.org"]];
        NSURLRequest *same = [NSURLRequest requestWithURL:[NSURL URLWithString:@"https://JOURNAL.example.org/"]];
        assert(!LTExternalWebURL(source, same));
        assert([LTExternalWebURL(source, [NSURLRequest requestWithURL:url]) isEqual:url]);
    }
}
