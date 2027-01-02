import SwiftUI
import SonaFamilyMigration

/// Setup, in the loud look of the App Store pictures (Travis, 2 Jan 2027): who,
/// which sound, what is hard, one real try, Rachel, the first day, a reminder.
/// The app owns the atomic save, the price and the first game after it.
@MainActor struct NativeFamilySetupView: View {
    @ObservedObject var records: NativeFamilyState
    var rewalk = false
    var priceFollows = false
    #if DEBUG
    /// One page with a made-up child, for review pictures only.
    var picture: String? = nil
    #endif
    /// nil where this phone cannot send reminders.
    var reminders: NativeTrialReminderStore? = nil
    /// Today's book for a sound, exactly as Home will pick it.
    var firstBook: (String) -> NativeBook? = { _ in nil }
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
    @State private var forward = true
    @State private var zoom = SetupZoom.fit(UIScreen.main.bounds.size)
    @State private var askingReminders = false
    @StateObject private var taste = NativeSetupTaste()
    @State private var visible = false
    @State private var generation = UUID()
    @State private var loadToken = UUID()
    @State private var tapGate = NativeSetupTapGate()
    @State private var transitioning = false
    @State private var transitionToken = UUID()
    @State private var waitingForPreflight = false
    @State private var transitionTask: Task<Void, Never>?
    @State private var saveTask: Task<Void, Never>?
    @State private var reloadTask: Task<Void, Never>?
    @StateObject private var preflight = NativeSetupPreflight()
    @FocusState private var focusedField: Field?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scenePhase

    private enum Field: Hashable { case name }
    private var look: SetupStage.Look { SetupStage.look(draft.step) }
    private var guided: Bool { form?.usesToyBoxQuiz == true }
    // Screen bounds do not shrink with the keyboard. The name step therefore
    // keeps its sizes while iOS raises the button.
    private var compact: Bool { UIScreen.main.bounds.height < 700 }
    private var typing: Bool { focusedField == .name }
    private var pageBlocked: Bool {
        loading || saving || completed || waitingForPreflight || askingReminders || draft.submitted
    }

    var body: some View {
        ZStack {
            SetupBackdrop(step: draft.step)
            // Turning an iPad changes the room there is. The keyboard does not.
            GeometryReader { area in
                Color.clear.onAppear { zoom = SetupZoom.fit(area.size) }
                    .onChange(of: area.size) { zoom = SetupZoom.fit($0) }
            }
            .ignoresSafeArea()
            if let form, let owner, owner == records.activeID {
                VStack(spacing: 0) {
                    header(form)
                    ZStack {
                        page(form)
                            .frame(maxWidth: 500 * zoom)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.horizontal, 24)
                            .id(draft.step)
                            .transition(pageTurn)
                    }
                    .disabled(pageBlocked)
                    if !message.isEmpty {
                        Text(message).font(.system(.subheadline, design: .rounded).weight(.bold))
                            .multilineTextAlignment(.center).padding(.horizontal, 24)
                            .accessibilityAddTraits(.updatesFrequently)
                            .accessibilityIdentifier("setup-status")
                    }
                    footer(form).frame(maxWidth: 500 * zoom).padding(.horizontal, 24)
                        .padding(.top, 8).padding(.bottom, typing ? 10 : 4)
                }
            } else if message.isEmpty || loading {
                ProgressView().tint(.white).scaleEffect(1.4).accessibilityLabel("Opening Sona")
            } else {
                VStack(spacing: 18) {
                    Text(message).font(.system(.title3, design: .rounded).weight(.bold)).multilineTextAlignment(.center)
                    Button { reloadTask = Task { await load() } } label: {
                        SetupButtonLabel(title: "Try again", color: look.button)
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("setup-retry-open")
                }
                .padding(24).frame(maxWidth: 500)
            }
        }
        .foregroundColor(look.text)
        .environment(\.setupZoom, zoom)
        .dynamicTypeSize((zoom > 1 ? DynamicTypeSize.xxxLarge : .xSmall)...)
        .animation(still ? nil : .easeInOut(duration: 0.36), value: draft.step)
        .preferredColorScheme(.light)
        .onAppear { visible = true }
        .task { visible = true; await load() }
        .task { _ = await reminders?.refreshAuthorization() }
        .nativeReminderAudioOwner(taste) { await $0.interrupt() }
        .onDisappear { leaveView() }
        .onChange(of: draft) { persist($0) }
        .onChange(of: draft.step) { step in
            if step != .demo { taste.close() }
            if let form { entered(step, form: form) }
        }
        .onChange(of: scenePhase) { if $0 == .background { taste.close() } }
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

    /// Each page slides in the way the parent is going; the old one fades.
    private var pageTurn: AnyTransition {
        if still { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .opacity)
    }

    private func header(_ form: NativeSetupForm) -> some View {
        let pages = form.orderedSteps(reminders: draft.step == .reminder || offersReminders(form))
        let place = pages.firstIndex(of: draft.step) ?? 0
        return HStack(spacing: 14) {
            if draft.step != .welcome {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.system(size: 17 * zoom, weight: .black))
                        .frame(width: 38 * zoom, height: 38 * zoom)
                        .background(Circle().fill(look.text.opacity(look.dark ? 0.1 : 0.22)))
                        .frame(width: 44 * zoom, height: 44 * zoom)
                }
                .buttonStyle(.plain)
                .disabled(pageBlocked)
                .accessibilityLabel("Back").accessibilityIdentifier("setup-back")
                GeometryReader { area in
                    Capsule().fill(look.text.opacity(look.dark ? 0.16 : 0.28))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Color.white)
                                .frame(width: area.size.width * CGFloat(place) / CGFloat(max(1, pages.count - 1)))
                        }
                }
                .frame(height: 9 * zoom)
                .accessibilityElement()
                .accessibilityLabel("Step \(place) of \(max(1, pages.count - 1))")
                .accessibilityIdentifier("setup-progress")
                if draft.step == .hard {
                    Button("Skip") { skipCurrent() }
                        .font(.system(.body, design: .rounded).weight(.bold)).buttonStyle(.plain)
                        .frame(minWidth: 44, minHeight: 44).disabled(pageBlocked)
                        .accessibilityIdentifier("setup-hard-skip")
                }
            }
        }
        .frame(maxWidth: 560 * zoom).frame(height: 44 * zoom)
        .padding(.horizontal, 18).padding(.top, 2).padding(.bottom, zoom * (compact ? 2 : 10))
    }

    @ViewBuilder private func page(_ form: NativeSetupForm) -> some View {
        switch draft.step {
        case .welcome: welcomePage
        case .name: namePage
        case .sounds: soundsPage(form)
        case .hard: hardPage
        case .demo: NativeSetupTasteView(taste: taste, childName: displayName, compact: compact)
        case .rachel: NativeSetupRachelView(compact: compact)
        case .ready: readyPage
        case .reminder: reminderPage
        }
    }

    private var welcomePage: some View {
        VStack(spacing: 0) {
            SetupTitle(text: "Speech practice,\nbut fun.", compact: compact)
                .padding(.top, zoom * (compact ? 0 : 14))
            ZStack {
                GeometryReader { area in
                    let w = area.size.width, h = area.size.height
                    fruit("fruit-watermelon", 112, -16).position(x: 0, y: h * 0.36)
                    fruit("fruit-orange", 96, 14).position(x: w, y: h * 0.14)
                    fruit("fruit-strawberry", 88, 10).position(x: w * 0.98, y: h * 0.46)
                    fruit("fruit-kiwi", 92, -10).position(x: w * 0.03, y: h * 0.86)
                    fruit("fruit-apple", 92, 12).position(x: w * 0.99, y: h * 0.85)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: zoom * (compact ? 6 : 12)) {
                    SetupBubble(text: "rrrr!", size: compact ? 50 : 66).rotationEffect(.degrees(-6))
                        .padding(.leading, 10)
                    SetupPicture(name: "echo-cheer").frame(maxWidth: 360 * zoom)
                }
                .frame(maxHeight: .infinity)
                .padding(.vertical, zoom * (compact ? 4 : 14))
            }
        }
    }
    private func fruit(_ name: String, _ size: CGFloat, _ turn: Double) -> some View {
        Image(name).resizable().scaledToFit().frame(width: zoom * (compact ? size * 0.8 : size))
            .rotationEffect(.degrees(turn))
            .shadow(color: SetupStage.ink.opacity(0.25), radius: 7, y: 6)
    }

    private var namePage: some View {
        VStack(spacing: 0) {
            SetupTitle(text: "Who’s practicing?", compact: compact)
            TextField("", text: $draft.name, prompt: Text("First name").foregroundColor(SetupStage.muted.opacity(0.6)))
                .font(SonaDisplayFont.font(compact ? 30 : 36, zoom)).multilineTextAlignment(.center)
                .textContentType(nil).textInputAutocapitalization(.words).disableAutocorrection(true)
                .submitLabel(.done).onSubmit { focusedField = nil }
                .focused($focusedField, equals: .name)
                .foregroundColor(SetupStage.ink).tint(SetupStage.color(0x0b84c6))
                .padding(.horizontal, 16).frame(height: zoom * (compact ? 62 : 80))
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white)
                    .shadow(color: SetupStage.ink.opacity(0.2), radius: 9, y: 7))
                .padding(.top, zoom * (compact ? 10 : 22))
                .privacySensitive().accessibilityLabel("First name or nickname").accessibilityIdentifier("setup-name")
            Text("How old?").font(.system(.title3, design: .rounded).weight(.bold))
                .padding(.top, zoom * (compact ? 10 : 24)).padding(.bottom, zoom * (compact ? 6 : 10))
            HStack(spacing: 12) {
                ForEach([("4", "2–4"), ("6", "5–6"), ("8", "7+")], id: \.0) { band, label in
                    let picked = draft.ageBand == band
                    Button {
                        guard !pageBlocked else { return }
                        let typing = focusedField == .name
                        draft.selectAge(band)
                        if typing { focusedField = .name }
                    } label: {
                        Text(label).font(SonaDisplayFont.font(compact ? 23 : 27, zoom))
                            .foregroundColor(picked ? SetupStage.ink : .white)
                            .frame(maxWidth: .infinity).frame(height: zoom * (compact ? 54 : 70))
                            .background(RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(picked ? SetupStage.sun : Color.white.opacity(0.22)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityValue(picked ? "Selected" : "Not selected")
                    .accessibilityAddTraits(picked ? .isSelected : [])
                    .accessibilityIdentifier("setup-age-" + band)
                }
            }
            if typing {
                Spacer(minLength: 0)
            } else {
                SetupPicture(name: "echo-welcome").frame(maxWidth: 310 * zoom)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.top, 14)
            }
        }
    }

    private func soundsPage(_ form: NativeSetupForm) -> some View {
        VStack(spacing: 0) {
            SetupTitle(text: "Which sound is\n\(displayName) working on?", compact: compact)
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 120 : zoom > 1 ? 86 * zoom : 72), spacing: 10)], spacing: 10) {
                    ForEach(form.sounds) { sound in soundTile(sound) }
                    Button { if !pageBlocked { draft.chooseAllSounds() } } label: {
                        let picked = draft.mode == "play"
                        Text("Not sure\nyet").font(.system(size: 15 * zoom, weight: .heavy, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundColor(picked ? SetupStage.ink : .white)
                            .frame(maxWidth: .infinity, minHeight: zoom * (compact ? 62 : 74))
                            .background(tile(picked ? SetupStage.sun : Color.white.opacity(0.22)))
                            .overlay(ring(picked))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.mode == "play" ? .isSelected : [])
                    .accessibilityIdentifier("setup-all-sounds")
                }
                .padding(5)
                Text("Sona practices. It doesn’t test or diagnose.")
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .multilineTextAlignment(.center).padding(.vertical, 8)
            }
            .padding(.horizontal, -5).padding(.top, zoom * (compact ? 4 : 14))
        }
    }
    private func soundTile(_ sound: NativeSetupForm.Sound) -> some View {
        let picked = draft.mode == "speech" && draft.focusSounds.contains(sound.id)
        let word = sound.pieces.reduce(Text("")) { text, piece in
            text + Text(piece.text).foregroundColor(piece.marked ? SetupStage.sound : SetupStage.ink)
        }
        return Button { if !pageBlocked { draft.toggleSound(sound.id) } } label: {
            VStack(spacing: -4) {
                Text(sound.id == "THV" ? "TH" : sound.label).font(SonaDisplayFont.font(compact ? 25 : 29, zoom)).frame(height: zoom * (compact ? 32 : 38))
                word.font(.system(size: 14 * zoom, weight: .heavy, design: .rounded)).frame(height: 18 * zoom)
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .foregroundColor(SetupStage.ink)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: zoom * (compact ? 62 : 74))
            .background(tile(picked ? SetupStage.sun : .white))
            .overlay(ring(picked))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sound.accessibilityLabel)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("setup-sound-" + sound.id)
    }
    private func tile(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(color)
            .shadow(color: .black.opacity(0.15), radius: 0, y: 4)
    }
    private func ring(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(Color.white, lineWidth: on ? 4 : 0).padding(-2)
    }

    private var hardPage: some View {
        VStack(spacing: 0) {
            SetupTitle(text: "What’s hard\nabout practice?", compact: compact)
            VStack(spacing: zoom * (compact ? 10 : 14)) {
                ForEach(NativeSetupDraft.hardOptions, id: \.id) { option in
                    let picked = draft.hard == option.id
                    Button { if !pageBlocked { draft.hard = option.id } } label: {
                        Text(draft.named(option.label)).font(SonaDisplayFont.font(compact ? 20 : 23, zoom))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundColor(SetupStage.ink)
                            .padding(.horizontal, 22)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: zoom * (compact ? 56 : 66))
                            .background(tile(picked ? SetupStage.sun : .white))
                            .overlay(ring(picked))
                    }
                    .buttonStyle(.plain).privacySensitive()
                    .accessibilityAddTraits(picked ? .isSelected : [])
                    .accessibilityIdentifier("setup-hard-" + option.id)
                }
            }
            .padding(.top, zoom * (compact ? 14 : 24))
            NativeSetupArtworkImage(path: "/assets/crafted/echo-think.webp")
                .frame(maxWidth: 200 * zoom).accessibilityHidden(true)
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.top, 10)
        }
    }

    private var readyPage: some View {
        let plan = draft.planSummary
        let book = firstBook(draft.mode == "speech" ? draft.focusSounds.first ?? "" : "")
        let game = NativeGame.featured.first { $0.shippingID == plan.firstGameID }
        return VStack(spacing: 0) {
            SetupTitle(text: guided ? "\(possessive) first day\nis ready!" : "\(possessive) practice\nis ready!", compact: compact)
                .accessibilityIdentifier("setup-ready")
            VStack(spacing: zoom * (compact ? 12 : 18)) {
                card("1. Play", plan.firstGameTitle) {
                    if let game { Image(game.cover).resizable().scaledToFill() }
                }
                .rotationEffect(.degrees(-1.5))
                if let book {
                    card("2. Read", book.title) { NativeSetupArtworkImage(path: book.cover, contentMode: .fill) }
                        .rotationEffect(.degrees(1.5))
                }
            }
            .padding(.top, zoom * (compact ? 14 : 26))
            Text(plan.line).font(.system(.title3, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.top, zoom * (compact ? 14 : 24))
                .privacySensitive().accessibilityIdentifier("setup-plan-line")
            SetupPicture(name: "echo-cheer").frame(maxWidth: 200 * zoom)
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.top, 8)
        }
    }
    private func card<Art: View>(_ kind: String, _ title: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 16) {
            Color.clear.frame(width: zoom * (compact ? 112 : 142), height: zoom * (compact ? 84 : 112))
                .overlay(art())
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(kind).font(.system(.subheadline, design: .rounded).weight(.heavy)).foregroundColor(SetupStage.color(0x0f7a49))
                Text(title).font(.system(compact ? .title3 : .title2, design: .rounded).weight(.heavy))
                    .foregroundColor(SetupStage.ink)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color.white)
            .shadow(color: SetupStage.ink.opacity(0.24), radius: 10, y: 8))
        .accessibilityElement(children: .combine)
    }

    private var reminderPage: some View {
        VStack(spacing: 0) {
            SetupTitle(text: "Want a practice\nreminder?", compact: compact)
            Text("One a day.").font(.system(.title3, design: .rounded).weight(.bold)).padding(.top, 4)
            // The real notification, word for word.
            HStack(spacing: 14) {
                NativeSetupArtworkImage(path: "/icon-192.png").frame(width: 52 * zoom, height: 52 * zoom)
                    .clipShape(RoundedRectangle(cornerRadius: 13 * zoom)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(NativeTrialReminderPolicy.nudgeTitle).font(.system(.headline, design: .rounded))
                    Text(NativeTrialReminderPolicy.nudgeBody).font(.system(.subheadline, design: .rounded).weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundColor(SetupStage.ink)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white)
                .shadow(color: SetupStage.ink.opacity(0.3), radius: 11, y: 9))
            .rotationEffect(.degrees(-1.5))
            .padding(.top, zoom * (compact ? 16 : 28))
            .accessibilityElement(children: .combine)
            NativeSetupArtworkImage(path: "/assets/crafted/echo-wave.webp")
                .frame(maxWidth: 310 * zoom).accessibilityHidden(true)
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.top, 14)
        }
    }

    private var displayName: String {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "your child" : name
    }
    private var possessive: String {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Your child’s" : name + "’s"
    }

    @ViewBuilder private func footer(_ form: NativeSetupForm) -> some View {
        VStack(spacing: 2) {
            if draft.step == .demo, taste.phase != .heard {
                quiet("Skip", id: "setup-taste-skip") { skipCurrent() }
            } else {
                Button { if draft.step == .reminder { askReminders(form) } else { advance(form) } } label: {
                    SetupButtonLabel(title: footerTitle, color: look.button, compact: compact)
                }
                .buttonStyle(.plain)
                .disabled(!footerEnabled(form))
                .accessibilityIdentifier(footerID)
            }
            if draft.step == .welcome, form.showTherapistLogin {
                quiet("I already have a login", id: "onboarding-therapist-login") {
                    guard takeTransition() else { return }
                    onTherapistLogin()
                }
                .accessibilityHint("Opens your family sign-in")
            }
            if draft.step == .reminder, !draft.submitted {
                quiet("Not now", id: "setup-reminders-no") {
                    guard takeTransition() else { return }
                    commit(form)
                }
            }
        }
        .padding(.bottom, draft.step == .welcome || draft.step == .reminder || draft.step == .demo ? 0 : 12)
    }
    private func quiet(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 48 * zoom).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(draft.step == .demo ? SetupStage.ink : look.text)
        .disabled(pageBlocked || currentOwner == nil)
        .accessibilityIdentifier(id)
    }
    private var footerID: String {
        switch draft.step {
        case .welcome: return "onboarding-continue"
        case .reminder: return "setup-reminders-yes"
        default: return "setup-continue"
        }
    }
    private var footerTitle: String {
        if waitingForPreflight || saving || completed || askingReminders { return "One moment…" }
        if draft.submitted { return "Try again" }
        switch draft.step {
        case .welcome: return "Let’s go!"
        case .reminder: return "Turn on reminders"
        default: return "Next"
        }
    }
    private func footerEnabled(_ form: NativeSetupForm) -> Bool {
        guard currentOwner != nil, !loading, !saving, !completed, !waitingForPreflight, !askingReminders else { return false }
        return draft.submitted || draft.step == .reminder || draft.canContinue(in: form)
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
        #if DEBUG
        if picture != nil { return }
        #endif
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
        forward = true
        _ = draft.skipCurrent(in: form)
    }
    private func back() {
        guard let form, takeTransition() else { return }
        waitingForPreflight = false
        forward = false
        _ = draft.back(in: form)
    }
    private func advance(_ form: NativeSetupForm) {
        guard !transitioning, footerEnabled(form) else { return }
        if draft.submitted { commit(form); return }
        guard takeTransition() else { return }
        forward = true
        if draft.step == .ready {
            if preflight.busy { waitingForPreflight = true }
            else { leaveReady(form) }
            return
        }
        _ = draft.next(in: form)
    }
    private func offersReminders(_ form: NativeSetupForm) -> Bool {
        reminders?.canOfferPracticeReminders == true && form.orderedSteps(reminders: true).contains(.reminder)
    }
    private func leaveReady(_ form: NativeSetupForm) {
        guard currentOwner != nil, draft.step == .ready, !saving, !draft.submitted else { return }
        if offersReminders(form) { _ = draft.next(in: form, reminders: true) }
        else { commit(form) }
    }
    /// The parent's own tap opens iOS's question. Every answer goes on.
    private func askReminders(_ form: NativeSetupForm) {
        if draft.submitted { commit(form); return }
        guard takeTransition(), let reminders, let captured = currentOwner else { return }
        let token = generation
        askingReminders = true
        Task { @MainActor in
            await reminders.enablePracticeReminders()
            guard live(token, owner: captured) else { return }
            askingReminders = false
            commit(form)
        }
    }

    private func entered(_ step: NativeSetupDraft.Step, form: NativeSetupForm) {
        guard let captured = currentOwner else { return }
        focusedField = nil
        #if DEBUG
        if picture != nil { return }
        #endif
        if step == .demo {
            let sound = draft.mode == "speech" ? draft.focusSounds.first ?? "M" : "M"
            taste.open { [records] in
                try await records.read(.arcadeCheckpoint, input: .init(sound: sound, game: "slice", card: 0))
            }
        }
        if step == .ready, !draft.submitted {
            startPreflight(form, owner: captured)
            checkTrial(form, owner: captured) // again only if the first got no answer
        }
    }
    private func checkTrial(_ form: NativeSetupForm, owner captured: NativeFamilyChildID) {
        guard form.showSales, priceFollows, !draft.submitted, let probe = makeStoreProbe?(captured) else { return }
        Task { await probe.checkTrial() }
    }
    private func startPreflight(_ form: NativeSetupForm, owner captured: NativeFamilyChildID) {
        guard !draft.submitted else { return }
        let scope = NativeFamilyState.scope(of: captured)
        let probe = form.showSales && priceFollows ? makeStoreProbe?(captured) : nil
        preflight.start(owner: scope, eligiblePath: form.showSales && priceFollows,
            ownership: { await probe?.checkOwnership() })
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
            var value: NativeSetupForm = try await records.read(.setupForm, input: .init(rewalk: rewalk))
            #if DEBUG
            if let picture {
                value = NativeSetupForm(sounds: value.sounds, showSales: true, askQuestions: true, showTherapistLogin: true)
                var sample = value.initialDraft
                sample.name = "Milo"; sample.age = "6"; sample.focusSounds = ["R"]; sample.hard = "bored"
                sample.step = NativeSetupDraft.Step(rawValue: picture) ?? .demo
                try Task.checkCancellation()
                owner = captured; preparingOwner = nil; form = value; draft = sample; loading = false
                taste.show(picture == "heard" ? .heard : .waiting, text: "rrrr")
                return
            }
            #endif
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
            checkTrial(value, owner: captured)
            entered(restored.step, form: value)
        } catch {
            guard !Task.isCancelled, visible, loadToken == token else { return }
            loading = false; preparingOwner = nil
            message = "Sona couldn’t open this setup. Try again."
        }
    }
    private func cancelPresentation() {
        transitionTask?.cancel(); transitionTask = nil
        waitingForPreflight = false
        preflight.reset(); focusedField = nil
    }
    private func invalidateOwner() {
        generation = UUID(); loadToken = UUID()
        cancelPresentation(); saveTask?.cancel(); reloadTask?.cancel()
        owner = nil; preparingOwner = nil; form = nil; draft = NativeSetupDraft()
        loading = false; saving = false; completed = false; transitioning = false
        tapGate = NativeSetupTapGate()
        message = ""; askingReminders = false; taste.close()
    }
    private func leaveView() {
        visible = false; generation = UUID(); loadToken = UUID(); taste.close()
        cancelPresentation(); reloadTask?.cancel()
        // A successful atomic save can remove this view before its parent
        // finishes the post-save handoff. Do not cancel that parent operation.
    }
}
