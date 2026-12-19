import Foundation

/// The Hub shares one existing clinician sign-in with WebKit. Never pass
/// credentials through scripts, an address, or the system browser.
struct CreatorHubSession {
    let url: URL
    let cookie: HTTPCookie

    init?(base: URL, cookies: [HTTPCookie], now: Date = Date()) {
        guard let host = base.host, base.scheme == "https", base.port == nil,
              base.user == nil, base.password == nil else { return nil }
        #if DEBUG
        guard host == "app.speaksona.com" || host.hasSuffix(".vercel.app") else { return nil }
        #else
        guard host == "app.speaksona.com" else { return nil }
        #endif
        guard let destination = URL(string: "/slps#creator", relativeTo: base)?.absoluteURL,
              let session = cookies.first(where: {
                  $0.name == "slp_session" && $0.domain == host && $0.path == "/" &&
                  $0.isSecure && $0.isHTTPOnly && !$0.value.isEmpty && ($0.expiresDate ?? .distantPast) > now
              }) else { return nil }
        url = destination
        cookie = session
    }

    private static let sections: Set<String> = [
        "creator", "creator/start", "creator/hooks", "creator/trends", "creator/videos", "creator/help"
    ]

    // The application leaves WebKit. Hand the browser only this public URL,
    // never the dashboard's request, cookies, query string or fragment.
    private static let form = "https://docs.google.com/forms/d/e/1FAIpQLSdsarxdJ-h3kwr5xb7pLTH_HYlXoCL4hBs8SaTdByfAhoWPIA/viewform"

    func applicationURL(for target: URL?, from page: URL?) -> URL? {
        guard allows(page), target?.absoluteString == Self.form else { return nil }
        return URL(string: Self.form)
    }

    // A navigation response may omit the fragment because it isn't sent
    // over HTTP. The only document this view can show is the Hub.
    func allows(_ target: URL?) -> Bool {
        guard let target else { return false }
        return target.scheme == "https" && target.host == url.host && target.port == nil &&
            target.user == nil && target.password == nil && target.path == "/slps" &&
            target.query == nil && (target.fragment.map(Self.sections.contains) ?? true)
    }
}
