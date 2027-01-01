import Foundation

/// Whether this phone may ask Apple to show its App Store review prompt.
/// Sona asks once per install, at the end of the first finished game.
/// The view makes the StoreKit call, so this rule can be checked without it.
struct ReviewPromptGate {
    static let key = "sona.review-prompt.requested.v1"
    /// Lets the results land before Apple's prompt covers them.
    static let delay: TimeInterval = 1

    var defaults = UserDefaults.standard
    var arguments = ProcessInfo.processInfo.arguments
    var environment = ProcessInfo.processInfo.environment

    /// Tests and the review pictures must not have a system prompt over them.
    /// The pictures open the app with these two arguments (see ios.yml); a
    /// family's app is never launched with either.
    private var isAutomated: Bool {
        environment["XCTestConfigurationFilePath"] != nil
            || arguments.contains("--picture") || arguments.contains("--demo-roster")
    }

    var mayAsk: Bool { !isAutomated && !defaults.bool(forKey: Self.key) }

    /// True once, ever. It is saved before the caller asks Apple, because
    /// Apple never says whether the prompt was shown.
    func claim() -> Bool {
        guard mayAsk else { return false }
        defaults.set(true, forKey: Self.key)
        return true
    }
}
