import Foundation
import Observation

/// Only this presentation can hold a one-time password. The account carries
/// the username alone, so reopening the sheet never repeats or rotates it.
@Observable
final class PersonalLogin: Identifiable {
    private let email: String
    private(set) var user: String?
    private(set) var password: String?
    private(set) var busy = false
    private(set) var error: String?
    private(set) var needsSignIn = false

    init?(_ me: Me?) {
        guard let me, me.ok, let email = me.email, let state = me.appLogin else { return nil }
        self.email = email
        if case .issued(let name) = state { user = name }
    }

    func matches(_ me: Me?) -> Bool {
        me?.email == email && me?.appLogin == (user.map(Me.AppLogin.issued) ?? .needed)
    }

    func clear() { password = nil }

    @MainActor
    func load(in model: AppModel, reset: Bool = false) async {
        guard model.personalLogin === self, matches(model.me), !busy, !needsSignIn,
              password == nil, reset == (user != nil) else { return }
        busy = true
        error = nil
        defer { busy = false }
        var body = ["email": email, "action": reset ? "reset" : "ensure"]
        if reset { body["user"] = user }
        do {
            let result = try await model.api.call("api/slp/personal-login", method: "POST", body: body)
            // Closing and reopening (even for the same user) invalidates the request.
            guard !Task.isCancelled, model.personalLogin === self, matches(model.me) else { return }
            guard result["ok"] as? Bool == true, let name = result["user"] as? String, !name.isEmpty,
                  !reset || name == user else {
                throw APIError(message: "Your sign-in changed.", status: 409)
            }
            let issued = result["password"] as? String
            guard !reset || issued?.isEmpty == false else {
                throw APIError(message: "No password received.", status: 503)
            }
            user = name
            model.me?.appLogin = .issued(name)
            password = issued?.isEmpty == false ? issued : nil
        } catch {
            guard !Task.isCancelled, model.personalLogin === self, matches(model.me) else { return }
            let status = (error as? APIError)?.status
            needsSignIn = status == 401 || status == 409
            self.error = needsSignIn ? "Sign in again to get your app login." :
                reset ? "We couldn’t confirm the change. Request a new password to try again." :
                "We couldn’t load your app login. Please try again."
        }
    }
}
