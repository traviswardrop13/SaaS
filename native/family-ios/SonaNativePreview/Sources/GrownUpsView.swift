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
                        settings
                            .padding(.vertical, 20)
                            .padding(.horizontal, 16)
                            .frame(maxWidth: 540, alignment: .leading)
                            .frame(maxWidth: .infinity, alignment: .top)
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
                Text("Their dashboard forgets your child right away: name, age, practice history and homework are deleted, not hidden. Sona stays free for you, and your child's practice history stays on this device.")
            }
        }
        .preferredColorScheme(.light)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 22) {
            NavigationLink {
                PreviewPlayersView(players: players, activeID: player.id, onSelect: onSwitchPlayer, onAdd: onAddPlayer,
                                   onRemove: onRemovePlayer)
            } label: {
                HStack(spacing: 14) {
                    Image(player.buddy.asset).resizable().scaledToFit().padding(5)
                        .frame(width: 60, height: 60)
                        .background(GrownUpsPalette.butter, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.label)
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .foregroundStyle(GrownUpsPalette.ink)
                            .privacySensitive()
                        Text(players.count > 1 ? "Switch or manage children" : "Manage children")
                            .font(.subheadline)
                            .foregroundStyle(GrownUpsPalette.muted)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(GrownUpsPalette.muted).accessibilityHidden(true)
                }
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("grownups-players")

            #if DEBUG || SONA_STUDIO
            if let studio {
                NavigationLink { studio.editor() } label: {
                    HStack(spacing: 12) {
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "sparkles")
                                .font(.title2.bold())
                                .foregroundStyle(GrownUpsPalette.ink)
                                .frame(width: 46, height: 46)
                                .background(GrownUpsPalette.butter, in: Circle())
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Sona Studio")
                                .font(.system(.title3, design: .rounded).bold())
                            Text(studio.subtitle)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(16)
                    .foregroundStyle(.white)
                    .background(GrownUpsPalette.ink, in: RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Describe a new game or book, or revise a saved one.")
                .accessibilityIdentifier("grownups-studio")
            }
            #endif

            group("Practice") {
                NavigationLink {
                    ParentProgressView(selectedSound: displayedSound, snapshot: practice?.parentProgress,
                                       onSendProgress: onSendProgress)
                } label: {
                    row("Practice this week", subtitle: practice.map { summary in
                        let week = summary.parentProgress
                        return "\(week.thisWeek.formatted()) \(week.thisWeek == 1 ? "try" : "tries") · \(week.daysPracticed) \(week.daysPracticed == 1 ? "day" : "days") practiced"
                    })
                }
                .accessibilityHint("See practice by day and sound.")
                .accessibilityIdentifier("grownups-progress")
                divider
                NavigationLink { soundPage } label: {
                    row("Practice sounds", value: soundValue, locked: !assignedSounds.isEmpty)
                }
                .accessibilityHint(assignedSounds.isEmpty ? "" : "Set by the speech therapist’s homework.")
                .accessibilityIdentifier("grownups-sounds")
                if let count = selectedGameCount {
                    divider
                    Text(count == 0
                         ? "The assigned games aren’t available in this version. Ask your speech therapist to choose a new game."
                         : "\(player.label)’s speech therapist picked \(count) \(count == 1 ? "game" : "games") available here.")
                        .font(.footnote)
                        .foregroundStyle(SonaPalette.muted)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                if let playerSettings {
                    divider
                    NavigationLink { playerSettings() } label: { row("Profile and practice") }
                        .accessibilityIdentifier("grownups-player-settings")
                }
                if let sessionQuickStart {
                    divider
                    NavigationLink { sessionQuickStart() } label: { row("Choose a game") }
                        .accessibilityIdentifier("session-quick-start")
                }
            }

            if weeklyReport != nil || storefront != nil || parentPremiumRestore != nil {
                group("Family account") {
                    if let storefront {
                        NavigationLink { storefront() } label: { row("Sona Premium", subtitle: "Plans, subscriptions and App Store purchases") }
                            .accessibilityIdentifier("grownups-storefront")
                    }
                    if let parentPremiumRestore {
                        if storefront != nil { divider }
                        NavigationLink { parentPremiumRestore() } label: { row("Restore website lifetime access") }
                            .accessibilityIdentifier("grownups-parent-premium-restore")
                    }
                    if let weeklyReport {
                        if storefront != nil || parentPremiumRestore != nil { divider }
                        NavigationLink { weeklyReport() } label: { row("Weekly progress report") }
                            .accessibilityIdentifier("grownups-weekly-report")
                    }
                }
            }

            group("Speech therapist") {
                if let familyUsername {
                    NavigationLink {
                        FamilyChangePasswordView(onChangePassword: onChangePassword)
                    } label: { row("Change password", value: familyUsername) }
                    .privacySensitive()
                    .accessibilityIdentifier("grownups-change-password")
                } else {
                    Button(action: onFamilyLogin) { row("Log in with a therapist invitation") }
                        .accessibilityIdentifier("grownups-family-login")
                }
                #if DEBUG || SONA_STUDIO
                if let studio, studio.needsLogin, familyUsername != nil {
                    divider
                    Button(action: onFamilyLogin) {
                        row("Log in again", subtitle: "Refresh your family login to see shared Studio activities.")
                    }
                    .accessibilityIdentifier("grownups-studio-login")
                } else if let retry = studio?.retry {
                    divider
                    Button { retry() } label: {
                        row("Retry shared activities", subtitle: "Sona couldn’t reach your therapist’s shared shelf.")
                    }
                    .accessibilityIdentifier("grownups-studio-retry")
                }
                #endif
                if sharingProgress {
                    divider
                    Button(role: .destructive) { showSharingConfirmation = true } label: {
                        row("Stop sharing with your speech therapist", accessory: nil, tint: GrownUpsPalette.danger)
                    }
                    .disabled(stoppingSharing)
                    .accessibilityIdentifier("grownups-stop-sharing")
                }
            }
            if stoppingSharing { ProgressView() }
            if !sharingStatus.isEmpty {
                Text(sharingStatus)
                    .font(.subheadline)
                    .foregroundStyle(GrownUpsPalette.muted)
            }

            group("Help and backup") {
                NavigationLink { NativeFamilyFeedbackView() } label: { row("Talk to us") }
                    .accessibilityIdentifier("grownups-feedback")
                if let movingPhones {
                    divider
                    NavigationLink { movingPhones() } label: { row("Move to a new phone") }
                        .accessibilityIdentifier("grownups-backup")
                }
                divider
                NavigationLink {
                    List {
                        demoLink("Fruit Slice", kind: .fruit)
                        demoLink("Piano Tiles", kind: .piano)
                    }
                    .navigationTitle("Game previews")
                } label: { row("Game previews") }
                .accessibilityIdentifier("grownups-game-previews")
            }

            HStack(spacing: 24) {
                Link(destination: URL(string: "https://app.speaksona.com/privacy")!) { Text("Privacy").frame(minWidth: 44, minHeight: 44) }
                Link(destination: URL(string: "https://app.speaksona.com/terms")!) { Text("Terms").frame(minWidth: 44, minHeight: 44) }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
            .frame(maxWidth: .infinity)
        }
    }

    private func demoLink(_ title: String, kind: NativeSetupDemoKind) -> some View {
        NavigationLink {
            ScrollView { NativeSetupDemoView(kind: kind).padding() }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        } label: { Text(title) }
    }

    private var assignedSounds: [String] {
        homework?.sounds.map { $0.uppercased() }.filter(Self.sounds.contains) ?? []
    }

    private func soundLabel(_ sound: String) -> String { sound == "THV" ? "TH (voiced)" : sound }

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
                        row("Word position")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Open Profile and practice to see the word position.")
                    .accessibilityIdentifier("grownups-sound-position")
                }
            }
            .padding(22)
            .frame(maxWidth: 540, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(GrownUpsPalette.paper.ignoresSafeArea())
        .foregroundStyle(GrownUpsPalette.ink)
        .navigationTitle("Practice sounds")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var divider: some View {
        Rectangle().fill(GrownUpsPalette.line).frame(height: 1).padding(.leading, 16)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(GrownUpsPalette.ink)
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(GrownUpsPalette.line, lineWidth: 1) }
        }
    }

    private func row(_ title: String, subtitle: String? = nil, value: String? = nil, locked: Bool = false,
                     accessory: String? = "chevron.right", tint: Color = GrownUpsPalette.ink) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(tint)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                }
                if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        if locked { Image(systemName: "lock.fill").accessibilityHidden(true) }
                        Text(value)
                    }
                    .font(.subheadline)
                    .foregroundStyle(GrownUpsPalette.muted)
                }
            }
            Spacer(minLength: 0)
            if let accessory {
                Image(systemName: accessory).font(.footnote.weight(.semibold))
                    .foregroundStyle(GrownUpsPalette.muted).accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var soundPicker: some View {
        Group {
            Text("Pick a sound for Home, or let Sona rotate through the practice sounds.")
                .font(.subheadline)
                .foregroundStyle(GrownUpsPalette.muted)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 160 : 82), spacing: 10)], spacing: 10) {
                ForEach(focusOptions, id: \.self) { sound in soundButton(sound) }
            }

            Button {
                targetSound = ""
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: targetSound.isEmpty ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(GrownUpsPalette.teal)
                    Text("Rotate practice sounds")
                        .font(.body.weight(.medium))
                        .foregroundStyle(GrownUpsPalette.ink)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(targetSound.isEmpty ? "Selected" : "Not selected")
            .accessibilityIdentifier("grownups-sound-clear")

            DisclosureGroup("Change practice sounds") {
                let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 160 : 88), spacing: 10)]
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Self.sounds, id: \.self) { sound in
                        Button {
                            onToggleFocus(sound)
                        } label: {
                            Label(sound == "THV" ? "TH (v)" : sound,
                                  systemImage: focusOptions.contains(sound) ? "checkmark.circle.fill" : "circle")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 10)
            }
        }
    }

    private func soundButton(_ sound: String) -> some View {
        let selected = targetSound == sound
        let label = sound == "THV" ? "TH (v)" : sound
        return Button {
            targetSound = sound
        } label: {
            VStack(spacing: 7) {
                Text(label)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
            }
            .foregroundStyle(selected ? .white : GrownUpsPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 78)
            .padding(.vertical, 6)
            .background(selected ? GrownUpsPalette.teal : GrownUpsPalette.paper, in: RoundedRectangle(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(selected ? GrownUpsPalette.teal : GrownUpsPalette.line, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) sound")
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("grownups-sound-\(sound)")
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
            adultCheck
                .padding(24)
                .frame(maxWidth: 540, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { unlockFooter }
    }

    private var adultCheck: some View {
        VStack(alignment: .leading, spacing: 24) {
            introduction

            VStack(alignment: .leading, spacing: 18) {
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
                        .padding(16)
                        .background(GrownUpsPalette.paper, in: RoundedRectangle(cornerRadius: 15))
                        .overlay {
                            RoundedRectangle(cornerRadius: 15)
                                .strokeBorder(showError ? Color.red : GrownUpsPalette.line, lineWidth: 1.5)
                        }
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
            .padding(22)
            .background(.white, in: RoundedRectangle(cornerRadius: 25))
            .overlay {
                RoundedRectangle(cornerRadius: 25)
                    .strokeBorder(GrownUpsPalette.line, lineWidth: 1)
            }
        }
    }

    private var unlockFooter: some View {
        Button(action: unlock) {
            HStack {
                Text("Unlock")
                Spacer()
                Image(systemName: "arrow.right").accessibilityHidden(true)
            }
            .font(.body.weight(.bold))
            .padding(17)
            .foregroundStyle(.white)
            .background(GrownUpsPalette.teal, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(answer.count != 4)
        .opacity(answer.count == 4 ? 1 : 0.55)
        .accessibilityIdentifier("grownups-unlock")
        .frame(maxWidth: 492)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(GrownUpsPalette.paper)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "lock.open")
                .font(.title2.weight(.medium))
                .foregroundStyle(GrownUpsPalette.teal)
                .frame(width: 54, height: 54)
                .background(GrownUpsPalette.mint, in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
            Text("JUST FOR GROWN-UPS")
                .font(.caption.weight(.bold))
                .tracking(1.1)
                .foregroundStyle(GrownUpsPalette.muted)
            Text("A little check first.")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text("Read the words, then type those four numbers in order.")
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

private enum GrownUpsPalette {
    static let paper = Color(red: 1.0, green: 0.961, blue: 0.914)
    static let ink = Color(red: 0.153, green: 0.137, blue: 0.216)
    static let muted = Color(red: 0.40, green: 0.36, blue: 0.46)
    static let teal = Color(red: 0.067, green: 0.498, blue: 0.518)
    static let mint = Color(red: 0.87, green: 0.94, blue: 0.89)
    static let line = Color(red: 0.88, green: 0.85, blue: 0.81)
    static let butter = Color(red: 1, green: 0.88, blue: 0.56)
    static let danger = Color(red: 0.65, green: 0.20, blue: 0.18)
}
