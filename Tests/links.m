#import "../Sources/Post/ExternalLinks.h"
#import "../Sources/Post/Embed.h"
#import "../Sources/Post/ShortLinks.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(LTExternalFrames(YES, YES, YES));
        assert(LTExternalFrames(YES, NO, NO));
        assert(!LTExternalFrames(YES, YES, NO));
        assert(!LTExternalFrames(NO, YES, YES));
        assert(!LTExternalFrames(NO, NO, NO));
        NSURLRequest *source = [NSURLRequest requestWithURL:[NSURL URLWithString:@"https://www.tiktok.com/search/"]];
        NSMutableURLRequest *article = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://news.example.org/article/123"]];
        assert([LTExternalWebURL(source, article) isEqual:article.URL]);
        assert(!LTExternalWebURL(article, article));
        assert(!LTExternalWebURL(nil, article));
        assert(!LTExternalWebURL(source, nil));
        article.HTTPMethod = @"POST";
        assert(!LTExternalWebURL(source, article));
        article.HTTPMethod = @"GET";
        [article setValue:@"placeholder" forHTTPHeaderField:@"Authorization"];
        assert(!LTExternalWebURL(source, article));
        [article setValue:nil forHTTPHeaderField:@"Authorization"];
        for (NSString *invalid in @[@"https://example.org/signin", @"https://accounts.example.org/authorize",
            @"https://example.org/oauth2/authorize", @"https://example.org/a/checkout/cart",
            @"https://pay.example.org/order", @"https://example.org/a/redirect",
            @"https://example.org/booking/123", @"https://example.org/reservations",
            @"https://example.org/tickets/123", @"https://example.org/confirmation",
            @"https://example.org/a?token=x", @"https://example.org/%6cogin",
            @"http://example.org/a", @"https://127.0.0.1/a", @"https://a.local/a",
            @"https://example.org:443/a", @"https://user@example.org/a", @"https://example.org/#token",
            @"https://apps.apple.com/app", @"https://api.example.org/a"]) {
            NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:invalid]];
            assert(!LTExternalWebURL(source, request));
            assert(!LTExternalWebURL(request, article));
        }
        assert(!LTExternalWebURL(article, source));
        NSString *expected = @"https://www.tiktok.com/player/v1/6718335390845095173";
        NSString *itemID = @"6718335390845095173";
        assert(LTShareWroteLink(0, 1, 1));
        assert(!LTShareWroteLink(42, 42, 1));
        assert(!LTShareWroteLink(42, 44, 1));
        assert(!LTShareWroteLink(42, 43, 2));
        assert(!LTShareWroteLink(42, 43, 0));
        assert(!LTShareWroteLink(NSIntegerMax, 0, 1));
        NSString *direct = @"https://www.tiktok.com/@a.b/video/6718335390845095173?x=3#t";
        NSDictionary *item = LTSharedPlayerItem(direct, itemID, nil, nil);
        assert([item[@"public.url"] isEqual:[NSURL URLWithString:expected]]);
        assert([item[@"public.utf8-plain-text"] isEqual:expected]);
        NSString *html = [[NSString alloc] initWithData:item[@"public.html"] encoding:NSUTF8StringEncoding];
        assert(([html containsString:[NSString stringWithFormat:@"<iframe src=\"%@\"", expected]]));
        assert(([html containsString:[NSString stringWithFormat:@"<a href=\"%@\"", expected]]));
        assert(![html containsString:@"x=3"] && ![html containsString:@"@a.b"]);
        assert(!LTSharedPlayerItem(direct, nil, direct, nil));
        assert(!LTSharedPlayerItem(direct, @"123", direct, nil));
        assert(!LTSharedPlayerItem(@"https://vm.tiktok.com/abcd/", itemID, direct, nil));
        assert(!LTSharedPlayerItem(@"https://vm.tiktok.com/abcd/", itemID, direct, @"https://vm.tiktok.com/Abcd/"));
        assert(!LTSharedPlayerItem(@"https://vt.tiktok.com/abcd/", itemID, direct, @"https://vm.tiktok.com/abcd/"));
        assert([LTSharedPlayerItem(@"https://vm.tiktok.com/abcd/?x=2", itemID, direct,
                                   @"https://vm.tiktok.com/abcd/") isEqual:item]);
        assert(!LTPlayerItem([direct stringByAppendingString:@"\t"], itemID));
        assert(!LTPlayerItem([direct stringByPaddingToLength:4097 withString:@"x" startingAtIndex:0], itemID));
        assert(!LTPlayerItem(nil, itemID));
        assert([LTPlayerLink(@"https://www.tiktok.com/@a.b/video/6718335390845095173?x=3#t", nil) isEqual:expected]);
        assert([LTPlayerLink(@"https://tiktok.com/@a_b/photo/6718335390845095173/", itemID) isEqual:expected]);
        assert([LTPlayerLink(@"https://M.TIKTOK.COM/share/video/6718335390845095173/", nil) isEqual:expected]);
        assert(!LTPlayerLink(@"https://tiktok.com/@a/video/123", itemID));
        assert(!LTPlayerLink(nil, itemID));
        for (NSString *shortURL in @[@"https://vt.tiktok.com/ZAb_345/", @"https://vm.tiktok.com/PQ-123/?a=1",
                                      @"https://www.tiktok.com/t/abcd#t", @"https://tiktok.com/t/123456/"]) {
            assert([LTPlayerLink(shortURL, itemID) isEqual:expected]);
            assert(!LTPlayerLink(shortURL, nil));
            for (NSString *badID in @[@"", @"0", @"123?x", @"-1", @"123456789012345678901"]) {
                assert(!LTPlayerLink(shortURL, badID));
            }
        }
        for (NSString *invalid in @[@"https://vm.tiktok.com/short", @"https://www.tiktok.com/@a/video/0",
            @"https://www.tiktok.com/@a/video/123%2F4", @"https://www.tiktok.com/@a/video/123/4",
            @"https://tiktok.com.example/@a/video/123", @"https://tiktok.com@other.example/@a/video/123",
            @"https://tiktok.com/@a/music/123", @"http://www.tiktok.com/@a/video/123"]) {
            assert(!LTPlayerLink(invalid, nil));
        }
        for (NSString *invalid in @[@"https://vm.tiktok.com.example/abcd", @"https://vt.tiktok.com/@test",
            @"https://www.tiktok.com/t/abcd/test", @"https://www.tiktok.com/t/abcd?x=1\n",
            @"https://www.tiktok.com/@profile", @"https://vm.tiktok.com/ab%2Fcd"]) {
            assert(!LTPlayerLink(invalid, itemID));
        }
        assert(LTExternalProfileURL(@"https://www.instagram.com/test.user/"));
        assert(LTExternalProfileURL([NSURL URLWithString:@"https://x.com/test_user"]));
        assert(LTExternalProfileURL(@"https://youtube.com/@test_user"));
        assert(LTExternalProfileURL(@"https://www.youtube.com/channel/UC1234567890123456789012"));
        assert(!LTExternalProfileURL(NSNull.null));
        for (NSString *value in @[@"http://x.com/test", @"https://x.com/intent", @"https://x.com/LOGIN/",
            @"https://youtube.com/watch?v=1", @"https://x.com/test?token=x", @"https://x.com/test#fragment",
            @"https://x.com:443/test", @"https://user@x.com/test", @"https://x.com@localhost/test",
            @"https://instagram.com/accounts/login/", @"https://www.instagram.com/checkout",
            @"https://x.com/i/authorize", @"https://x.com/test%2Flogin", @"https://x.com/test\n",
            @"https://x.com.example/test", @"https://localhost/test", @"https://tiktok.com/@test",
            @"https://instagram.com/..", @"https://youtube.com/channel/UC123", @"file:///test"]) {
            assert(!LTExternalProfileURL(value));
        }
        for (NSString *valid in @[@"https://www.tiktok.com/@a.b/video/6718335390845095173",
            @"https://tiktok.com/@user", @"http://vm.tiktok.com/ZMabcdef/",
            @"https://v16.tiktokcdn.com/video/tos/useast2a/video.mp4"]) {
            assert(LTShortLinkEligible(valid));
        }
        for (NSString *invalid in @[@"", @"https://example.com/@a/video/1",
            @"https://tiktok.com.example/@a/video/1", @"ftp://www.tiktok.com/@a/video/1",
            @"https://www.tiktok.com/@a/video/1\n", @"https://v16.tiktokcdn.com/other.mp3",
            @"https://v16.tiktokv.com/other.mp3"]) {
            assert(!LTShortLinkEligible(invalid));
        }
        assert([LTShortLinkCandidate(@"  https://vm.tiktok.com/ZMabcdef/\n") isEqual:@"https://vm.tiktok.com/ZMabcdef/"]);
        assert(!LTShortLinkCandidate(@"prefix https://vm.tiktok.com/ZMabcdef/"));
        assert(!LTShortLinkCandidate(@"https://example.com/video/1"));
        assert(!LTShortLinkCandidate(nil));
        assert(!LTShortLinkEligible(nil));
        assert(!LTShortLinkEligible([@"https://www.tiktok.com/@a/video/1"
            stringByPaddingToLength:4097 withString:@"x" startingAtIndex:0]));
        NSString *shortSource = @"https://www.tiktok.com/@a.b/video/6718335390845095173?x=1";
        NSURLRequest *shortRequest = LTShortLinkRequest(shortSource);
        assert(shortRequest);
        assert([shortRequest.URL.absoluteString isEqual:@"https://rx.lastly.asia/api/v1/shortlink"]);
        assert([shortRequest.HTTPMethod isEqual:@"POST"]);
        assert([shortRequest.allHTTPHeaderFields[@"Content-Type"] isEqual:@"application/json"]);
        assert([shortRequest.allHTTPHeaderFields[@"Accept"] isEqual:@"application/json"]);
        NSDictionary *shortBody = [NSJSONSerialization JSONObjectWithData:shortRequest.HTTPBody options:0 error:nil];
        assert([shortBody[@"url"] isEqual:@"https://www.tiktok.com/@a.b/video/6718335390845095173"]);
        assert(!LTShortLinkRequest(@"https://example.com/x"));
        NSString *shortURL = @"https://rx.lastly.asia/v/cswgbda";
        assert(LTShortLinkValid(shortURL));
        assert(LTShortLinkValid(@"HTTPS://RX.LASTLY.ASIA/v/a_B-1"));
        for (NSString *invalid in @[@"http://rx.lastly.asia/v/cswgbda", @"https://rx.lastly.asia/v/",
            @"https://rx.lastly.asia/v/cswgbda/", @"https://rx.lastly.asia/v/cswgbda?x=1",
            @"https://rx.lastly.asia/x/cswgbda", @"https://rx.lastly.asia.evil/v/cswgbda",
            @"https://evil.rx.lastly.asia/v/x", @"https://rx.lastly.asia/v/a b",
            @"https://rx.lastly.asia/v/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"]) {
            assert(!LTShortLinkValid(invalid));
        }
        NSData *goodResponse = [@"{\"ok\":true,\"shortUrl\":\"https://rx.lastly.asia/v/cswgbda\"}"
            dataUsingEncoding:NSUTF8StringEncoding];
        assert([LTShortLinkFromResponse(goodResponse, 200) isEqual:shortURL]);
        NSData *fallbackResponse = [@"{\"ok\":true,\"shortUrl\":\"https://evil.example/v/x\",\"url\":\"https://rx.lastly.asia/v/ok123\"}"
            dataUsingEncoding:NSUTF8StringEncoding];
        assert([LTShortLinkFromResponse(fallbackResponse, 200) isEqual:@"https://rx.lastly.asia/v/ok123"]);
        assert(!LTShortLinkFromResponse(goodResponse, 400));
        assert(!LTShortLinkFromResponse([@"{\"ok\":false,\"error\":\"unsupported url\"}"
            dataUsingEncoding:NSUTF8StringEncoding], 200));
        assert(!LTShortLinkFromResponse([@"{\"ok\":true,\"shortUrl\":\"https://rx.lastly.asia/v/bad/link\"}"
            dataUsingEncoding:NSUTF8StringEncoding], 200));
        assert(!LTShortLinkFromResponse([@"not json" dataUsingEncoding:NSUTF8StringEncoding], 200));
        assert(!LTShortLinkFromResponse(nil, 200));
        NSDictionary *shortItem = LTShortLinkPlayerItem(shortURL, direct, itemID);
        assert(shortItem);
        assert([shortItem[@"public.url"] isEqual:[NSURL URLWithString:shortURL]]);
        assert([shortItem[@"public.utf8-plain-text"] isEqual:shortURL]);
        NSString *shortHtml = [[NSString alloc] initWithData:shortItem[@"public.html"] encoding:NSUTF8StringEncoding];
        assert(([shortHtml containsString:[NSString stringWithFormat:@"<iframe src=\"%@\"", expected]]));
        assert(([shortHtml containsString:[NSString stringWithFormat:@"<a href=\"%@\"", shortURL]]));
        assert(!LTShortLinkPlayerItem(@"https://evil.example/v/x", direct, itemID));
        assert(!LTShortLinkPlayerItem(shortURL, @"https://example.com/a", itemID));
        assert(!LTShortLinkPlayerItem(shortURL, direct, @"123"));
    }
}
