import SwiftUI

/// The family's settings and progress behind the grown-ups check.
struct GrownUpsView: View {
    @Binding var targetSound: String
    let player: PreviewPlayer
    let players: [PreviewPlayer]
    let onSwitchPlayer: (String) -> Void
    let onAddPlayer: () -> Void
    var onRemovePlayer: ((String) async throws -> Bool)?
    let familyUsername: String?
    let sharingProgress: Bool
    let homework: FamilyHomework?
    var selectedGameCount: Int? = nil
    let displayedSound: String
    var practice: NativePracticeSummary?
    var onSendProgress: (() async -> Bool)?
    var focusOptions: [String] = []
    var onToggleFocus: (String) -> Void = { _ in }
    var sessionQuickStart: (() -> TherapistQuickStartView)?
    var playerSettings: (() -> AnyView)?
    let onFamilyLogin: () -> Void
    let onChangePassword: (String, String) async throws -> Void
    let onStopSharing: () async throws -> Void
    var storefront: (() -> AnyView)?
    var parentPremiumRestore: (() -> AnyView)?
    var movingPhones: (() -> AnyView)?
    var weeklyReport: (() -> AnyView)?

    #if DEBUG || SONA_STUDIO
    @Environment(\.studioEntry) private var studio
    #endif
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var unlocked = false
    @State private var showSharingConfirmation = false
    @State private var stoppingSharing = false
    @State private var sharingStatus = ""

    static let sounds = ["P", "B", "M", "N", "T", "D", "K", "G", "F", "V", "S", "Z", "SH", "CH", "J", "L", "R", "TH", "THV"]

    var body: some View {
        SonaNavigation {
            Group {
                if unlocked {
                    ScrollView {
                        settings.familySettingsContent()
                    }
                } else {
                    GrownUpsCodeCheck { unlocked = true }
                }
            }
            .background(GrownUpsPalette.paper.ignoresSafeArea())
            .foregroundStyle(GrownUpsPalette.ink)
            .navigationTitle(unlocked ? "Settings" : "Grown-ups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.body.weight(.semibold))
                        .accessibilityIdentifier("grownups-close")
                }
            }
            .tint(GrownUpsPalette.teal)
            .alert("Stop sharing with your speech therapist?", isPresented: $showSharingConfirmation) {
                Button("Keep sharing", role: .cancel) {}
                Button("Stop sharing", role: .destructive) {
                    stoppingSharing = true
                    Task {
                        defer { stoppingSharing = false }
                        do {
                            try await onStopSharing()
                            sharingStatus = "Sharing stopped."
                        } catch {
                            sharingStatus = "Sona couldn’t stop sharing. Try again when you’re online."
                        }
                    }
                }
            } message: {
                Text("This immediately deletes your child’s name, age, practice history and homework from the therapist’s dashboard. Sona stays free for you, and your child’s practice history stays on this device.")
            }
        }
        .preferredColorScheme(.light)
    }

    private var playerCard: some View {
        NavigationLink {
            PreviewPlayersView(players: players, activeID: player.id, onSelect: onSwitchPlayer, onAdd: onAddPlayer,
                               onRemove: onRemovePlayer)
        } label: {
            HStack(spacing: 13) {
                if !typeSize.isAccessibilitySize {
                    Image(player.buddy.asset).resizable().scaledToFit().clipShape(Circle()).padding(5)
                        .frame(width: 62, height: 62)
                        .background(.white, in: Circle())
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Active player").font(.caption.weight(.semibold))
                        .foregroundStyle(GrownUpsPalette.mint)
                    Text(player.label)
                        .font(.system(.title2, design: .rounded).bold())
                        .privacySensitive()
                    Text(players.count > 1 ? "Switch or manage players" : "Add or manage players")
                        .font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(LinearGradient(colors: [GrownUpsPalette.ink, GrownUpsPalette.teal],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityIdentifier("grownups-players")
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 20) {
            playerCard
            FamilySettingsGroup(title: "Practice") {
                NavigationLink {
                    ParentProgressView(selectedSound: displayedSound, snapshot: practice?.parentProgress,
                                       onSendProgress: onSendProgress)
                } label: {
                    FamilySettingsRow(title: "Practice this week", symbol: "chart.bar.fill", subtitle: practice.map { summary in
                        let week = summary.parentProgress
                        return "\(week.totalWeek.formatted()) \(week.totalWeek == 1 ? "rep" : "reps") · \(week.daysPracticed) \(week.daysPracticed == 1 ? "day" : "days") practiced"
                    })
                }
                .accessibilityHint("See practice by day and sound.")
                .accessibilityIdentifier("grownups-progress")
                divider
                NavigationLink { soundPage } label: {
                    FamilySettingsRow(title: "Practice sounds", symbol: "waveform", tint: GrownUpsPalette.blue,
                                      subtitle: dailyGoalLine, value: soundValue, locked: !assignedSounds.isEmpty)
                }
                .accessibilityHint(assignedSounds.isEmpty ? "" : "Set by the speech therapist’s homework.")
                .accessibilityIdentifier("grownups-sounds")
                if let count = selectedGameCount {
                    divider
                    Text(count == 0
                         ? "The assigned games aren’t available in this version. Ask your speech therapist to choose a new game."
                         : "\(player.label)’s speech therapist picked \(count) \(count == 1 ? "game" : "games") available here.")
                        .font(.footnote)
                        .foregroundStyle(GrownUpsPalette.muted)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                if let playerSettings {
                    divider
                    NavigationLink { playerSettings() } label: { FamilySettingsRow(title: "Profile and practice", symbol: "slider.horizontal.3", tint: GrownUpsPalette.purple) }
                        .accessibilityIdentifier("grownups-player-settings")
                }
                if let sessionQuickStart {
                    divider
                    NavigationLink { sessionQuickStart() } label: { FamilySettingsRow(title: "Choose a game", symbol: "gamecontroller.fill", tint: GrownUpsPalette.copper) }
                        .accessibilityIdentifier("session-quick-start")
                }
            }

            #if DEBUG || SONA_STUDIO
            if let studio {
                FamilySettingsGroup(title: "Create") {
                    NavigationLink { studio.editor() } label: {
                        FamilySettingsRow(title: "Sona Studio", symbol: "sparkles", tint: GrownUpsPalette.purple,
                                          subtitle: studio.subtitle)
                    }
                    .accessibilityHint("Describe a new game or book, or revise a saved one.")
                    .accessibilityIdentifier("grownups-studio")
                }
            }
            #endif

            if weeklyReport != nil || storefront != nil || parentPremiumRestore != nil {
                FamilySettingsGroup(title: "Family account") {
                    if let storefront {
                        NavigationLink { storefront() } label: { FamilySettingsRow(title: "Sona Premium", symbol: "crown.fill", tint: GrownUpsPalette.copper, subtitle: "Plans, subscriptions and App Store purchases") }
                            .accessibilityIdentifier("grownups-storefront")
                    }
                    if let parentPremiumRestore {
                        if storefront != nil { divider }
                        NavigationLink { parentPremiumRestore() } label: { FamilySettingsRow(title: "Restore website access", symbol: "arrow.clockwise", tint: GrownUpsPalette.blue) }
                            .accessibilityIdentifier("grownups-parent-premium-restore")
                    }
                    if let weeklyReport {
                        if storefront != nil || parentPremiumRestore != nil { divider }
                        NavigationLink { weeklyReport() } label: { FamilySettingsRow(title: "Weekly progress report", symbol: "envelope.fill") }
                            .accessibilityIdentifier("grownups-weekly-report")
                    }
                }
            }

            FamilySettingsGroup(title: "Speech therapist") {
                if let familyUsername {
                    NavigationLink {
                        FamilyChangePasswordView(onChangePassword: onChangePassword)
                    } label: { FamilySettingsRow(title: "Change password", symbol: "key.fill", tint: GrownUpsPalette.purple, subtitle: familyUsername) }
                    .privacySensitive()
                    .accessibilityIdentifier("grownups-change-password")
                } else {
                    Button(action: onFamilyLogin) { FamilySettingsRow(title: "Log in with a therapist invitation", symbol: "person.crop.circle.badge.plus") }
                        .accessibilityIdentifier("grownups-family-login")
                }
                #if DEBUG || SONA_STUDIO
                if let studio, studio.needsLogin, familyUsername != nil {
                    divider
                    Button(action: onFamilyLogin) {
                        FamilySettingsRow(title: "Log in again", symbol: "key.fill", subtitle: "Refresh your family login to see shared Studio activities.")
                    }
                    .accessibilityIdentifier("grownups-studio-login")
                } else if let retry = studio?.retry {
                    divider
                    Button { retry() } label: {
                        FamilySettingsRow(title: "Retry shared activities", symbol: "arrow.clockwise", subtitle: "Sona couldn’t reach your therapist’s shared shelf.", accessory: nil)
                    }
                    .accessibilityIdentifier("grownups-studio-retry")
                }
                #endif
                if sharingProgress {
                    divider
                    Button(role: .destructive) { showSharingConfirmation = true } label: {
                        FamilySettingsRow(title: stoppingSharing ? "Stopping sharing…" : "Stop sharing progress",
                                          symbol: "person.crop.circle.badge.minus", tint: GrownUpsPalette.danger,
                                          accessory: nil, destructive: true)
                    }
                    .disabled(stoppingSharing)
                    .accessibilityIdentifier("grownups-stop-sharing")
                }
            }
            if stoppingSharing { ProgressView("Stopping sharing…").font(.subheadline) }
            if !sharingStatus.isEmpty {
                Text(sharingStatus)
                    .font(.subheadline)
                    .foregroundStyle(GrownUpsPalette.muted)
            }

            FamilySettingsGroup(title: "Help and backup") {
                NavigationLink { NativeFamilyFeedbackView() } label: { FamilySettingsRow(title: "Talk to us", symbol: "bubble.left.and.bubble.right.fill") }
                    .accessibilityIdentifier("grownups-feedback")
                if let movingPhones {
                    divider
                    NavigationLink { movingPhones() } label: { FamilySettingsRow(title: "Move to a new phone", symbol: "iphone", tint: GrownUpsPalette.blue) }
                        .accessibilityIdentifier("grownups-backup")
                }
                divider
                NavigationLink {
                    ScrollView {
                        FamilySettingsGroup(title: "") {
                            demoLink("Fruit Slice", kind: .fruit, symbol: "leaf.fill")
                            divider
                            demoLink("Piano Tiles", kind: .piano, symbol: "music.note")
                        }.familySettingsContent()
                    }
                    .background(GrownUpsPalette.paper.ignoresSafeArea())
                    .navigationTitle("Game previews")
                } label: { FamilySettingsRow(title: "Game previews", symbol: "play.rectangle.fill", tint: GrownUpsPalette.purple) }
                .accessibilityIdentifier("grownups-game-previews")
            }

            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 8) { legalLinks }
                } else {
                    HStack(spacing: 20) { legalLinks }
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(GrownUpsPalette.teal)
            .buttonStyle(SonaPressStyle())
            .frame(maxWidth: .infinity)

            Text(Self.version)
                .font(.footnote).monospacedDigit()
                .foregroundStyle(GrownUpsPalette.muted)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("grownups-version")
        }
        .buttonStyle(FamilySettingsPress())
    }

    /// Which build this phone has, for "is this the test version?".
    private static var version: String {
        let info = Bundle.main.infoDictionary
        let number = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let test = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        return "Sona \(number) (\(build))" + (test ? " · Test version" : "")
    }

    @ViewBuilder private var legalLinks: some View {
        Link(destination: URL(string: "https://app.speaksona.com/privacy")!) {
            Label("Privacy", systemImage: "arrow.up.right").frame(minWidth: 44, minHeight: 44)
        }
        Link(destination: URL(string: "https://app.speaksona.com/terms")!) {
            Label("Terms", systemImage: "arrow.up.right").frame(minWidth: 44, minHeight: 44)
        }
    }

    private func demoLink(_ title: String, kind: NativeSetupDemoKind, symbol: String) -> some View {
        NavigationLink {
            ScrollView { NativeSetupDemoView(kind: kind).padding() }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        } label: { FamilySettingsRow(title: title, symbol: symbol) }
        .buttonStyle(FamilySettingsPress())
    }

    private var assignedSounds: [String] {
        homework?.sounds.map { $0.uppercased() }.filter(Self.sounds.contains) ?? []
    }

    private func soundLabel(_ sound: String) -> String { sound == "THV" ? "TH (voiced)" : sound }

    private var dailyGoalLine: String? {
        if let homework = practice?.parentProgress.homeworkToday { return homework.label }
        guard let goal = practice?.goal, goal.goal > 0 else { return nil }
        let focus = displayedSound.isEmpty ? "Today" : "Today · " + soundLabel(displayedSound)
        return "\(focus) · \(goal.n) of \(goal.goal) reps"
    }

    private var soundValue: String {
        if !assignedSounds.isEmpty { return assignedSounds.map(soundLabel).joined(separator: ", ") }
        if !targetSound.isEmpty { return soundLabel(targetSound) }
        return "Rotate practice sounds"
    }

    private var soundPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !assignedSounds.isEmpty, let homework {
                    Label("Set by the speech therapist’s homework", systemImage: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(GrownUpsPalette.muted)
                    Text(assignedSounds.map(soundLabel).joined(separator: " · "))
                        .font(.headline)
                    if !homework.title.isEmpty {
                        Text(homework.title).privacySensitive()
                    }
                    if !homework.note.isEmpty {
                        Text(homework.note).privacySensitive()
                    }
                } else {
                    soundPicker
                }
                if let playerSettings {
                    Divider()
                    NavigationLink { playerSettings() } label: {
                        FamilySettingsRow(title: "Word position", symbol: "text.alignleft")
                    }
                    .buttonStyle(FamilySettingsPress())
                    .accessibilityHint("Open Profile and practice to see the word position.")
                    .accessibilityIdentifier("grownups-sound-position")
                }
            }
            .padding(16)
            .frame(maxWidth: 540, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .background(GrownUpsPalette.paper.ignoresSafeArea())
        .foregroundStyle(GrownUpsPalette.ink)
        .navigationTitle("Practice sounds")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var divider: some View {
        Rectangle().fill(GrownUpsPalette.line).frame(height: 1)
            .padding(.leading, typeSize.isAccessibilitySize ? 15 : 61)
            .accessibilityHidden(true)
    }

    private var soundPicker: some View {
        Group {
            Text("Choose the sound shown on Home. You can also let Sona rotate through your list.")
                .font(.subheadline)
                .foregroundStyle(GrownUpsPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button { targetSound = "" } label: {
                Label("Rotate practice sounds", systemImage: targetSound.isEmpty ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(targetSound.isEmpty ? .white : GrownUpsPalette.teal)
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(targetSound.isEmpty ? GrownUpsPalette.teal : GrownUpsPalette.mint, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(SonaPressStyle())
            .accessibilityValue(targetSound.isEmpty ? "Selected" : "Not selected")
            .accessibilityAddTraits(targetSound.isEmpty ? .isSelected : [])
            .accessibilityIdentifier("grownups-sound-clear")
            if !focusOptions.isEmpty {
                LazyVGrid(columns: soundColumns, spacing: 9) {
                    ForEach(focusOptions, id: \.self) { sound in soundButton(sound, editing: false) }
                }
            }
            Divider()
            DisclosureGroup {
                Text("Select the sounds Sona can use when rotating practice.")
                    .font(.subheadline)
                    .foregroundStyle(GrownUpsPalette.muted)
                    .padding(.vertical, 8)
                LazyVGrid(columns: soundColumns, spacing: 9) {
                    ForEach(Self.sounds, id: \.self) { sound in soundButton(sound, editing: true) }
                }
            } label: {
                Text("Change practice sounds")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
    }

    private var soundColumns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 166 : 86), spacing: 9)]
    }

    private func soundButton(_ sound: String, editing: Bool) -> some View {
        let selected = editing ? focusOptions.contains(sound) : targetSound == sound
        let label = sound == "THV" ? "TH (v)" : sound
        return Button {
            if editing { onToggleFocus(sound) } else { targetSound = sound }
        } label: {
            HStack(spacing: 6) {
                if editing || selected {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(.system(.headline, design: .rounded).bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(selected ? .white : GrownUpsPalette.ink)
            .padding(.horizontal, 5).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(selected ? GrownUpsPalette.teal : GrownUpsPalette.field, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(selected ? GrownUpsPalette.teal : GrownUpsPalette.line)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityLabel("\(soundLabel(sound)) sound")
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(editing ? "grownups-focus-\(sound)" : "grownups-sound-\(sound)")
    }

}

/// The local parent check for settings.
#if DEBUG || SONA_STUDIO
/// A shelf shortcut has no access to the settings or editor until the same
/// four-number check as the Grown-ups door has been completed.
struct StudioCatalogGate: View {
    let entry: StudioEntry
    @State private var unlocked = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SonaNavigation {
            Group {
                if unlocked {
                    entry.editor()
                } else {
                    GrownUpsCodeCheck { unlocked = true }
                        .background(GrownUpsPalette.paper.ignoresSafeArea())
                        .foregroundStyle(GrownUpsPalette.ink)
                        .navigationTitle("Grown-ups")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            .tint(GrownUpsPalette.teal)
            .onChange(of: phase) { if $0 == .background { unlocked = false } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("studio-customize-close")
                }
            }
        }
    }
}
#endif

struct GrownUpsCodeCheck: View {
    let onUnlock: () -> Void

    @FocusState private var answerFocused: Bool
    @State private var digits = (0..<4).map { _ in Int.random(in: 0...9) }
    @State private var answer = ""
    @State private var showError = false

    private let numberWords = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]

    var body: some View {
        ScrollView {
            adultCheck.familySettingsContent()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { unlockFooter }
    }

    private var adultCheck: some View {
        VStack(alignment: .leading, spacing: 24) {
            introduction

            VStack(alignment: .leading, spacing: 16) {
                Text(digits.map { numberWords[$0] }.joined(separator: " · "))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Number words: " + digits.map { numberWords[$0] }.joined(separator: ", "))
                    .accessibilityIdentifier("grownups-challenge")

                VStack(alignment: .leading, spacing: 8) {
                    Text("Four numbers")
                        .font(.subheadline.weight(.semibold))
                    TextField("Enter numbers", text: $answer)
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .keyboardType(.numberPad)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($answerFocused)
                        .familySettingsField(focused: answerFocused, invalid: showError)
                        .onSubmit { if answer.count == 4 { unlock() } }
                        .accessibilityLabel("Four numbers")
                        .accessibilityHint("Enter the digits for the four number words above")
                        .accessibilityIdentifier("grownups-answer")
                        .onChange(of: answer) { newValue in
                            let clean = String(newValue.filter { "0123456789".contains($0) }.prefix(4))
                            if answer != clean { answer = clean }
                            if !newValue.isEmpty { showError = false }
                        }
                }

                if showError {
                    Text("Those don’t match yet. Read the words and try again.")
                        .font(.subheadline)
                        .foregroundStyle(Color(red: 0.65, green: 0.20, blue: 0.18))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("grownups-error")
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 25))
            .overlay {
                RoundedRectangle(cornerRadius: 25)
                    .strokeBorder(GrownUpsPalette.line, lineWidth: 1)
            }
        }
    }

    private var unlockFooter: some View {
        Button(action: unlock) {
            Label("Unlock", systemImage: "lock.open.fill")
        }
        .buttonStyle(FamilySettingsButton())
        .disabled(answer.count != 4)
        .accessibilityIdentifier("grownups-unlock")
        .frame(maxWidth: 538)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(GrownUpsPalette.paper)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Grown-ups only", systemImage: "lock.fill")
                .font(.system(.title2, design: .rounded).bold())
                .foregroundStyle(GrownUpsPalette.teal)
                .accessibilityAddTraits(.isHeader)
            Text("Read the words, then enter the four numbers in order.")
                .font(.body)
                .foregroundStyle(GrownUpsPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func unlock() {
        guard answer == digits.map(String.init).joined() else {
            answer = ""
            showError = true
            return
        }
        answerFocused = false
        answer = ""
        onUnlock()
    }
}
