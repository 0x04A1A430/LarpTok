#import "../Sources/Post/ExternalLinks.h"
#import "../Sources/Post/LinkRequest.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSString *article = @"https://journal.example.org/articles/123";
        NSURL *url = [NSURL URLWithString:article];
        NSMutableDictionary *requests = [NSMutableDictionary dictionary];
        __block NSInteger opened = 0, fallback = 0;
        LTLinkResult resolve = ^(BOOL ok) {
            if (ok) opened++;
            else fallback++;
        };
        assert(LTBeginLink(requests, url, resolve));
        assert(!LTBeginLink(requests, [NSURL URLWithString:article], resolve));
        assert(!opened && !fallback);
        LTFinishLink(requests, url, YES);
        assert(opened == 2 && !fallback);
        LTFinishLink(requests, url, NO);
        assert(!LTBeginLink(requests, url, resolve));
        assert(opened == 3 && !fallback);
        [requests removeObjectForKey:url];
        assert(LTBeginLink(requests, url, resolve));
        LTFinishLink(requests, url, NO);
        assert(!LTBeginLink(requests, url, resolve));
        assert(opened == 3 && fallback == 2);
        assert([LTDirectWebLink(article) isEqual:url]);
        assert([LTDirectWebLink(url) isEqual:url]);
        assert([LTStickerDestination(nil, url) isEqual:url]);
        assert([LTStickerDestination(@"", article) isEqual:url]);
        assert([LTStickerDestination(article, url) isEqual:url]);
        NSURL *mixed = LTDirectWebLink(@"HTTPS://JOURNAL.Example.ORG/articles/123");
        assert(mixed && [LTBrowserIdentity(mixed) isEqual:url]);
        assert([LTStickerDestination(mixed, url) isEqual:url]);
        assert(!LTStickerDestination(@"https://journal.example.org/Articles/123", url));
        assert(!LTStickerDestination(@"https://journal.example.org/articles/123/", url));
        assert(LTExternalProfileURL(@"HtTpS://X.COM/Test_User"));
        assert(!LTExternalProfileURL(@"HTTPS://X.COM/Login"));
        assert(!LTDirectWebLink(@"HTTPS://JOURNAL.Example.ORG/REDIRECT/123"));
        assert(!LTDirectWebLink(@"HTTPS://JOURNAL.Example.ORG/CHECKOUT"));
        assert(!LTDirectWebLink(@"HTTPS://JOURNAL.Example.ORG/Article?value=x"));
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
        NSURLRequest *current = [NSURLRequest requestWithURL:url];
        assert(!LTExternalWebURL(current, [NSURLRequest requestWithURL:mixed]));
        NSURL *folder = [NSURL URLWithString:[article stringByAppendingString:@"/"]];
        assert([LTExternalWebURL(current, [NSURLRequest requestWithURL:folder]) isEqual:folder]);
        assert([LTExternalWebURL(source, [NSURLRequest requestWithURL:url]) isEqual:url]);
    }
}
