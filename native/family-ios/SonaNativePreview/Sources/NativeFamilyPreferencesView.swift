import SwiftUI
import Speech
import SonaFamilyRules
import SonaFamilyMigration

private struct NativeFamilyPreferences: Decodable {
    struct Position: Decodable { let value: String; let enabled: Bool }
    let name, age, position, start: String
    let assignmentPosition: String?
    let sound: Bool
    let interests: [String]
    let positions: [Position]
}

struct NativeFamilyPreferencesView: View {
    @ObservedObject var records: NativeFamilyState
    @Environment(\.scenePhase) private var scenePhase
    @State private var wordCheckHelp = ""
    @State private var preferences: NativeFamilyPreferences?
    @State private var name = ""
    @State private var age = ""
    @State private var position = "i"
    @State private var start = ""
    @State private var interests: Set<String> = []
    @State private var message = ""
    @State private var messageAction: NativeFamilyRules.Operation?
    @State private var working = false
    @State private var loadedOwner: NativeFamilyChildID?
    @State private var resetOwner: NativeFamilyChildID?
    @FocusState private var focusedField: ProfileField?
    private enum ProfileField { case name, age }

    private let labels = ["i": "Beginning of word", "m": "Middle of word", "f": "End of word",
                          "v": "Vocalic R (er, ar, or…)", "b": "Blends (tr, st, bl…)", "mix": "Mixed (all positions)"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let preferences, loadedOwner == records.activeID {
                    profile
                    practice(preferences)
                    audio(preferences)
                    FamilySettingsGroup(title: "") {
                        Button(role: .destructive) { resetOwner = loadedOwner } label: {
                            FamilySettingsRow(title: "Reset progress", symbol: "arrow.counterclockwise",
                                              tint: GrownUpsPalette.danger, accessory: nil, destructive: true)
                        }
                        .buttonStyle(FamilySettingsPress())
                        .disabled(working)
                        .accessibilityIdentifier("family-preferences-reset")
                        status(for: .resetProgress)
                    }
                } else if message.isEmpty {
                    ProgressView("Opening settings")
                } else {
                    Text(message).font(.footnote)
                    Button("Try again") { Task { await load() } }.buttonStyle(FamilySettingsButton())
                }
            }
            .familySettingsContent()
        }
        .background(GrownUpsPalette.paper.ignoresSafeArea())
        .foregroundStyle(GrownUpsPalette.ink)
        .tint(GrownUpsPalette.teal)
        .disabled(working)
        .navigationTitle("Profile and practice")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if preferences != nil, loadedOwner == records.activeID {
                    Button {
                        focusedField = nil
                        perform(.savePreferences)
                    } label: {
                        if working && messageAction == .savePreferences { ProgressView("Saving") }
                        else { Text("Save").font(.body.bold()).frame(minWidth: 44, minHeight: 44) }
                    }
                    .disabled(working || !validAge || !hasChanges)
                    .accessibilityIdentifier("family-settings-save")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                if focusedField == .age {
                    Spacer()
                    Button("Done") { focusedField = nil }
                }
            }
        }
        .onChange(of: hasChanges) { changed in
            if changed, messageAction == .savePreferences { message = "" }
        }
        .onAppear { refreshWordCheckHelp() }
        .onChange(of: scenePhase) { if $0 == .active { refreshWordCheckHelp() } }
        .task(id: records.activeID) { await load() }
        .alert("Reset practice steps?", isPresented: Binding(
            get: { resetOwner != nil }, set: { if !$0 { resetOwner = nil } }
        ), presenting: resetOwner) { owner in
            Button("Cancel", role: .cancel) {}
            Button("Reset progress", role: .destructive) { Task { await save(.resetProgress, owner: owner) } }
        } message: { _ in Text("Your buddies and stickers stay. This cannot be undone.") }
    }

    private var profile: some View {
        FamilySettingsGroup(title: "About your child") {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("First name or nickname").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                    TextField("Name", text: $name)
                        .textContentType(.givenName).privacySensitive()
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next).onSubmit { focusedField = .age }
                        .familySettingsField(focused: focusedField == .name)
                        .accessibilityLabel("First name or nickname")
                        .accessibilityIdentifier("family-preferences-name")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Age (optional)").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                    TextField("2–14", text: $age)
                        .keyboardType(.numberPad).privacySensitive()
                        .focused($focusedField, equals: .age)
                        .familySettingsField(focused: focusedField == .age, invalid: !validAge)
                        .accessibilityLabel("Age (optional)")
                        .accessibilityIdentifier("family-preferences-age")
                    if !validAge {
                        Text("Enter an age from 2 to 14, or leave it blank.")
                            .font(.footnote).foregroundStyle(GrownUpsPalette.danger)
                            .accessibilityIdentifier("family-preferences-age-error")
                    }
                }
                Divider()
                DisclosureGroup {
                    ForEach(NativeSetupDraft.interestIDs, id: \.self) { id in
                        Toggle(NativeSetupDraft.interestLabel(id), isOn: Binding(
                            get: { interests.contains(id) },
                            set: { selected in
                                if selected { interests.insert(id) } else { interests.remove(id) }
                            }
                        ))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("family-interest-" + id)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Interests").font(.body.weight(.semibold))
                        let visible = NativeSetupDraft.interestIDs.filter(interests.contains)
                        Text(visible.isEmpty ? "Choose interests" :
                            visible.map(NativeSetupDraft.interestLabel).joined(separator: ", "))
                            .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(minHeight: 44)
                }
            }.padding(16)
            status(for: .savePreferences)
        }
    }

    private func practice(_ preferences: NativeFamilyPreferences) -> some View {
        FamilySettingsGroup(title: "Practice") {
            if let assignment = preferences.assignmentPosition {
                FamilySettingsRow(title: "Word position", symbol: "text.alignleft",
                                  subtitle: "Set by the speech therapist’s homework.",
                                  value: labels[assignment] ?? assignment, locked: true, accessory: nil)
            } else {
                Menu {
                    Picker("Word position", selection: $position) {
                        ForEach(preferences.positions.filter { $0.enabled || $0.value == position }, id: \.value) { option in
                            Text(labels[option.value] ?? option.value).tag(option.value)
                        }
                    }
                } label: {
                    FamilySettingsRow(title: "Word position", symbol: "text.alignleft", value: labels[position] ?? position,
                                      accessory: "chevron.up.chevron.down")
                }
                .accessibilityIdentifier("family-preferences-position")
                Divider().padding(.leading, 16)
                Menu {
                    Picker("Start each day with", selection: $start) {
                        ForEach(Self.starts, id: \.key) { option in
                            Text(option.label).tag(option.key)
                        }
                    }
                } label: {
                    FamilySettingsRow(title: "Start each day with", symbol: "sun.max.fill", tint: GrownUpsPalette.copper,
                                      value: Self.starts.first { $0.key == start }?.label ?? start,
                                      accessory: "chevron.up.chevron.down")
                }
                .accessibilityIdentifier("family-preferences-start")
            }
        }
    }

    private static let starts: [(key: String, label: String)] = [
        ("", "The sound"), ("syllable", "Syllables"), ("word", "Words"), ("sentence", "Sentences")
    ]

    private func audio(_ preferences: NativeFamilyPreferences) -> some View {
        FamilySettingsGroup(title: "Audio") {
            if !preferences.sound {
                Button { perform(.turnSoundOn) } label: {
                    FamilySettingsRow(title: "Turn sound on", symbol: "speaker.wave.2.fill", accessory: nil)
                }
                .buttonStyle(FamilySettingsPress())
            } else {
                FamilySettingsRow(title: "Sound", symbol: "speaker.wave.2.fill", value: "On", accessory: nil)
            }
            status(for: .turnSoundOn)
            Divider().padding(.leading, 16)
            DisclosureGroup {
                Text(wordCheckHelp)
                    .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 15)
            } label: {
                Text("Speech Recognition")
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 50)
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func status(for action: NativeFamilyRules.Operation) -> some View {
        if !message.isEmpty && messageAction == action {
            Text(message).font(.subheadline.weight(.medium)).padding(.horizontal, 16).padding(.bottom, 12).accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("family-preferences-status")
        }
    }

    private var validAge: Bool { NativeSetupDraft.isValidAge(age) }
    private var hasChanges: Bool {
        guard let preferences else { return false }
        return name != preferences.name || age != preferences.age
            || position != preferences.position || start != preferences.start
            || interests != Set(preferences.interests)
    }

    private func refreshWordCheckHelp() {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .denied:
            wordCheckHelp = "Speech Recognition is off for Sona. To turn it on, open Settings on this device, then Privacy & Security, then Speech Recognition."
        case .restricted:
            wordCheckHelp = "This device restricts Speech Recognition. A parent or the person who manages this device can check its restrictions."
        case .notDetermined:
            wordCheckHelp = "When a grown-up allows the microphone for a word check, Sona can ask to use this device’s Speech Recognition."
        case .authorized:
            let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
            if recognizer?.supportsOnDeviceRecognition == true && recognizer?.isAvailable == true {
                wordCheckHelp = "Speech Recognition is on for Sona. If a word check was interrupted, reopen the book or game to try again."
            } else {
                wordCheckHelp = "Speech Recognition is on, but this device’s English word checker is unavailable. You can keep reading without it."
            }
        @unknown default:
            wordCheckHelp = "You can check Sona’s Speech Recognition permission in this device’s Privacy & Security settings."
        }
    }

    private func load() async {
        guard let owner = records.activeID else { return }
        message = ""
        messageAction = nil
        resetOwner = nil
        preferences = nil
        loadedOwner = nil
        do {
            let value: NativeFamilyPreferences = try await records.read(.preferences)
            guard !Task.isCancelled, records.activeID == owner else { return }
            loadedOwner = owner
            display(value)
        } catch {
            if !Task.isCancelled && records.activeID == owner { message = "Sona couldn’t open these settings." }
        }
    }

    private func perform(_ action: NativeFamilyRules.Operation) {
        guard let owner = loadedOwner else { return }
        Task { await save(action, owner: owner) }
    }

    private func save(_ action: NativeFamilyRules.Operation, owner: NativeFamilyChildID) async {
        guard !working, loadedOwner == owner, records.activeID == owner else { return }
        working = true
        messageAction = action
        message = ""
        defer { working = false }
        do {
            var input = NativeRuleFields(pos: position, name: name, age: age, start: start)
            if action == .savePreferences, let preferences, interests != Set(preferences.interests) {
                // Keep previously saved themes that are no longer offered.
                let retained = preferences.interests.filter { !NativeSetupDraft.interestIDs.contains($0) }
                input.interests = retained + NativeSetupDraft.interestIDs.filter(interests.contains)
            }
            let result: NativeFamilyPreferences = try await records.write(action, input: input, owner: owner)
            guard owner == records.activeID else { return }
            if action == .turnSoundOn || action == .resetProgress { preferences = result }
            else { display(result) }
            switch action {
            case .resetProgress: message = "Progress reset."
            case .turnSoundOn: message = ""
            default: message = "Saved."
            }
        } catch {
            if owner == records.activeID { message = "Sona couldn’t save your changes. Try again." }
        }
    }

    private func display(_ value: NativeFamilyPreferences) {
        preferences = value
        name = value.name
        age = value.age
        position = value.position
        start = value.start
        interests = Set(value.interests)
    }
}
