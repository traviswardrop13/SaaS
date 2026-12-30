#if os(iOS)
import SwiftUI

/// Shown in Settings (behind the grown-ups check) and on a parent's setup price
/// screen. No deep link or child screen constructs it.
public struct FamilyEmailRestoreView: View {
    @ObservedObject private var store: FamilyEmailRestoreStore
    @State private var email = ""
    @State private var expanded: Bool
    public init(store: FamilyEmailRestoreStore, expanded: Bool = false) {
        self.store = store
        _expanded = State(initialValue: expanded)
    }
    public var body: some View {
        DisclosureGroup("Already paid on speaksona.com?", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Restore your website access with the email you used on speaksona.com.")
                    .font(.subheadline).foregroundStyle(.secondary)
                TextField("Email you used on speaksona.com", text: $email)
                    .keyboardType(.emailAddress).textContentType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder).privacySensitive()
                    .disabled(store.busy || store.needsSaveRetry)
                    .accessibilityIdentifier("family-website-restore-email")
                if store.needsSaveRetry {
                    Button("Try saving again") { Task { await store.retrySave() } }
                        .disabled(store.busy).accessibilityIdentifier("family-website-restore-save")
                } else {
                    Button { Task { await store.restore(email: email) } } label: {
                        HStack {
                            if store.busy { ProgressView() }
                            Text("Restore access")
                        }.frame(minHeight: 44)
                    }.disabled(!store.canRestore).accessibilityIdentifier("family-website-restore-submit")
                }
                if let notice = store.notice {
                    Text(notice.text).font(.subheadline).accessibilityIdentifier("family-website-restore-status")
                }
            }.padding(.top, 10)
        }.accessibilityIdentifier("family-website-restore")
    }
}
#endif
