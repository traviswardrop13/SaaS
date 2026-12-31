#if canImport(WebKit)
import WebKit
import XCTest
@testable import SonaFamilyMigration

/// The call that reads (and clears) a family's old records, on a real web view.
@MainActor
final class LegacyScriptTests: XCTestCase {
    func testAnswersArgumentsWaitingNothingAndErrors() async throws {
        let view = WKWebView(frame: .zero)
        let text = try await view.runLegacyScript("return await (async () => 'kept')();")
        XCTAssertEqual(text as? String, "kept")
        let yes = try await view.runLegacyScript("return expected.a === 'x' && expected.b === null;",
                                                 arguments: ["expected": ["a": "x", "b": NSNull()] as [String: Any]])
        XCTAssertEqual(yes as? Bool, true)
        let nothing = try await view.runLegacyScript("return null;")
        XCTAssertNil(nothing as? String)
        do {
            _ = try await view.runLegacyScript("throw new Error('no');")
            XCTFail("a failed script must say so")
        } catch {}
    }
}
#endif
