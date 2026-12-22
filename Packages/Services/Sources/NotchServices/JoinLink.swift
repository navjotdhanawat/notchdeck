import Foundation

/// A link to a video call.
public nonisolated struct JoinLink: Equatable, Sendable {
    public enum Service: String, Sendable { case zoom = "Zoom", meet = "Meet", teams = "Teams" }
    public let service: Service
    public let url: URL

    /// The first call link in an event's address, place and notes, in that order. Anything else
    /// that looks like a link is left alone, so Join never opens a stranger's page.
    public static func find(in texts: [String?]) -> JoinLink? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for text in texts.compactMap(\.self) where !text.isEmpty {
            let text = String(text.prefix(20_000))
            for match in detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? [] {
                if let link = match.url.flatMap({ JoinLink($0) }) { return link }
            }
        }
        return nil
    }

    init?(_ url: URL) {
        let url = Self.unwrapped(url)
        guard url.scheme?.lowercased() == "https", url.user() == nil, let host = url.host()?.lowercased() else { return nil }
        let path = url.path()
        func isHost(_ name: String) -> Bool { host == name || host.hasSuffix("." + name) }
        func starts(_ prefixes: String...) -> Bool { prefixes.contains { path.hasPrefix($0) && path.count > $0.count } }

        if isHost("zoom.us") || isHost("zoomgov.com"), starts("/j/", "/my/", "/s/", "/w/", "/wc/") {
            service = .zoom
        } else if host == "meet.google.com", path.wholeMatch(of: /\/[a-z]{3}-[a-z]{4}-[a-z]{3}\/?/) != nil || starts("/lookup/") {
            service = .meet
        } else if host == "teams.microsoft.com" && starts("/l/meetup-join/", "/meet/") || host == "teams.live.com" && starts("/meet/") {
            service = .teams
        } else {
            return nil
        }
        self.url = url
    }

    /// Outlook and Google wrap links in one of their own that carries the real one.
    private static func unwrapped(_ url: URL) -> URL {
        guard let host = url.host()?.lowercased() else { return url }
        let name = host.hasSuffix(".safelinks.protection.outlook.com") ? "url" : host == "www.google.com" && url.path() == "/url" ? "q" : nil
        guard let name, let inner = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == name })?.value else { return url }
        return URL(string: inner) ?? url
    }
}
