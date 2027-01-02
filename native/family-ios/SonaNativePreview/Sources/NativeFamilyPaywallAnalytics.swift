import Foundation

/// Anonymous plan-screen counts. The phone posts to our own `/api/track`;
/// the server forwards what it recognises. No email, name, receipt or
/// RevenueCat customer id is included.
enum NativeFamilyPaywallAnalytics {
    static let endpoint = URL(string: "https://app.speaksona.com/api/track")!

    static func paywallShown(offering: String?, surface: String) {
        capture("paywall shown", ["offering": offering ?? "", "surface": surface])
    }

    static func planSelected(plan: String, offering: String?, price: String, surface: String) {
        capture("plan selected", ["plan": plan, "offering": offering ?? "", "price": price, "surface": surface])
    }

    static func purchaseCompleted(product: String, package: String, offering: String?, price: String, plan: String, surface: String) {
        capture("purchase completed", [
            "product": product, "package": package, "offering": offering ?? "",
            "price": price, "plan": plan, "surface": surface
        ])
    }

    private static func capture(_ event: String, _ properties: [String: String]) {
        var props = properties
        props["platform"] = "ios-native"
        props["source"] = "family-ios"
        #if DEBUG
        props["environment"] = "debug"
        #else
        props["environment"] = Bundle.main.bundleIdentifier?.contains("worlds-review") == true ? "debug" : "production"
        #endif
        let body: [String: Any] = ["e": event, "fid": NativeRevenueCatIdentity.analyticsID(), "p": props]
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: endpoint, timeoutInterval: 4)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }
}
