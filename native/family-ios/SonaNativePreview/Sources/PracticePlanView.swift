import Speech
import SwiftUI
import SonaFamilyMigration
import SonaFamilyRules

/// What the rules make of a grown-up's note, before and after saving. Every
/// word in it is one Sona already knows how to say and listen for.
struct PracticePlan: Decodable, Equatable {
    struct Choice: Decodable, Equatable, Identifiable {
        let word, emoji: String
        var id: String { word }
    }
    struct Place: Decodable, Equatable, Identifiable { let id, label: String }
    let found, homework: Bool
    var sound, soundLabel, pos, phrase: String?
    var moved: Bool?
    var words, missing, others: [String]?
    var choices: [Choice]?
    var places: [Place]?
    static let mostWords = 8
}

/// A whole word is checked by the iPhone's own speech recognizer, on the phone.
/// Before a family has been asked for it, a word may still be asked: the
/// charge-up asks for permission itself.
enum PracticeWordCheck {
    static var canAsk: Bool {
        #if DEBUG
        // A pretend iPhone has no recognizer, and the review picture is of a word.
        if ProcessInfo.processInfo.arguments.contains("--picture") { return true }
        #endif
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized, .notDetermined:
            return SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition == true
        default: return false
        }
    }
}

/// Asks Sona's server to read the note with AI. It answers only with a sound,
/// a place and words, and the rules check all three again. No answer, for any
/// reason, means the phone reads the note itself.
struct PracticePlanReader {
    struct Answer: Decodable { let ok: Bool; let sound, pos: String; let words: [String] }
    private static let page = URL(string: "https://app.speaksona.com/api/family/plan")!

    static func read(_ note: String) async -> Answer? {
        var request = URLRequest(url: page)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://app.speaksona.com", forHTTPHeaderField: "Origin")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["note": note])
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              let response = response as? HTTPURLResponse, response.statusCode == 200,
              response.url?.scheme == "https", response.url?.host == page.host, data.count < 8_192,
              let answer = try? JSONDecoder().decode(Answer.self, from: data), answer.ok else { return nil }
        return answer
    }
}

/// A grown-up types what their child is working on, checks the plan, and the
/// games ask for it. Behind the grown-ups check, inside Settings.
struct PracticePlanView: View {
    @ObservedObject var records: NativeFamilyState
    var reader: (String) async -> PracticePlanReader.Answer? = PracticePlanReader.read
    /// Review pictures only: a note already typed and read on the phone.
    var example: String?

    /// A grown-up said yes to sending what they type to the AI.
    @AppStorage("sona.native.plan.ai") private var aiAllowed = false
    @State private var note = ""
    @State private var plan: PracticePlan?
    @State private var picked: [String] = []
    @State private var saved = false
    @State private var working = false
    @State private var message = ""
    @State private var askingAI = false
    @State private var owner: NativeFamilyChildID?
    @State private var canAskWords = true
    @FocusState private var typing: Bool

    private var trimmed: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if plan?.homework == true {
                    FamilySettingsGroup(title: "") {
                        FamilySettingsRow(title: "Set by the speech therapist’s homework", symbol: "lock.fill",
                                          subtitle: "Your own plan can start when the homework ends.", accessory: nil)
                    }
                } else {
                    writing
                    if let plan, plan.found { result(plan) }
                }
                if !message.isEmpty {
                    Text(message).font(.subheadline.weight(.medium)).padding(.horizontal, 5)
                        .accessibilityAddTraits(.updatesFrequently)
                        .accessibilityIdentifier("practice-plan-status")
                }
            }
            .familySettingsContent()
        }
        .background(GrownUpsPalette.paper.ignoresSafeArea())
        .foregroundStyle(GrownUpsPalette.ink)
        .tint(GrownUpsPalette.teal)
        .disabled(working)
        .navigationTitle("Practice plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if typing { Spacer(); Button("Done") { typing = false } }
            }
        }
        .task(id: records.activeID) { await load() }
        .alert("Let AI read your note?", isPresented: $askingAI) {
            Button("Use AI") { aiAllowed = true; make(online: true) }
            Button("Read it on this phone", role: .cancel) { make(online: false) }
        } message: {
            Text("Sona sends what you typed to Anthropic, the company that makes Claude, to understand it. Your child’s name is taken out first. Nothing your child says is ever sent.")
        }
    }

    private var writing: some View {
        FamilySettingsGroup(title: "What is your child working on?") {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $note)
                        .focused($typing)
                        .frame(minHeight: 96)
                        .accessibilityLabel("What is your child working on?")
                        .accessibilityIdentifier("practice-plan-note")
                    if note.isEmpty {
                        Text("She’s working on R at the end of words, like car and star.")
                            .foregroundStyle(GrownUpsPalette.muted)
                            .padding(.top, 8).padding(.leading, 5)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .padding(8)
                .overlay {
                    RoundedRectangle(cornerRadius: 13)
                        .strokeBorder(typing ? GrownUpsPalette.teal : GrownUpsPalette.line, lineWidth: typing ? 2 : 1)
                        .allowsHitTesting(false)
                }
                Text("Rather talk? Tap the microphone on your keyboard.")
                    .font(.footnote).foregroundStyle(GrownUpsPalette.muted)
                Button {
                    typing = false
                    if aiAllowed { make(online: true) } else { askingAI = true }
                } label: {
                    if working { ProgressView("Reading your note") } else { Text("Make a plan") }
                }
                .buttonStyle(FamilySettingsButton(secondary: plan?.found == true))
                .disabled(trimmed.isEmpty)
                .accessibilityIdentifier("practice-plan-make")
            }
            .padding(16)
        }
        .onChange(of: note) { if $0.count > 600 { note = String($0.prefix(600)) } }
    }

    private func result(_ plan: PracticePlan) -> some View {
        FamilySettingsGroup(title: saved ? "Your plan" : "Does this look right?") {
            VStack(alignment: .leading, spacing: 14) {
                Text(plan.phrase ?? "").font(.system(.title3, design: .rounded).bold())
                    .accessibilityIdentifier("practice-plan-focus")
                ForEach(remarks(plan), id: \.self) { remark in
                    Text(remark).font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                }
                if let places = plan.places, places.count > 1 {
                    Menu {
                        Picker("Where in the word", selection: Binding(get: { plan.pos ?? "i" }, set: { move(to: $0) })) {
                            ForEach(places) { Text($0.label).tag($0.id) }
                        }
                    } label: {
                        HStack {
                            Text(places.first { $0.id == plan.pos }?.label ?? "").font(.body.weight(.semibold))
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.up.chevron.down").font(.footnote.bold())
                        }
                        .familySettingsField(focused: false)
                    }
                    .accessibilityLabel("Where in the word")
                    .accessibilityIdentifier("practice-plan-place")
                }
                Text("Words the games will ask for").font(.subheadline.weight(.semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 9)], spacing: 9) {
                    ForEach(plan.choices ?? []) { choice in chip(choice) }
                }
                if !saved {
                    Button("Use this plan", action: save)
                        .buttonStyle(FamilySettingsButton())
                        .disabled(picked.isEmpty)
                        .accessibilityIdentifier("practice-plan-save")
                } else {
                    Text(canAskWords
                         ? "Games start with the sound or one of these words, and take turns. During a game, your child still says just the sound."
                         : "This phone can’t check whole words right now, so games will ask for just the sound. To turn words on, open the iPhone’s Settings, then Privacy & Security, then Speech Recognition, and allow Sona.")
                        .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                    Button("Stop using these words", role: .destructive, action: clear)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(GrownUpsPalette.danger)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("practice-plan-clear")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
        }
    }

    private func chip(_ choice: PracticePlan.Choice) -> some View {
        let on = picked.contains(choice.word)
        return Button {
            if on { picked.removeAll { $0 == choice.word } }
            else if picked.count < PracticePlan.mostWords { picked.append(choice.word) }
            saved = false; message = ""
        } label: {
            HStack(spacing: 6) {
                Text(choice.emoji).accessibilityHidden(true)
                Text(choice.word).font(.system(.body, design: .rounded).weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(on ? .white : GrownUpsPalette.ink)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(on ? GrownUpsPalette.teal : GrownUpsPalette.field, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(on ? GrownUpsPalette.teal : GrownUpsPalette.line)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityValue(on ? "Selected" : "Not selected")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("practice-plan-word-" + choice.word)
    }

    /// The plain facts a grown-up should know before saying yes.
    private func remarks(_ plan: PracticePlan) -> [String] {
        guard !saved else { return [] }
        var lines: [String] = []
        if plan.moved == true { lines.append("Sona doesn’t have that place in a word for this sound at your child’s age, so this plan uses another one.") }
        if let missing = plan.missing, !missing.isEmpty {
            lines.append("Sona doesn’t have \(missing.map { "“\($0)”" }.joined(separator: ", ")) yet, so we picked words like \(missing.count == 1 ? "it" : "them").")
        }
        if let others = plan.others, !others.isEmpty {
            lines.append("A plan is one sound at a time. Come back for \(others.joined(separator: " and ")) next.")
        }
        return lines
    }

    // MARK: Reading, changing and saving

    private func current(_ child: NativeFamilyChildID?) -> Bool { child != nil && child == records.activeID }

    private func load() async {
        plan = nil; picked = []; saved = false; message = ""; note = ""
        canAskWords = PracticeWordCheck.canAsk
        owner = records.activeID
        let child = owner
        guard let value: PracticePlan = try? await records.read(.goalPlan), current(child) else {
            if current(child) { message = "Sona couldn’t open this. Try again." }
            return
        }
        show(value, saved: value.found)
        if let example { note = example; make(online: false) }
    }

    private func show(_ value: PracticePlan, saved: Bool) {
        plan = value
        picked = value.words ?? []
        self.saved = saved
    }

    private func make(online: Bool) {
        let child = owner, typed = trimmed
        guard !typed.isEmpty, !working, current(child) else { return }
        working = true; message = ""
        Task {
            defer { working = false }
            var answer: PracticePlanReader.Answer?
            struct Clean: Decodable { let note: String }
            // The names come out on the phone, before anything is sent.
            if online, let clean: Clean = try? await records.read(.goalNote, input: .init(note: typed)), current(child) {
                answer = await reader(clean.note)
            }
            guard current(child) else { return }
            let input = NativeRuleFields(sound: answer?.sound, pos: answer?.pos, note: typed, words: answer?.words)
            guard let value: PracticePlan = try? await records.read(.goalDraft, input: input), current(child) else {
                if current(child) { message = "Sona couldn’t read that. Try again." }
                return
            }
            guard value.found || value.homework else {
                message = "Which sound? Try something like “R at the end of words” or “S words like sun and soap.”"
                return
            }
            show(value, saved: false)
        }
    }

    private func move(to place: String) {
        let child = owner
        guard let plan, plan.pos != place, current(child) else { return }
        Task {
            let input = NativeRuleFields(sound: plan.sound, pos: place, words: picked)
            if let value: PracticePlan = try? await records.read(.goalPlace, input: input), current(child) {
                show(value, saved: false); message = ""
            }
        }
    }

    private func save() {
        guard let plan, let child = owner, current(child), !working else { return }
        change(.goalSave, input: .init(sound: plan.sound, pos: plan.pos, words: picked), child: child, done: "Saved. Your child’s games will use it.")
    }

    private func clear() {
        guard let child = owner, current(child), !working else { return }
        change(.goalClear, input: .init(), child: child, done: "Done. Sona is back to its usual practice.")
    }

    private func change(_ operation: NativeFamilyRules.Operation, input: NativeRuleFields, child: NativeFamilyChildID, done: String) {
        working = true; message = ""
        Task {
            defer { working = false }
            do {
                let value: PracticePlan = try await records.write(operation, input: input, owner: child)
                guard current(child) else { return }
                show(value, saved: value.found); message = done
            } catch {
                if current(child) { message = "Sona couldn’t save that. Try again." }
            }
        }
    }
}
