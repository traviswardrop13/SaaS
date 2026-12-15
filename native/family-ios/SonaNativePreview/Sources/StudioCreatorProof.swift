#if (DEBUG || SONA_STUDIO) && SONA_STUDIO_SALES
import Foundation

/// Ephemeral proof from StoreKit's verified current entitlements. The server
/// independently verifies the signed transaction before spending AI credits.
struct StudioCreatorProof {
    enum Kind { case autoRenewable, nonConsumable }
    static let bundleID = "com.speaksona.app"
    static let subscriptions: Set<String> = [
        "com.speaksona.app.annual", "com.speaksona.app.weekly", "com.speaksona.app.monthly"
    ]
    static let lifetime = "com.speaksona.app.lifetime"
    static let groupID = "22245134"
    private let signed: String
    private let remoteAllowed: Bool
    let expiry: Date?

    init?(bundle: String, product: String, group: String?, kind: Kind, revoked: Bool,
          upgraded: Bool, expiry: Date?, signed: String, remoteAllowed: Bool, now: Date = Date()) {
        guard bundle == Self.bundleID, !revoked, !upgraded,
              !signed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        switch kind {
        case .autoRenewable:
            guard Self.subscriptions.contains(product), group == Self.groupID,
                  let expiry, expiry > now else { return nil }
        case .nonConsumable:
            guard product == Self.lifetime, group == nil, expiry == nil else { return nil }
        }
        self.expiry = expiry
        self.signed = signed
        self.remoteAllowed = remoteAllowed
    }

    func isCurrent(at now: Date = Date()) -> Bool {
        expiry.map { now < $0 } ?? true
    }

    /// A local StoreKit fixture can exercise the editor but never call hosted AI.
    func transaction(at now: Date = Date()) -> String? {
        remoteAllowed && isCurrent(at: now) ? signed : nil
    }
}
#endif
