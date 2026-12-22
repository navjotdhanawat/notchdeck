import Testing
@testable import NotchServices

struct JoinLinkTests {
    @Test(arguments: [
        ("https://zoom.us/j/123456789?pwd=abc", JoinLink.Service.zoom), ("https://us02web.zoom.us/j/123456789", .zoom),
        ("Join: https://acme.zoom.us/my/sam.", .zoom), ("https://meet.google.com/abc-defg-hij", .meet),
        ("Video call link: https://meet.google.com/abc-defg-hij\nOr dial: +1 555 0100", .meet),
        ("https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0?context=%7b%7d", .teams),
        ("https://teams.microsoft.com/meet/2345678?p=xyz", .teams), ("https://teams.live.com/meet/9345", .teams),
        ("<a href=\"https://zoom.us/j/99\">Join</a>", .zoom),
        ("https://eur01.safelinks.protection.outlook.com/?url=https%3A%2F%2Fzoom.us%2Fj%2F55&data=1", .zoom),
        ("https://www.google.com/url?q=https://meet.google.com/abc-defg-hij&sa=D", .meet),
        ("Agenda https://example.com/doc then https://zoom.us/j/1", .zoom),
    ])
    func findsCalls(text: String, service: JoinLink.Service) { #expect(JoinLink.find(in: [text])?.service == service) }

    @Test(arguments: [
        "", "Zoom at 3", "https://example.com/j/123", "https://zoom.us.evil.com/j/123", "https://evilzoom.us/j/123", "http://zoom.us/j/123",
        "https://zoom.us/pricing", "https://zoom.us/j/", "https://meet.google.com/", "https://meet.google.com/landing", "https://teams.microsoft.com/downloads",
        "https://zoom.us@evil.com/j/123", "https://user@zoom.us/j/123", "https://www.google.com/url?q=https://evil.com/j/1", "file:///j/1",
        "https://eur01.safelinks.protection.outlook.com/?url=https%3A%2F%2Fevil.com%2Fj%2F55",
    ])
    func leavesOtherLinksAlone(text: String) { #expect(JoinLink.find(in: [text]) == nil) }

    @Test func theEventsOwnAddressWins() {
        let link = JoinLink.find(in: [nil, "https://meet.google.com/abc-defg-hij", "https://zoom.us/j/1"])
        #expect(link?.url.absoluteString == "https://meet.google.com/abc-defg-hij")
        #expect(JoinLink.find(in: ["x https://eur01.safelinks.protection.outlook.com/?url=https%3A%2F%2Fzoom.us%2Fj%2F55"])?.url.absoluteString == "https://zoom.us/j/55")
    }
}
