import SwiftUI
import SonaFamilyMigration

/// The parent’s setup questions. The parent owns
/// the atomic save, price, microphone and child handoff after these questions.
@MainActor struct NativeFamilySetupView: View {
    @ObservedObject var records: NativeFamilyState
    var rewalk = false
    var priceFollows = false
    var reminders: NativeSetupReminderActions = .unavailable
    var makeStoreProbe: ((NativeFamilyChildID) -> NativeSetupStoreProbe?)? = nil
    let onPrepare: () async throws -> NativeFamilyChildID
    let onComplete: (NativeSetupDraft, NativeSetupForm, NativeFamilyChildID) async throws -> Void
    let onTherapistLogin: () -> Void

    @State private var form: NativeSetupForm?
    @State private var draft = NativeSetupDraft()
    @State private var owner: NativeFamilyChildID?
    @State private var preparingOwner: NativeFamilyChildID?
    @State private var loading = false
    @State private var saving = false
    @State private var completed = false
    @State private var message = ""
    @State private var emailMessage = ""
    @State private var visible = false
    @State private var generation = UUID()
    @State private var loadToken = UUID()
    @State private var tapGate = NativeSetupTapGate()
    @State private var transitioning = false
    @State private var transitionToken = UUID()
    @State private var waitingForPreflight = false
    @State private var reminderBusy = false
    @State private var reminderToken: UUID?
    @State private var transitionTask: Task<Void, Never>?
    @State private var reminderDeadline: Task<Void, Never>?
    @State private var saveTask: Task<Void, Never>?
    @State private var reloadTask: Task<Void, Never>?
    @StateObject private var preflight = NativeSetupPreflight()
    @FocusState private var focusedField: Field?
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Field: Hashable { case name, email }
    private var paper: Color { NativeSetupArtworkStyle.color(0xfff9ee) }
    private var ink: Color { NativeSetupArtworkStyle.color(0x293444) }
    private var coral: Color { NativeSetupArtworkStyle.color(0xbd450c) }
    private var line: Color { NativeSetupArtworkStyle.color(0xdfccb7) }
    private var toyBox: Bool { form?.usesToyBoxQuiz == true }
    // Screen bounds do not shrink with the keyboard. The name step therefore
    // keeps its type, field and age-chip sizes while iOS raises the footer.
    private var compact: Bool { UIScreen.main.bounds.height < 700 }
    private var welcomeActionsInPage: Bool { draft.step == .welcome && typeSize.isAccessibilitySize }
    private var pageBlocked: Bool {
        loading || saving || completed || waitingForPreflight || reminderBusy || draft.submitted
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let form, let owner, owner == records.activeID {
                GeometryReader { available in
                    ScrollView {
                        VStack(alignment: .leading, spacing: compact ? 14 : 22) {
                            page(form)
                            if !message.isEmpty {
                                Text(message).font(.footnote).foregroundStyle(ink)
                                    .accessibilityAddTraits(.updatesFrequently)
                                    .accessibilityIdentifier("setup-status")
                            }
                        }
                        .frame(maxWidth: 500)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .padding(.horizontal, compact ? 22 : 24)
                        .padding(.top, draft.step == .name ? 8 : 16)
                        .padding(.bottom, 12)
                        .frame(minHeight: draft.step == .welcome || draft.step == .rachel ? available.size.height : 0)
                    }
                }
                .id(draft.step)
                .disabled(pageBlocked)
                if showsFooter(form), !welcomeActionsInPage {
                    footer(form).frame(maxWidth: 500)
                        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 12)
                }
            } else if message.isEmpty || loading {
                Spacer(); ProgressView("Opening Sona"); Spacer()
            } else {
                Spacer()
                Text(message).padding()
                Button("Try again") { reloadTask = Task { await load() } }
                    .frame(minHeight: 44).accessibilityIdentifier("setup-retry-open")
                Spacer()
            }
        }
        // Navigation ignores an extra Continue tap while fields and choices
        // on the next question stay immediately interactive.
        .background(paper.ignoresSafeArea())
        .preferredColorScheme(.light)
        .foregroundStyle(ink)
        .tint(EchoAction.accent)
        .onAppear { visible = true }
        .task { visible = true; await load() }
        .onDisappear { leaveView() }
        .onChange(of: draft) { next in
            persist(next)
            noteSetupAnswers(next)
        }
        .onChange(of: draft.step) { step in
            emailMessage = ""
            NativeFamilyAnalytics.setupStep(step.rawValue, rewalk: rewalk)
            if let form { entered(step, form: form) }
        }
        .onChange(of: records.activeID) { next in
            if let captured = owner ?? preparingOwner, captured != next {
                invalidateOwner()
                reloadTask = Task { await load() }
            }
        }
        .onChange(of: preflight.busy) { busy in
            guard !busy, waitingForPreflight, let form, currentOwner != nil, draft.step == .ready else { return }
            waitingForPreflight = false
            leaveReady(form)
        }
    }

    private var questionProgress: (current: Int, total: Int)? {
        guard let form else { return nil }
        let questions = form.order.filter(\.isQuestion)
        if toyBox && draft.step == .demo {
            return (form.order.prefix { $0 != .demo }.filter(\.isQuestion).count, questions.count)
        }
        if toyBox && draft.step == .ready { return (questions.count, questions.count) }
        guard let index = questions.firstIndex(of: draft.step) else { return nil }
        return (index + 1, questions.count)
    }

    private var skipIdentifier: String? {
        switch draft.step {
        case .therapy: "setup-therapy-skip"
        case .moment: "setup-time-skip"
        case .minutes: "setup-minutes-skip"
        case .updates: "setup-email-skip"
        default: nil
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if owner != nil, draft.step != .welcome, !draft.submitted, !completed {
                    Button(action: back) {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back").accessibilityIdentifier("setup-back")
                    .disabled(pageBlocked)
                }
                if questionProgress == nil && draft.step != .rachel {
                    Text("Sona").font(.system(.title, design: .rounded).weight(.heavy))
                        .tracking(-0.6)
                }
                Spacer(minLength: 0)
                if let progress = questionProgress {
                    Text(draft.step == .demo ? "Preview · \(progress.current) of \(progress.total)"
                         : draft.step == .ready ? "Your plan" : "Question \(progress.current) of \(progress.total)")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("setup-progress")
                }
                if let skipIdentifier, !draft.submitted {
                    Button("Skip") { skipCurrent() }
                        .font(.subheadline).foregroundStyle(NativeSetupArtworkStyle.muted)
                        .frame(minWidth: 44, minHeight: 44)
                        .disabled(pageBlocked).accessibilityIdentifier(skipIdentifier)
                }
            }
            if let progress = questionProgress, !typeSize.isAccessibilitySize {
                HStack(spacing: 5) {
                    ForEach(0..<progress.total, id: \.self) { index in
                        Capsule().fill(index < progress.current ? EchoAction.accent : line)
                            .frame(height: 3)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 6)
        .frame(minHeight: 44)
    }

    @ViewBuilder private func page(_ form: NativeSetupForm) -> some View {
        switch draft.step {
        case .welcome:
            welcomePage(form)
        case .name:
            namePage
        case .interests:
            interestPage
        case .rachel:
            NativeSetupRachelView(compact: compact)
        case .therapy:
            heading("Is \(displayName) in speech therapy?").privacySensitive()
            Text("We count the yes-or-no choice without a name. Your child’s name stays on this phone.").foregroundStyle(NativeSetupArtworkStyle.muted)
            ForEach([("t_yes", "Yes"), ("t_none", "No"), ("t_no", "Not yet")], id: \.0) { id, label in
                choice(selected: draft.therapy == id, id: "setup-therapy-" + id) {
                    if toyBox {
                        draft.therapy = id
                    } else if takeTransition() {
                        _ = draft.answerTherapy(id, in: form)
                    }
                } content: { Text(label) }
            }
        case .sounds:
            heading("Which sounds?")
            Text("Tap the sounds your child is working on.")
            choice(selected: draft.mode == "play", id: "setup-all-sounds") {
                if toyBox {
                    draft.chooseAllSounds()
                } else if takeTransition() {
                    draft.chooseAllSounds(); _ = draft.next(in: form)
                }
            } content: {
                Text("Not sure yet")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 180 : 100))], spacing: 10) {
                ForEach(form.sounds) { sound in
                    choice(selected: draft.mode == "speech" && draft.focusSounds.contains(sound.id), id: "setup-sound-" + sound.id) {
                        guard !pageBlocked else { return }; draft.toggleSound(sound.id)
                    } content: {
                        VStack(spacing: 5) {
                            Text(sound.label).font(.headline)
                            sound.pieces.reduce(Text("")) { text, piece in
                                text + Text(piece.text).foregroundColor(piece.marked ? coral : NativeSetupArtworkStyle.muted)
                            }
                        }
                    }.accessibilityLabel(sound.accessibilityLabel)
                }
            }
            Text("Sona practices — it doesn't test or diagnose.").font(.footnote).foregroundStyle(NativeSetupArtworkStyle.muted)
        case .demo:
            NativeSetupDemoView(kind: .fruit, compact: compact, previewTarget: previewTarget)
        case .minutes:
            heading("How long each day?")
            ForEach([3, 5, 10], id: \.self) { minutes in
                choice(selected: draft.minutes == minutes, id: "setup-minutes-\(minutes)") {
                    if toyBox {
                        draft.minutes = minutes
                    } else if takeTransition() {
                        _ = draft.answerMinutes(minutes, in: form)
                    }
                } content: { Text("\(minutes) minutes") }
            }
        case .moment:
            question("When does practice fit?", options: NativeSetupDraft.momentOptions,
                prefix: "moment", selection: $draft.moment)
        case .companion:
            question("Who will play along?", options: NativeSetupDraft.companionOptions,
                prefix: "companion", selection: $draft.companion)
        case .updates:
            updatesPage
        case .ready:
            if toyBox {
                toyBoxPlan
            } else {
                NativeSetupArtworkImage(path: "/assets/crafted/echo-cheer.webp")
                    .frame(maxWidth: .infinity).frame(height: compact ? 130 : 185).accessibilityHidden(true)
                heading(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Practice is ready!" : "\(displayName)'s practice is ready!")
                    .privacySensitive().accessibilityIdentifier("setup-ready")
                answerChips
            }
        case .reminder:
            reminderPage
        }
    }

    private func welcomePage(_ form: NativeSetupForm) -> some View {
        VStack(spacing: compact ? 18 : 24) {
            ZStack {
                Circle().fill(NativeSetupArtworkStyle.color(0xffdda5))
                    .frame(width: compact ? 128 : 164, height: compact ? 128 : 164)
                Image("toy-box-echo").resizable().scaledToFit()
            }
            .frame(height: typeSize.isAccessibilitySize ? 124 : compact ? 160 : 206)
            .accessibilityHidden(true)

            VStack(spacing: 10) {
                (Text("Speech practice\n") + Text("kids love.").foregroundColor(EchoAction.accent))
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .tracking(-0.65)
                    .accessibilityAddTraits(.isHeader)
                Text("Pick a sound. Play together.")
                    .font(.system(.body, design: .rounded).weight(.medium))
                    .foregroundStyle(NativeSetupArtworkStyle.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 340)
            if welcomeActionsInPage { footer(form) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 10 : 22)
    }

    private var interestPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                heading("What does \(displayName) love?").privacySensitive()
                if !typeSize.isAccessibilitySize {
                    Image("toy-box-echo").resizable().scaledToFit()
                        .frame(width: 62, height: 62).accessibilityHidden(true)
                }
            }
            Text("Pick a favorite to find their first game.")
                .foregroundStyle(NativeSetupArtworkStyle.muted)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8),
                                count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(NativeSetupDraft.favorites) { item in
                    if let game = NativeGame.featured.first(where: { $0.shippingID == item.gameID }) {
                        let picked = draft.interests.contains(item.id)
                        Button { draft.interests = [item.id] } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Color.clear.frame(height: compact ? 62 : 90)
                                    .overlay(Image(game.cover).resizable().scaledToFill())
                                    .clipShape(RoundedRectangle(cornerRadius: 13))
                                    .accessibilityHidden(true)
                                HStack(spacing: 3) {
                                    Text(item.label)
                                        .font(.system(.headline, design: .rounded).bold())
                                    Spacer(minLength: 0)
                                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(picked ? EchoAction.accent : NativeSetupArtworkStyle.muted)
                                        .accessibilityHidden(true)
                                }
                                Text(game.title).font(.subheadline).foregroundStyle(EchoAction.accent)
                            }
                            .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                            .background(picked ? EchoAction.selection : Color.white, in: RoundedRectangle(cornerRadius: 19))
                            .overlay(RoundedRectangle(cornerRadius: 19)
                                .strokeBorder(picked ? EchoAction.accent : line, lineWidth: picked ? 2 : 1))
                        }.buttonStyle(.plain).accessibilityAddTraits(picked ? .isSelected : [])
                            .accessibilityIdentifier("setup-interest-" + item.id)
                    }
                }
            }
        }
    }

    private var previewTarget: String { NativeSetupDemoCopy.target(draft: draft, form: form) }

    private var toyBoxPlan: some View {
        let summary = draft.planSummary
        return VStack(alignment: .leading, spacing: compact ? 8 : 14) {
            heading(summary.title)
                .privacySensitive().accessibilityIdentifier("setup-ready")
            Text(summary.bookSoundID == nil ? "Explore different sounds" : "Start with \(previewTarget)")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(EchoAction.accent).padding(.horizontal, 13).padding(.vertical, 8)
                .background(EchoAction.selection, in: RoundedRectangle(cornerRadius: 16))
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitive().accessibilityIdentifier("setup-plan-target")

            if let id = summary.firstGameID, let game = NativeGame.featured.first(where: { $0.shippingID == id }) {
                let reason = summary.interest.isEmpty ? "First game" : "Favorite · " + summary.interest
                activityCard(title: game.title, detail: reason) {
                    Image(game.cover).resizable().scaledToFill()
                }
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Practice time", selection: $draft.moment) {
                        Text("No preference").tag("")
                        ForEach(NativeSetupDraft.momentOptions, id: \.id) { option in
                            Text(option.label).tag(option.id)
                        }
                    }
                    Picker("Practice partner", selection: $draft.companion) {
                        Text("No preference").tag("")
                        ForEach(NativeSetupDraft.companionOptions, id: \.id) { option in
                            Text(option.label).tag(option.id)
                        }
                    }
                }
                .pickerStyle(.menu)
                .padding(.top, 6)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Practice routine · Optional").font(.headline)
                    let details = [summary.routine, summary.moment, summary.together].filter { !$0.isEmpty }
                    Text(details.isEmpty ? "Choose a time or a practice partner" : details.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(NativeSetupArtworkStyle.muted)
                }
                .padding(.vertical, 6)
            }
            .padding(compact ? 9 : 14).background(.white, in: RoundedRectangle(cornerRadius: 20))
            .accessibilityIdentifier("setup-plan-routine")

            Button {
                guard takeTransition() else { return }
                draft.step = .name
            } label: {
                Text("Edit answers").font(.subheadline.weight(.semibold))
                    .foregroundStyle(EchoAction.accent).frame(minHeight: 44)
            }
            .buttonStyle(.plain).accessibilityIdentifier("setup-edit-answers")
        }
    }

    private func activityCard<Art: View>(title: String, detail: String,
                                         @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 12) {
            art().frame(width: compact ? 52 : 68, height: compact ? 46 : 58)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(detail).font(.caption.weight(.bold)).foregroundStyle(EchoAction.accent)
                Text(title).font(.system(.headline, design: .rounded))
            }
            Spacer(minLength: 0)
        }
        .padding(compact ? 8 : 10)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private func question(_ title: String, options: [(id: String, label: String)],
                          prefix: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(title)
            ForEach(options, id: \.id) { option in
                choice(selected: selection.wrappedValue == option.id, id: "setup-\(prefix)-" + option.id) {
                    selection.wrappedValue = option.id
                } content: { Text(option.label) }
            }
        }
    }

    private var namePage: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            heading("Who's practicing?")
            if !compact || focusedField != .name { Text("First name or nickname").font(.subheadline.weight(.semibold)) }
            TextField("First name", text: $draft.name)
                .textContentType(nil).textInputAutocapitalization(.words).disableAutocorrection(true)
                .submitLabel(.done).onSubmit { focusedField = nil }
                .focused($focusedField, equals: .name)
                .padding(12).frame(minHeight: 48).background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(NativeSetupArtworkStyle.color(0xead7bf)))
                .privacySensitive().accessibilityLabel("First name or nickname").accessibilityIdentifier("setup-name")
            (Text("Age").fontWeight(.semibold) + Text(" (optional)"))
                .font(.subheadline).padding(.top, compact ? 16 : 30)
            HStack(spacing: 8) {
                ForEach([("4", "2–4"), ("6", "5–6"), ("8", "7+")], id: \.0) { band, label in
                    Button {
                        guard !pageBlocked else { return }
                        let typing = focusedField == .name
                        draft.selectAge(band)
                        if typing { focusedField = .name }
                    } label: {
                        Text(label).font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                            .background(draft.ageBand == band ? EchoAction.selection : .white, in: Capsule())
                            .overlay(Capsule().stroke(draft.ageBand == band ? EchoAction.accent : NativeSetupArtworkStyle.color(0xead7bf)))
                    }
                    .buttonStyle(.plain).accessibilityValue(draft.ageBand == band ? "Selected" : "Not selected")
                    .accessibilityAddTraits(draft.ageBand == band ? .isSelected : [])
                    .accessibilityIdentifier("setup-age-" + band)
                }
            }
        }
    }

    private var updatesPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("See their progress\nevery Monday")
            ForEach(["Days they practiced", "Times they said their sound", "Sounds they’re working on"], id: \.self) { text in
                Label(text, systemImage: "checkmark").font(.subheadline.weight(.semibold))
            }
            if focusedField != .email {
                NativeSetupArtworkImage(path: "/assets/crafted/echo-cheer.webp")
                    .frame(maxWidth: .infinity).frame(height: compact ? 115 : 180).accessibilityHidden(true)
            }
            Text("Your email").font(.subheadline.weight(.semibold)).padding(.top, 12)
            TextField("you@email.com", text: $draft.email)
                .keyboardType(.emailAddress).textContentType(.emailAddress)
                .textInputAutocapitalization(.never).disableAutocorrection(true)
                .submitLabel(.done).onSubmit { focusedField = nil }
                .focused($focusedField, equals: .email)
                .padding(12).frame(minHeight: 48).background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(emailMessage.isEmpty ? NativeSetupArtworkStyle.color(0xead7bf) : coral))
                .privacySensitive().accessibilityLabel("Your email").accessibilityIdentifier("setup-email")
            if !emailMessage.isEmpty {
                Text(emailMessage).font(.footnote.weight(.semibold)).foregroundStyle(coral)
                    .accessibilityAddTraits(.updatesFrequently).accessibilityIdentifier("setup-email-status")
            }
            Text("Unsubscribe anytime.").font(.footnote).foregroundStyle(NativeSetupArtworkStyle.muted)
        }
    }

    private var reminderPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            heading("Want reminders during your free trial?")
            Text("A practice reminder each day, and one the day before it ends.")
                .foregroundStyle(NativeSetupArtworkStyle.muted)
            notification("Ready for 5 minutes of practice? Echo is waiting to play.", when: "now")
            notification("Your free trial ends tomorrow.", when: nil)
            Button { enableReminders() } label: {
                HStack {
                    if reminderBusy { ProgressView() }
                    Text("Turn on reminders").font(.headline)
                }.frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(EchoAction.Style()).disabled(reminderBusy || draft.submitted)
            .accessibilityIdentifier("setup-reminders-yes")
            Button("Not now") {
                guard let form, takeTransition() else { return }; commit(form)
            }
            .frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(NativeSetupArtworkStyle.muted)
            .disabled(reminderBusy || draft.submitted).accessibilityIdentifier("setup-reminders-no")
        }
    }
    private func notification(_ body: String, when: String?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            NativeSetupArtworkImage(path: "/icon-192.png").frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Sona").font(.subheadline.weight(.bold))
                Text(body).font(.subheadline)
            }
            Spacer(minLength: 0)
            if let when { Text(when).font(.caption).foregroundStyle(NativeSetupArtworkStyle.muted) }
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
    }

    private var displayName: String {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "your child" : name
    }
    private var readyAnswers: [String] {
        var answers: [String] = []
        switch draft.ageBand {
        case "4": answers.append("Ages 2–4")
        case "6": answers.append("Ages 5–6")
        case "8": answers.append("Ages 7+")
        default: break
        }
        let labels = draft.focusSounds.map { id in form?.sounds.first(where: { $0.id == id })?.label ?? id }
        answers.append(draft.mode == "play" ? "Every sound, easiest first" : (labels.count == 1 ? "Sound: " : "Sounds: ") + labels.joined(separator: " · "))
        if form?.order.contains(.minutes) == true, let minutes = draft.minutes, [3, 5, 10].contains(minutes) {
            answers.append("\(minutes) min a day")
        }
        return answers
    }
    private var answerChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(readyAnswers.enumerated()), id: \.offset) { _, answer in
                Text(answer).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .background(.white, in: Capsule())
            }
        }
    }
    private func heading(_ text: String) -> some View {
        let font: Font = draft.step == .welcome
            ? .system(size: compact ? 27 : 34, weight: .heavy, design: .rounded)
            : .system(compact ? .title : .largeTitle, design: .rounded).weight(.heavy)
        return Text(text).font(font)
            .foregroundStyle(toyBox ? EchoAction.accent : ink)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    private func choice<Content: View>(selected: Bool, id: String,
                                      action: @escaping () -> Void,
                                      @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                content()
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(EchoAction.accent).accessibilityHidden(true)
                }
            }
            .font(.system(.body, design: .rounded).weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(selected ? EchoAction.selection : .white, in: Capsule())
            .overlay(Capsule().stroke(selected ? EchoAction.accent : line))
        }
        .buttonStyle(.plain).accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier(id)
    }
    private func showsFooter(_ form: NativeSetupForm) -> Bool {
        if draft.submitted { return true }
        if draft.step == .reminder { return false }
        if toyBox { return true }
        if draft.step == .therapy { return NativeSetupDraft.therapyIDs.contains(draft.therapy) }
        if draft.step == .minutes { return draft.minutes.map { [3, 5, 10].contains($0) } == true }
        return true
    }
    private func footer(_ form: NativeSetupForm) -> some View {
        VStack(spacing: draft.step == .welcome ? 10 : 2) {
            Button { advance(form) } label: {
                Text(footerTitle)
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .frame(maxWidth: .infinity, minHeight: compact ? 52 : 56)
                    .modifier(EchoAction())
            }
            .buttonStyle(.plain)
            .disabled(!footerEnabled(form))
            .accessibilityIdentifier(draft.step == .welcome ? "onboarding-continue" : "setup-continue")

            if draft.step == .welcome, form.showTherapistLogin {
                Button {
                    guard takeTransition() else { return }
                    onTherapistLogin()
                } label: {
                    Text("Log in")
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                        .frame(maxWidth: .infinity, minHeight: compact ? 52 : 56)
                        .foregroundStyle(ink)
                        .background(.white, in: Capsule())
                        .overlay(Capsule().strokeBorder(line))
                }
                .buttonStyle(.plain)
                .disabled(pageBlocked || currentOwner == nil)
                .accessibilityHint("Opens your family sign-in")
                .accessibilityIdentifier("onboarding-therapist-login")
            }

            if draft.step == .interests {
                Button("Skip for now") { skipCurrent() }
                    .font(.subheadline.weight(.semibold)).buttonStyle(.plain)
                    .frame(minHeight: 44).disabled(pageBlocked)
                    .accessibilityIdentifier("setup-interests-skip")
            }
        }
    }
    private var footerTitle: String {
        if waitingForPreflight { return "One moment…" }
        if draft.submitted { return saving ? "One moment…" : "Try again" }
        if draft.step == .welcome { return "Get started" }
        if draft.step == .updates { return "Get the report" }
        if draft.step == .ready && toyBox { return priceFollows ? "See Premium plans" : "Get started" }
        return "Continue"
    }
    private func footerEnabled(_ form: NativeSetupForm) -> Bool {
        guard currentOwner != nil, !loading, !saving, !completed, !waitingForPreflight, !reminderBusy else { return false }
        if draft.submitted { return true }
        // A blank report address must be allowed to reach its authored
        // validation/focus message; Skip is its separate way past the ask.
        if draft.step == .updates { return true }
        return draft.canContinue(in: form)
    }

    private var currentOwner: NativeFamilyChildID? {
        guard visible, let owner, owner == records.activeID else { return nil }
        return owner
    }
    private func live(_ token: UUID, owner captured: NativeFamilyChildID) -> Bool {
        visible && generation == token && owner == captured && records.activeID == captured
    }
    private func draftStore(_ owner: NativeFamilyChildID) -> NativeSetupDraftStore {
        .init(defaults: .standard, owner: NativeFamilyState.scope(of: owner))
    }
    private func persist(_ value: NativeSetupDraft) {
        guard let owner = currentOwner, !loading, !completed else { return }
        do { try draftStore(owner).save(value) }
        catch { message = "Sona couldn’t keep this setup. Try again." }
    }
    private func takeTransition() -> Bool {
        guard currentOwner != nil, !transitioning, !pageBlocked, tapGate.accept(at: ProcessInfo.processInfo.systemUptime) else { return false }
        focusedField = nil; message = ""; settle()
        return true
    }
    private func settle() {
        transitioning = true
        let token = UUID(), lifetime = generation
        transitionToken = token
        transitionTask?.cancel()
        transitionTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled, visible, generation == lifetime, transitionToken == token else { return }
            transitioning = false
        }
    }
    private func skipCurrent() {
        guard let form, takeTransition() else { return }
        let question = draft.step.rawValue
        if NativeFamilyAnalytics.questions.contains(question) {
            NativeFamilyAnalytics.setupChoice(question: question, choice: "skipped", rewalk: rewalk)
        }
        _ = draft.skipCurrent(in: form)
    }
    private func noteSetupAnswers(_ draft: NativeSetupDraft) {
        // Only the question on screen, so a default that has not been chosen
        // yet is not counted as an answer.
        switch draft.step {
        case .interests:
            for id in draft.interests { NativeFamilyAnalytics.setupChoice(question: "interests", choice: id, rewalk: rewalk) }
        case .therapy:
            if !draft.therapy.isEmpty {
                NativeFamilyAnalytics.setupChoice(question: "therapy", choice: draft.therapy, rewalk: rewalk)
            }
        case .sounds:
            NativeFamilyAnalytics.noteSounds(draft.focusSounds, mode: draft.mode, rewalk: rewalk)
        case .minutes:
            if let minutes = draft.minutes {
                NativeFamilyAnalytics.setupChoice(question: "minutes", choice: String(minutes), rewalk: rewalk)
            }
        case .moment:
            if !draft.moment.isEmpty {
                NativeFamilyAnalytics.setupChoice(question: "moment", choice: draft.moment, rewalk: rewalk)
            }
        case .companion:
            if !draft.companion.isEmpty {
                NativeFamilyAnalytics.setupChoice(question: "companion", choice: draft.companion, rewalk: rewalk)
            }
        case .updates, .ready, .reminder:
            if form?.askUpdates == true {
                let given = NativeSetupDraft.isValidEmail(draft.email)
                NativeFamilyAnalytics.setupChoice(question: "updates", choice: given ? "given" : "skipped", rewalk: rewalk)
            }
            if !draft.moment.isEmpty {
                NativeFamilyAnalytics.setupChoice(question: "moment", choice: draft.moment, rewalk: rewalk)
            }
            if !draft.companion.isEmpty {
                NativeFamilyAnalytics.setupChoice(question: "companion", choice: draft.companion, rewalk: rewalk)
            }
        default:
            break
        }
    }
    private func back() {
        guard let form, takeTransition() else { return }
        waitingForPreflight = false
        _ = draft.back(in: form, reminderEligible: draft.step == .reminder)
    }
    private func advance(_ form: NativeSetupForm) {
        guard !transitioning, footerEnabled(form) else { return }
        if draft.submitted { commit(form); return }
        if draft.step == .updates {
            let address = draft.email.trimmingCharacters(in: .whitespacesAndNewlines)
            if address.isEmpty { emailMessage = "Add your email, or tap Skip."; focusedField = .email; return }
            guard NativeSetupDraft.isValidEmail(address) else {
                emailMessage = "That email doesn't look right."; focusedField = .email; return
            }
            draft.email = address
        }
        guard takeTransition() else { return }
        if draft.step == .ready {
            if preflight.busy { waitingForPreflight = true }
            else { leaveReady(form) }
            return
        }
        _ = draft.next(in: form)
    }
    private func leaveReady(_ form: NativeSetupForm) {
        guard currentOwner != nil, draft.step == .ready, !saving, !draft.submitted else { return }
        let offer = form.showSales && reminders.shouldOfferSetup(priceFollows, preflight.confirmedFreeTrial)
        if offer, form.orderedSteps(reminderEligible: true).contains(.reminder) {
            settle()
            _ = draft.next(in: form, reminderEligible: true)
        } else { commit(form) }
    }

    private func entered(_ step: NativeSetupDraft.Step, form: NativeSetupForm) {
        guard let captured = currentOwner else { return }
        focusedField = nil
        if step == .name && !form.usesToyBoxQuiz {
            let token = generation
            Task { @MainActor in
                await Task.yield()
                guard live(token, owner: captured), draft.step == .name, !draft.submitted else { return }
                focusedField = .name
            }
        }
        if step == .ready, !draft.submitted {
            startPreflight(form, owner: captured)
        }
    }
    private func startPreflight(_ form: NativeSetupForm, owner captured: NativeFamilyChildID) {
        guard !draft.submitted else { return }
        let token = generation, scope = NativeFamilyState.scope(of: captured)
        let probe = form.showSales && priceFollows ? makeStoreProbe?(captured) : nil
        let reminderActions = reminders
        preflight.start(owner: scope, eligiblePath: form.showSales && priceFollows,
            isCurrent: { live(token, owner: captured) },
            ownership: { await probe?.checkOwnership() },
            monthlyTrial: { await probe?.confirmedMonthlyTrial() ?? false },
            notificationStatus: { await reminderActions.refreshAuthorization() })
    }
    private func enableReminders() {
        guard let captured = currentOwner, draft.step == .reminder, takeTransition() else { return }
        reminderBusy = true
        let operation = UUID(), lifetime = generation, actions = reminders
        reminderToken = operation
        reminderDeadline?.cancel()
        reminderDeadline = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            guard !Task.isCancelled, live(lifetime, owner: captured) else { return }
            finishReminder(operation, lifetime: lifetime, owner: captured)
        }
        // Do not cancel this authorized service operation on the UI deadline
        // or disappearance. Its late OS answer may persist permission, but the
        // token below can never navigate or submit the questions twice.
        Task { @MainActor in
            _ = await actions.enableReminders()
            finishReminder(operation, lifetime: lifetime, owner: captured)
        }
    }
    private func finishReminder(_ operation: UUID, lifetime: UUID, owner captured: NativeFamilyChildID) {
        guard live(lifetime, owner: captured), reminderToken == operation, reminderBusy,
              draft.step == .reminder, let form else { return }
        reminderToken = nil; reminderBusy = false
        reminderDeadline?.cancel(); reminderDeadline = nil
        commit(form)
    }
    private func commit(_ form: NativeSetupForm) {
        guard let captured = currentOwner, !saving, !completed else { return }
        saving = true; message = ""; focusedField = nil
        if !draft.submitted { draft.submitted = true }
        let submitted = draft, token = generation
        saveTask = Task { @MainActor in
            do {
                // This exact payload and UUID remain on disk on any uncertain
                // outcome. The parent replays the accepted atomic receipt.
                try draftStore(captured).save(submitted)
                try Task.checkCancellation()
                guard live(token, owner: captured) else { return }
                try await onComplete(submitted, form, captured)
                // A later visit may already hold a different draft for this
                // same child. Completing this save cannot erase that draft.
                let store = draftStore(captured)
                if store.read()?.receipt == submitted.receipt { store.remove() }
                if live(token, owner: captured) { completed = true; saving = false }
            } catch {
                guard !Task.isCancelled, live(token, owner: captured) else { return }
                saving = false
                message = "Sona couldn’t finish this setup. Try again."
            }
        }
    }

    private func load() async {
        guard visible else { return }
        cancelPresentation()
        saveTask?.cancel()
        let token = UUID()
        loadToken = token; generation = UUID()
        loading = true; saving = false; completed = false; message = ""
        owner = nil; preparingOwner = nil; form = nil
        transitioning = false
        tapGate = NativeSetupTapGate()
        do {
            let captured = try await onPrepare()
            try Task.checkCancellation()
            guard visible, loadToken == token else { return }
            guard records.activeID == captured else { throw NativeFamilyRuleError.playerChanged }
            preparingOwner = captured
            let value: NativeSetupForm = try await records.read(.setupForm, input: .init(rewalk: rewalk))
            try Task.checkCancellation()
            guard visible, loadToken == token else { return }
            guard records.activeID == captured else { throw NativeFamilyRuleError.playerChanged }
            let scratchpad = draftStore(captured)
            var restored = scratchpad.read() ?? value.initialDraft
            if restored.submitted {
                let accepted = try await records.hasAcceptedFamilySetup(owner: captured, receipt: restored.receipt)
                try Task.checkCancellation()
                guard visible, loadToken == token else { return }
                guard records.activeID == captured else { throw NativeFamilyRuleError.playerChanged }
                if accepted {
                    // An interrupted acknowledgement may leave an already saved
                    // draft. A later explicit rewalk gets a new receipt/form.
                    // Never erase a newer draft or an unaccepted attempt.
                    if scratchpad.read()?.receipt == restored.receipt { scratchpad.remove() }
                    restored = scratchpad.read() ?? value.initialDraft
                }
            }
            if !restored.submitted {
                restored = restored.normalized(in: value)
                restored.owner = NativeFamilyState.scope(of: captured)
            }
            owner = captured; preparingOwner = nil; form = value; draft = restored
            try draftStore(captured).save(restored)
            loading = false
            NativeFamilyAnalytics.setupAppeared(rewalk: rewalk)
            NativeFamilyAnalytics.setupStep(restored.step.rawValue, rewalk: rewalk)
            noteSetupAnswers(restored)
            entered(restored.step, form: value)
        } catch {
            guard !Task.isCancelled, visible, loadToken == token else { return }
            loading = false; preparingOwner = nil
            message = "Sona couldn’t open this setup. Try again."
        }
    }
    private func cancelPresentation() {
        transitionTask?.cancel(); transitionTask = nil
        reminderDeadline?.cancel(); reminderDeadline = nil
        reminderToken = nil; reminderBusy = false; waitingForPreflight = false
        preflight.reset(); focusedField = nil
    }
    private func invalidateOwner() {
        generation = UUID(); loadToken = UUID()
        cancelPresentation(); saveTask?.cancel(); reloadTask?.cancel()
        owner = nil; preparingOwner = nil; form = nil; draft = NativeSetupDraft()
        loading = false; saving = false; completed = false; transitioning = false
        tapGate = NativeSetupTapGate()
        message = ""; emailMessage = ""
    }
    private func leaveView() {
        NativeFamilyAnalytics.setupLeft()
        visible = false; generation = UUID(); loadToken = UUID()
        cancelPresentation(); reloadTask?.cancel()
        // A successful atomic save can remove this view before its parent
        // finishes the post-save handoff. Do not cancel that parent operation.
    }
}
