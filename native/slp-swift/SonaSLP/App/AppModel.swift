import Foundation
import Observation

/// Where the app is, and the caseload it has loaded. One object, handed to
/// every screen, so Today and Caseload always read the same list.
@Observable
final class AppModel {
    enum Phase { case starting, signedOut, needsProfile, ready }
    let api: API
    init(api: API = .shared) { self.api = api }
    var phase: Phase = .starting {
        didSet { if phase == .signedOut { me = nil } }
    }
    var me: Me? {
        didSet {
            if let personalLogin, !personalLogin.matches(me) { self.personalLogin = nil }
            if oldValue?.email != me?.email { kids = []; invites = []; loadError = nil }
        }
    }
    var personalLogin: PersonalLogin? {
        didSet {
            if personalLogin !== oldValue { oldValue?.clear() }
        }
    }
    var kids: [Kid] = []
    var invites: [Invite] = []
    var loading = false
    var loadError: String?

    var liveKids: [Kid] { kids.filter { !$0.archived } }

    func openPersonalLogin() {
        guard phase == .ready || phase == .needsProfile, personalLogin == nil else { return }
        personalLogin = PersonalLogin(me)
    }

    @MainActor
    func start() async {
        personalLogin = nil
        do {
            let me = try await api.decode(Me.self, "api/slp/auth/me")
            guard me.ok else { phase = .signedOut; return }
            self.me = me
            // A verified clinician needn't wait for a caseload download.
            phase = (me.code ?? "").isEmpty ? .needsProfile : .ready
            if me.appLogin == .needed { openPersonalLogin() }
            if phase == .ready { await load() }
        } catch let e as APIError where e.status != 0 {
            phase = .signedOut          // the server answered: not signed in
        } catch {
            // No connection at launch: keep the person signed in if a cookie
            // exists, and let Today show the error with a retry.
            phase = HTTPCookieStorage.shared.cookies(for: API.shared.base)?.isEmpty == false ? .ready : .signedOut
            loadError = (error as? APIError)?.message
        }
    }

    @MainActor
    func load() async {
        let email = me?.email
        loading = true; defer { loading = false }
        do {
            let r = try await api.decode(Roster.self, "api/slp")
            guard me?.email == email else { return }
            kids = r.kids; invites = r.invites; loadError = nil
            phase = .ready
        } catch let e as APIError {
            guard me?.email == email else { return }
            if e.status == 401 { phase = .signedOut }
            else { loadError = e.message; if phase == .starting { phase = .ready } }
        } catch {
            guard me?.email == email else { return }
            loadError = "Couldn't load your caseload. Pull down to try again."
            if phase == .starting { phase = .ready }
        }
    }

    @MainActor
    func signOut() async {
        phase = .starting
        me = nil
        _ = try? await api.call("api/slp/auth/logout", method: "POST", body: [:])
        api.clearCookies()
        phase = .signedOut
    }
}
