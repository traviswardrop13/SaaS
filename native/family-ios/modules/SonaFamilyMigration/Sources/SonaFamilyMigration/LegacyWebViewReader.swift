#if canImport(WebKit)
import Foundation
import WebKit

/// Capture only a quiesced migration document in the OLD app's default store.
/// This reader does not load URLs or create WebViews: the host must supply a
/// controlled document at the exact origin, block all outgoing traffic and stop
/// legacy writers. See the migration package README before wiring a release.
@MainActor
public enum LegacyWebViewReader {
    public static func capture(from webView: WKWebView, expectedOrigin: LegacyOrigin) async throws -> LegacySnapshot {
        guard webView.configuration.websiteDataStore === WKWebsiteDataStore.default(),
              matches(webView.url, expectedOrigin) else { throw MigrationError.wrongOrigin }
        guard let url = Bundle.module.url(forResource: "CaptureLegacyStorage", withExtension: "js"),
              let script = try? String(contentsOf: url, encoding: .utf8) else {
            throw MigrationError.invalidCapture
        }
        let result = try await webView.runLegacyScript("return await \(script);")
        guard matches(webView.url, expectedOrigin) else { throw MigrationError.wrongOrigin }
        guard let string = result as? String, let data = string.data(using: .utf8) else {
            throw MigrationError.invalidCapture
        }
        return try LegacySnapshot.decodeCapture(data, expectedOrigin: expectedOrigin)
    }

    static func matches(_ url: URL?, _ origin: LegacyOrigin) -> Bool {
        guard let url, let expected = URL(string: origin.rawValue) else { return false }
        return url.scheme == expected.scheme && url.host == expected.host && url.port == expected.port
            && url.user == nil && url.password == nil
    }
}

extension WKWebView {
    /// The same as WebKit's own `callAsyncJavaScript(…) async`, which must not
    /// be used: it lives in libswiftWebKit, a library iOS 18 and older do not
    /// have, so an app that calls it closes the moment it is opened there
    /// (31 Dec 2026). The Objective-C method underneath is in every iOS we support.
    @MainActor
    func runLegacyScript(_ body: String, arguments: [String: Any] = [:]) async throws -> Any? {
        let answer: ScriptAnswer = try await withCheckedThrowingContinuation { continuation in
            __callAsyncJavaScript(body, arguments: arguments, inFrame: nil, in: .defaultClient) { value, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: ScriptAnswer(value: value)) }
            }
        }
        return answer.value
    }
}

/// WebKit answers on the main actor, where the caller is.
private struct ScriptAnswer: @unchecked Sendable { let value: Any? }
#endif
