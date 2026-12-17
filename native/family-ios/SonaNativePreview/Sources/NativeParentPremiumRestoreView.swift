import SwiftUI
import SonaFamilyMigration

@MainActor
struct NativeParentPremiumRestoreView: View {
    @ObservedObject var store: NativeParentPremiumStore
    let origin: LegacyOrigin

    @State private var email = ""
    @State private var code = ""
    @State private var challenge: String?
    @State private var notice = ""
    @State private var busy = false
    @State private var operation: Task<Void, Never>?
    @FocusState private var field: Field?
    private enum Field { case email, code }

    var body: some View {
        Form {
            switch store.status(for: origin) {
            case .signedOut:
                if challenge == nil {
                    Section {
                        Text("Use the parent email address you used to buy lifetime Premium on speaksona.com.")
                        TextField("Parent email address", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($field, equals: .email)
                            .privacySensitive()
                            .accessibilityIdentifier("parent-premium-email")
                        Button("Send my sign-in code", action: requestCode)
                            .buttonStyle(EchoAction.Style())
                            .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("parent-premium-send")
                    } header: { Text("Restore your family’s access") }
                } else {
                    Section {
                        Text("Enter the 8-digit code sent to \(email). It expires in 10 minutes.")
                            .privacySensitive()
                        TextField("8-digit code", text: $code)
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                            .focused($field, equals: .code)
                            .privacySensitive()
                            .accessibilityIdentifier("parent-premium-code")
                        Button("Send a new code", action: requestCode)
                        Button("Use a different email") {
                            challenge = nil
                            code = ""
                            notice = ""
                            field = .email
                        }
                    } header: { Text("Check your email") }
                }
            case .signedIn:
                Section {
                    Text("No active web purchase is confirmed for this email. If you just paid, check again in a moment.")
                    Button("Check purchase") { perform { try await store.refresh(origin: origin) } }
                        .buttonStyle(EchoAction.Style())
                        .accessibilityIdentifier("parent-premium-refresh")
                    signOut
                } header: { Text("Signed in") }
            case .premium:
                Section {
                    Label("Lifetime Premium is ready", systemImage: "checkmark.circle.fill")
                        .accessibilityIdentifier("parent-premium-active")
                    Text("Return to your games or books to use your family’s Premium access.")
                    signOut
                }
            }
            if busy || !notice.isEmpty {
                Section {
                    if busy { ProgressView("Checking…") }
                    if !notice.isEmpty {
                        Text(notice).accessibilityIdentifier("parent-premium-message")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.status(for: origin) == .signedOut, challenge != nil {
                verifyFooter
            }
        }
        .disabled(busy)
        .navigationTitle("Restore web purchase")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            operation?.cancel()
            challenge = nil
            code = ""
            email = ""
        }
    }

    private var verifyFooter: some View {
        Button(action: verifyCode) {
            Text("Verify and restore")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(EchoAction.Style())
        .disabled(!validCode)
        .accessibilityIdentifier("parent-premium-verify")
        .frame(maxWidth: 492)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private var validCode: Bool {
        code.utf8.count == 8 && code.utf8.allSatisfy { (48...57).contains($0) }
    }

    private var signOut: some View {
        Button("Sign out on this device") { perform { try await store.signOut(origin: origin) } }
            .accessibilityIdentifier("parent-premium-sign-out")
    }

    private func requestCode() {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        perform {
            let next = try await store.requestCode(email: address, origin: origin)
            try Task.checkCancellation()
            email = address
            code = ""
            challenge = next
            field = .code
        }
    }

    private func verifyCode() {
        guard validCode, let challenge else { return }
        perform {
            try await store.verify(email: email, code: code, challenge: challenge, origin: origin)
            try Task.checkCancellation()
            field = nil
            self.challenge = nil
            code = ""
            email = ""
        }
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        notice = ""
        operation = Task { @MainActor in
            defer { busy = false }
            do { try await action() }
            catch {
                if !Task.isCancelled { notice = error.localizedDescription }
            }
        }
    }
}
