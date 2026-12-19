import SwiftUI
import UIKit

struct MyAppLoginButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.me?.appLogin != nil {
            Button { model.openPersonalLogin() } label: { Label("My app login", systemImage: "iphone") }
        }
    }
}

struct PersonalLoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let login: PersonalLogin
    @State private var confirmingReset = false
    @State private var copied: String?
    @State private var copyChange: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Image("Echo").resizable().scaledToFit().frame(width: 56, height: 56).accessibilityHidden(true)
                        Text("Your app login").font(.system(.title, design: .rounded, weight: .bold))
                    }
                    Text("Use this login on your own iPhone or iPad. Families get separate logins.")
                    if login.busy {
                        ProgressView("Getting your login ready…").frame(maxWidth: .infinity)
                    } else {
                        if let error = login.error {
                            Text(error).font(.callout).foregroundStyle(.red)
                            if login.needsSignIn {
                                Button("Sign in again") { Task { await model.signOut() } }
                            } else if login.user == nil {
                                Button("Try again") { Task { await login.load(in: model) } }
                            }
                        }
                        if let user = login.user, !login.needsSignIn {
                            VStack(spacing: 12) {
                                credential("Username", user)
                                if let password = login.password {
                                    Divider()
                                    credential("Password", password)
                                }
                            }
                            .padding().background(Color.sonaButter.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
                            .privacySensitive()
                            if login.password != nil {
                                Text("Save this password now. It’s shown only once.").font(.callout)
                            } else {
                                Text("Use the password you saved, or get a new one here.").font(.callout)
                                Button("Get a new password") { confirmingReset = true }
                            }
                            Text("Open Sona and tap **Log in**. Enter your details. If asked to share progress, choose **No thanks — just use Sona**.")
                            Link(destination: URL(string: "https://apps.apple.com/us/app/sona-speech/id6785755867")!) {
                                Label("Download Sona", systemImage: "arrow.down.app")
                                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .opacity(scenePhase == .active && model.personalLogin === login ? 1 : 0)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { model.personalLogin = nil }
                }
            }
            .confirmationDialog("Replace your Sona app password?", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("Get a new password", role: .destructive) {
                    Task { await login.load(in: model, reset: true) }
                }
            } message: { Text("Your current password will stop working.") }
        }
        .task { await login.load(in: model) }
        .onDisappear {
            login.clear()
            // Never clear something the clinician copied in another app.
            if let copyChange, UIPasteboard.general.changeCount == copyChange {
                UIPasteboard.general.items = []
            }
        }
    }

    private func credential(_ label: String, _ value: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.subheadline).foregroundStyle(Color.sonaMuted)
                Text(value).font(.body.monospaced().weight(.semibold))
            }
            Spacer()
            Button(copied == label ? "Copied" : "Copy") {
                let board = UIPasteboard.general
                board.setItems([["public.utf8-plain-text": value]], options: [
                    .localOnly: true, .expirationDate: Date().addingTimeInterval(120)
                ])
                copied = label
                copyChange = board.changeCount
            }
            .accessibilityLabel("Copy \(label.lowercased())")
            .frame(minHeight: 44)
        }
    }
}
