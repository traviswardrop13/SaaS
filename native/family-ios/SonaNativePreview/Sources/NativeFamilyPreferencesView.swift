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
        Form {
            if let preferences, loadedOwner == records.activeID {
                Section("About your child") {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("First name or nickname").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                        TextField("Name", text: $name)
                            .textContentType(.givenName).privacySensitive()
                            .focused($focusedField, equals: .name)
                            .submitLabel(.next).onSubmit { focusedField = .age }
                            .accessibilityLabel("First name or nickname")
                            .accessibilityIdentifier("family-preferences-name")
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Age (optional)").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                        TextField("2–14", text: $age)
                            .keyboardType(.numberPad).privacySensitive()
                            .focused($focusedField, equals: .age)
                            .accessibilityLabel("Age (optional)")
                            .accessibilityIdentifier("family-preferences-age")
                        if !validAge {
                            Text("Enter an age from 2 to 14, or leave it blank.")
                                .font(.footnote).foregroundStyle(.red)
                                .accessibilityIdentifier("family-preferences-age-error")
                        }
                    }
                    DisclosureGroup("Interests") {
                        ForEach(NativeSetupDraft.interestIDs, id: \.self) { id in
                            Toggle(id.capitalized, isOn: Binding(
                                get: { interests.contains(id) },
                                set: { selected in
                                    if selected { interests.insert(id) } else { interests.remove(id) }
                                }
                            ))
                            .accessibilityIdentifier("family-interest-" + id)
                        }
                    }
                    status(for: .savePreferences)
                }
                Section("Practice") {
                    if let assignment = preferences.assignmentPosition {
                        LabeledPracticeSetting(title: "Word position", value: labels[assignment] ?? assignment)
                        Text("Set by the speech therapist’s homework.").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Picker("Word position", selection: $position) {
                            ForEach(preferences.positions.filter { $0.enabled || $0.value == position }, id: \.value) { option in
                                Text(labels[option.value] ?? option.value).tag(option.value)
                            }
                        }
                        Picker("Each day’s practice starts with", selection: $start) {
                            Text("The sound").tag("")
                            Text("Syllables").tag("syllable")
                            Text("Words").tag("word")
                            Text("Sentences").tag("sentence")
                        }
                    }
                }
                Section("Audio") {
                    if !preferences.sound {
                        Button("Turn sound on") { perform(.turnSoundOn) }
                    }
                    status(for: .turnSoundOn)
                    DisclosureGroup("Speech Recognition") {
                        Text(wordCheckHelp).font(.subheadline)
                    }
                }
                Section {
                    Button("Reset progress", role: .destructive) { resetOwner = loadedOwner }
                        .disabled(working)
                    status(for: .resetProgress)
                }
            } else if message.isEmpty { ProgressView("Opening settings") }
            else {
                Text(message).font(.footnote)
                Button("Try again") { Task { await load() } }
            }
        }
        .disabled(working)
        .navigationTitle("Profile and practice")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if preferences != nil, loadedOwner == records.activeID {
                    Button("Save") {
                        focusedField = nil
                        perform(.savePreferences)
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
        .alert("Reset practice steps and coins?", isPresented: Binding(
            get: { resetOwner != nil }, set: { if !$0 { resetOwner = nil } }
        ), presenting: resetOwner) { owner in
            Button("Cancel", role: .cancel) {}
            Button("Reset progress", role: .destructive) { Task { await save(.resetProgress, owner: owner) } }
        } message: { _ in Text("Trophies, buddies and stickers stay. This cannot be undone.") }
    }

    @ViewBuilder private func status(for action: NativeFamilyRules.Operation) -> some View {
        if !message.isEmpty && messageAction == action {
            Text(message).font(.footnote).accessibilityAddTraits(.updatesFrequently)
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
                input.interests = NativeSetupDraft.interestIDs.filter(interests.contains)
            }
            let result: NativeFamilyPreferences = try await records.write(action, input: input, owner: owner)
            guard owner == records.activeID else { return }
            if action == .turnSoundOn || action == .resetProgress { preferences = result }
            else { display(result) }
            switch action {
            case .resetProgress: message = "Progress reset."
            case .turnSoundOn: message = "Sound is on."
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

private struct LabeledPracticeSetting: View {
    let title: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(value).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
