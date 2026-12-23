"""Run the real Studio access controller with isolated StoreKit and HTTP fixtures."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

src = Path(__file__).resolve().parents[1] / "SonaNativePreview/Sources"
controller = (src / "StudioPurchase.swift").read_text()
# Substitute only the environment, never the controller or entitlement logic.
for actual, fixture in [
    ("import StoreKit", ""),
    ("Bundle.main.bundleIdentifier", "Fixture.bundleID"),
    ("URLSession(configuration: .ephemeral)", "Fixture()"),
]:
    assert controller.count(actual) == 1, actual
    controller = controller.replace(actual, fixture)
assert "URLSession" not in controller and "Purchases.shared" not in controller

checks = r'''
import Foundation

enum StudioFailure: Error { case subscription }
struct Fixture {
    static var bundleID = "com.speaksona.app"
    static var reply = #"{"ok":false}"#
    static var calls = 0
    static var status = 200
    func finishTasksAndInvalidate() {}
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        precondition(request.httpMethod == "GET" && request.httpBody == nil && !request.httpShouldHandleCookies)
        precondition(request.url?.absoluteString == "https://app.speaksona.com/api/studio")
        Self.calls += 1
        return (Data(Self.reply.utf8), HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!)
    }
}

enum StoreKit {
    enum Evidence {
        case verified(Transaction)
        case unverified
        var jwsRepresentation: String {
            if case .verified(let value) = self { return value.productID + ".signature" }
            return "unverified"
        }
    }
    struct Transaction {
        enum Product { case autoRenewable, nonConsumable, consumable }
        enum Environment { case production, sandbox, xcode }
        var appBundleID = "com.speaksona.app"
        var productID = "com.speaksona.app.annual"
        var subscriptionGroupID: String? = "22245134"
        var productType = Product.autoRenewable
        var expirationDate: Date? = Date().addingTimeInterval(3600)
        var revocationDate: Date?
        var isUpgraded = false
        var environment = Environment.production
        var environmentStringRepresentation: String { "Production" }
        static var receipts: [Evidence] = []
        static var currentEntitlements: AsyncStream<Evidence> {
            AsyncStream { continuation in
                for item in receipts { continuation.yield(item) }
                continuation.finish()
            }
        }
        static let (updates, listener) = AsyncStream<Evidence>.makeStream()
    }
}

extension StudioPurchase {
    func waitForWriterCheck() async { await readiness?.value }
}

@main @MainActor enum AccessChecks {
    static func main() async throws {
        typealias Apple = StoreKit.Transaction
        let gate = StudioPurchase()
        var plan = Apple()
        func refresh(_ receipts: [StoreKit.Evidence]) async {
            Apple.receipts = receipts
            await gate.refresh()
            await gate.waitForWriterCheck()
        }
        await refresh([.unverified])
        precondition(!gate.unlocked && !gate.onlineReady && !gate.busy)
        gate.updatePremiumAccess(true)
        precondition(gate.unlocked && gate.transaction == nil && !gate.onlineReady)
        gate.updatePremiumAccess(false)
        precondition(!gate.unlocked)
        for env in [Apple.Environment.sandbox, .xcode] {
            plan.environment = env
            await refresh([.verified(plan)])
            precondition(gate.unlocked && gate.transaction == nil && !gate.onlineReady)
        }
        precondition(Fixture.calls == 0)
        plan.environment = .production
        await refresh([.verified(plan)])
        precondition(gate.unlocked && gate.transaction != nil && !gate.onlineReady)
        Fixture.reply = #"{"ok":true,"entitlement":"other"}"#
        await refresh([.verified(plan)])
        precondition(!gate.onlineReady)
        Fixture.reply = #"{"ok":true,"entitlement":"full"}"#
        await refresh([.verified(plan)])
        precondition(gate.unlocked && gate.onlineReady)
        // An endpoint disappearing must hide the remote action even after
        // a successful check and even if the response body is unchanged.
        Fixture.status = 404
        await refresh([.verified(plan)])
        precondition(gate.unlocked && !gate.onlineReady)
        Fixture.status = 200
        await refresh([.verified(plan)])
        let old = gate.transaction!
        try await gate.confirm(old)
        plan.revocationDate = Date()
        Apple.receipts = [.verified(plan)]
        do { try await gate.confirm(old); preconditionFailure("Accepted revoked proof") }
        catch StudioFailure.subscription {}
        Apple.listener.yield(.verified(plan))
        for _ in 0..<100 where gate.unlocked { try await Task.sleep(nanoseconds: 2_000_000) }
        precondition(!gate.unlocked && !gate.onlineReady && gate.transaction == nil)
        gate.updatePremiumAccess(true)
        await refresh([.verified(plan)])
        precondition(gate.unlocked && !gate.onlineReady && gate.transaction == nil)
        gate.updatePremiumAccess(false)
        let lifetime = Apple(productID:"com.speaksona.app.lifetime", subscriptionGroupID:nil,
                             productType:.nonConsumable, expirationDate:nil)
        await refresh([.verified(lifetime)])
        precondition(gate.unlocked && gate.onlineReady)
        do { try await gate.confirm(old); preconditionFailure("Stale proof survived a plan change") }
        catch StudioFailure.subscription {}
        try await gate.confirm(gate.transaction!)
        let bad = Apple(productType:.consumable)
        await refresh([.verified(bad)])
        precondition(!gate.unlocked && gate.transaction == nil)
        Fixture.bundleID = "com.speaksona.preview"
        let preview = StudioPurchase()
        preview.updatePremiumAccess(true)
        Apple.receipts = [.verified(lifetime)]
        await preview.refresh()
        precondition(!preview.unlocked && preview.transaction == nil && !preview.onlineReady)
        print("PASS Premium controller, plan changes, refunds, offline grants, readiness, preview and sandbox isolation")
    }
}
'''

with TemporaryDirectory(prefix="sona-studio-premium-") as temp:
    folder = Path(temp)
    test = folder / "Check.swift"
    test.write_text(controller + "\n" + checks)
    run(["swiftc", "-swift-version", "5", "-DSONA_STUDIO", "-DSONA_STUDIO_SALES",
         "-Xfrontend", "-disable-sandbox", "-module-cache-path", folder / "modules",
         src / "StudioCreatorProof.swift", test, "-o", folder / "check"], check=True)
    run([folder / "check"], check=True)
