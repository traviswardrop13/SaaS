import Foundation
import SonaFamilyMigration

#if canImport(RevenueCat)
import RevenueCat
#endif

/// Hands RevenueCat the parent-level facts it needs to show a customer and to
/// join that customer to the same PostHog person the native counts use.
///
/// The Swift app keeps RevenueCat's anonymous customer. Calling logIn would
/// switch identity and can strand an existing purchase, so this file never
/// logs in or out. Restore stays Apple's receipt on the same anonymous id.
///
/// `$posthogUserId` and `sona_fid` are the random id kept at
/// `sona.native.analytics-id.v1`. `$email` is set only when a grown-up typed
/// an address for the weekly report or a website restore. A child's name,
/// age, sounds and practice never leave this file. The optional reply address
/// on the feedback form is not sent: that screen promises the address is used
/// only to reply.
enum NativeRevenueCatIdentity {
    static let analyticsIDKey = "sona.native.analytics-id.v1"
    static let idPattern = "^[A-Za-z0-9_-]{8,40}$"

    static func analyticsID(defaults: UserDefaults = .standard) -> String {
        if let held = defaults.string(forKey: analyticsIDKey),
           held.range(of: idPattern, options: .regularExpression) != nil {
            return held
        }
        let minted = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(minted, forKey: analyticsIDKey)
        return minted
    }

    static func normalizedEmail(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let address = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.utf16.count <= 254,
              address.range(of: "^\\S+@\\S+\\.\\S+$", options: .regularExpression) != nil else { return nil }
        return address
    }

    /// Read the saved profile without NativeFamilyState.profile: that helper
    /// sits on the main actor, and this lookup also runs from restore callbacks.
    private static func savedProfile(of child: NativeFamilyChild) -> [String: Any] {
        guard let raw = child.profileJSON, let data = raw.data(using: .utf8) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    static func parentEmail(in document: NativeFamilyDocument?) -> String? {
        guard let document else { return nil }
        if let family = document.primaryFamily {
            if let active = family.activeChild,
               let email = normalizedEmail(savedProfile(of: active)["email"] as? String) {
                return email
            }
            for child in family.children {
                if let email = normalizedEmail(savedProfile(of: child)["email"] as? String) {
                    return email
                }
            }
            for key in ["sona.trial.v1", "sona.sub.v1"] {
                if let raw = family.storage[key],
                   let object = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
                   let email = normalizedEmail(object["email"] as? String) {
                    return email
                }
            }
        }
        if let origin = document.primaryOrigin,
           let email = normalizedEmail(document.websiteAccess?[origin.rawValue]?.email) {
            return email
        }
        return nil
    }

    /// Parent-level setup answers still saved on the profile. Child name, age
    /// and sounds stay off. Newer setup no longer asks interests or minutes;
    /// those keys are sent only when an older profile still holds them.
    static func customAttributes(in document: NativeFamilyDocument?) -> [String: String] {
        var attributes: [String: String] = [:]
        guard let child = document?.activeChild ?? document?.primaryFamily?.children.first else {
            return attributes
        }
        let profile = savedProfile(of: child)
        if let interests = profile["interests"] as? [String] {
            let kept = interests.filter { ["dinosaurs", "music", "sports", "food"].contains($0) }
            if !kept.isEmpty { attributes["interests"] = kept.joined(separator: ",") }
        }
        if let minutes = profile["dailyMinutes"] as? Int, [3, 5, 10].contains(minutes) {
            attributes["daily_minutes"] = String(minutes)
        } else if let minutes = profile["dailyMinutes"] as? NSNumber, [3, 5, 10].contains(minutes.intValue) {
            attributes["daily_minutes"] = String(minutes.intValue)
        }
        if let mode = profile["mode"] as? String, mode == "speech" || mode == "play" {
            attributes["practice_mode"] = mode
        }
        if parentEmail(in: document) != nil { attributes["weekly_email"] = "given" }
        return attributes
    }

    @MainActor
    static func sync(document: NativeFamilyDocument?, email: String? = nil,
                     defaults: UserDefaults = .standard) async {
        #if canImport(RevenueCat)
        guard Bundle.main.bundleIdentifier == "com.speaksona.app" else { return }
        let key = Bundle.main.object(forInfoDictionaryKey: "SonaRevenueCatPublicKey") as? String
        guard let key, key.hasPrefix("appl_") else { return }
        do {
            try await RevenueCatFamilyPurchaseClient(publicAPIKey: key).configurePreservingIdentity()
        } catch { return }
        guard Purchases.isConfigured else { return }

        let id = analyticsID(defaults: defaults)
        Purchases.shared.attribution.setPostHogUserID(id)
        var attributes = customAttributes(in: document)
        attributes["sona_fid"] = id
        Purchases.shared.attribution.setAttributes(attributes)
        if let address = normalizedEmail(email) ?? parentEmail(in: document) {
            Purchases.shared.attribution.setEmail(address)
        }
        #endif
    }
}
