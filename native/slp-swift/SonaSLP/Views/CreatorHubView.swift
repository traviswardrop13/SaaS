import SwiftUI
import WebKit

/// The dashboard checks creator access and shows the application or tools.
/// The other tabs stay native.
struct CreatorHubView: View {
    @Environment(AppModel.self) private var model
    @State private var state = HubState.loading

    var body: some View {
        ZStack {
            switch state {
            case .expired:
                ContentUnavailableView {
                    Label("Please sign in again", systemImage: "person.crop.circle")
                } actions: {
                    Button("Sign out") { Task { await model.signOut() } }
                }
            case .failed:
                ContentUnavailableView {
                    Label("Couldn’t open Creator Program", systemImage: "wifi.exclamationmark")
                } actions: {
                    Button("Try again") { state = .loading }.buttonStyle(.borderedProminent)
                }
            case .loading, .ready:
                HubBrowser(state: $state)
                    .opacity(state == .loading ? 0 : 1)
                    .allowsHitTesting(state == .ready)
                if state == .loading { ProgressView("Opening Creator Program…") }
            }
        }
        .navigationTitle("Creator Program")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private enum HubState { case loading, ready, failed, expired }

private struct HubBrowser: UIViewRepresentable {
    @Binding var state: HubState

    func makeCoordinator() -> Coordinator { Coordinator(state: $state) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.applicationNameForUserAgent = "SonaSLPApp/2 SonaCreatorHub/1"
        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsLinkPreview = false
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        context.coordinator.start(view)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        // SwiftUI redraws must not reload a half-written script or upload.
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.bootstrap?.cancel()
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        @Binding var state: HubState
        var bootstrap: Task<Void, Never>?
        private var session: CreatorHubSession?

        init(state: Binding<HubState>) { _state = state }

        func start(_ view: WKWebView) {
            bootstrap = Task { [weak view] in
                guard !Task.isCancelled, let view else { return }
                let base = API.shared.base
                let cookies = HTTPCookieStorage.shared.cookies(for: base) ?? []
                guard let session = CreatorHubSession(base: base, cookies: cookies) else {
                    state = .expired
                    return
                }
                self.session = session
                await view.configuration.websiteDataStore.httpCookieStore.setCookie(session.cookie)
                guard !Task.isCancelled else { return }
                view.load(URLRequest(url: session.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25))
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let session, navigationAction.request.httpMethod == "GET" else { return .cancel }
            // A target="_blank" link has no target frame. Keep the clinician's
            // page intact and never let the new window inherit its session.
            if navigationAction.targetFrame == nil {
                if navigationAction.navigationType == .linkActivated, navigationAction.sourceFrame.isMainFrame,
                   let application = session.applicationURL(for: navigationAction.request.url, from: webView.url) {
                    UIApplication.shared.open(application, options: [:], completionHandler: nil)
                }
                return .cancel
            }
            guard navigationAction.targetFrame?.isMainFrame == true else { return .cancel }
            if session.allows(navigationAction.request.url) { return .allow }
            if navigationAction.request.url?.host == session.url.host,
               navigationAction.request.url?.path == "/slp-login.html" { state = .expired }
            return .cancel
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            guard let session, navigationResponse.isForMainFrame,
                  session.allows(navigationResponse.response.url),
                  let response = navigationResponse.response as? HTTPURLResponse,
                  response.statusCode == 200, response.mimeType == "text/html" else {
                state = .failed
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // An older dashboard would silently fall back to Session games.
            // Verify its embedded Hub is present before showing any content.
            let check = """
            window.__sonaSlpApp === true && !!document.querySelector('body.creator-embedded #page-creator')
                && typeof window.CreatorHub?.mount === 'function'
            """
            webView.evaluateJavaScript(check) { [weak self] result, _ in
                guard let self, self.state == .loading else { return }
                self.state = result as? Bool == true ? .ready : .failed
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if state != .expired { state = .failed }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if state != .expired { state = .failed }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { state = .failed }

        // Screenshot selection uses WebKit's standard image file input.
        // No page needs a live camera or microphone feed.
        func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                     initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
            .deny
        }
    }
}
