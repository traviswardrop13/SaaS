#if (DEBUG || SONA_STUDIO) && SONA_STUDIO_SALES
import Foundation

/// Kept only in memory. The only production input is a StoreKit-verified
/// current entitlement. A family plan, account login or local trial is unrelated.
struct StudioCreatorProof {
    static let productID = "com.speaksona.app.studio.monthly"
    static let groupID = "22245134"
    private let signed: String
    let expiry: Date

    init?(product: String, group: String?, autoRenewable: Bool, revoked: Bool,
          upgraded: Bool, expiry: Date?, signed: String, now: Date = Date()) {
        guard product == Self.productID, group == Self.groupID, autoRenewable,
              !revoked, !upgraded, let expiry, expiry > now, !signed.isEmpty else { return nil }
        self.expiry = expiry
        self.signed = signed
    }

    func transaction(at now: Date = Date()) -> String? {
        now < expiry ? signed : nil
    }
}
#endif
