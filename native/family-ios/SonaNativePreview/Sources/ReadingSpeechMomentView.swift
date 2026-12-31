import SwiftUI
import SonaSpeechCore

/// Compact inline reader footer. The host supplies the page and owns actual
/// page/day completion; every way out awaits this owner's microphone cleanup.
@MainActor struct ReadingSpeechMomentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model: ReadingSpeechMomentController
    private let onExit: @MainActor () -> Void
    private let onSkip: (@MainActor () -> Void)?
    private let emphasizedWord: AttributedString?
    /// A book page has its own close button. It asks here, so the microphone
    /// is put away before the reader leaves. nil keeps the Close button below.
    private let closing: Bool?
    init(plan: ReadingSpeechMomentPlan?, isCurrent: @escaping @MainActor () -> Bool,
         creditPlayRep: @escaping @MainActor (GameSayingCredit) async throws -> Void,
         onAdvance: @escaping @MainActor (ReadingSpeechAdvance) -> Void,
         onReadOnly: @escaping @MainActor (ReadingSpeechReadOnlyScope) -> Void,
         onExit: @escaping @MainActor () -> Void,
         onMicrophoneAllowed: @escaping @MainActor () -> Void = {},
         onSkip: (@MainActor () -> Void)? = nil,
         acousticCarry: ReadingSpeechAcousticCarry? = nil,
         voice: GameSpeechNarration? = nil,
         emphasizedWord: AttributedString? = nil, closing: Bool? = nil) {
        _model = StateObject(wrappedValue: ReadingSpeechMomentController(plan: plan,
            isCurrent: isCurrent, creditPlayRep: creditPlayRep, onAdvance: onAdvance,
            onReadOnly: onReadOnly, onMicrophoneAllowed: onMicrophoneAllowed, acousticCarry: acousticCarry, voice: voice))
        self.onExit = onExit; self.onSkip = onSkip; self.emphasizedWord = emphasizedWord
        self.closing = closing
    }
    var body: some View {
        Group {
            if closing != nil { page } else { card }
        }
        .foregroundStyle(Color(red: 0.15, green: 0.14, blue: 0.22))
        .onAppear { model.beginAfterNarration() }
        .onChange(of: scenePhase) { model.setForeground($0 == .active) }
        .nativeReminderAudioOwner(model) { await $0.close() }
        .onDisappear { Task { await model.close() } }
        .onChange(of: closing) { if $0 == true { leave() } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reading-speech-moment")
    }
    private func leave() { Task { await model.close(); onExit() } }

    /// Under a book page: one row and nothing else, so the picture keeps the
    /// screen (Travis, 31 Dec 2026: "once they allow the sound, I want this
    /// bottom stuff to be simpler"). A tap on it does the one useful thing: say
    /// the word again, or listen again after a quiet spell. Words show only
    /// when somebody has to do something. The buttons are the microphone
    /// question's, asked once on a phone, and "Keep reading" with no microphone.
    @ViewBuilder private var page: some View {
        if let plan = model.plan {
            VStack(spacing: 6) {
                if model.phase != .unavailable {
                    BookWordRow(word: emphasizedWord ?? AttributedString(plan.word), spoken: plan.word,
                                status: [.primer, .nudge, .paused].contains(model.phase) ? model.status : "",
                                symbol: symbol, done: model.sayings, total: plan.sayTimes,
                                waitingForTap: waitingForTap, tapLabel: waitingForTap ? "Listen again" : "Hear it",
                                onTap: waitingForTap ? { model.retryAfterTap() } : canHear ? { model.hearAgain() } : nil,
                                onSkip: model.phase == .primer ? nil : onSkip.map { skip in
                                    { Task { await model.close(); skip() } }
                                })
                } else {
                    Text(model.status).font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .multilineTextAlignment(.center).accessibilityIdentifier("reading-speech-status")
                }
                if [.primer, .unavailable].contains(model.phase) { controls }
            }.frame(maxWidth: .infinity)
        }
    }
    private var waitingForTap: Bool { [.nudge, .paused].contains(model.phase) }
    private var canHear: Bool { [.listening, .gap, .opening, .speaking].contains(model.phase) }
    private var symbol: String {
        switch model.phase {
        case .listening, .gap, .nudge, .paused, .primer: return "mic.fill"
        case .heard: return "checkmark"
        case .checking, .saving: return "ellipsis"
        default: return "waveform"
        }
    }

    private var card: some View {
        VStack(spacing: 12) {
            if let plan = model.plan, model.phase != .unavailable {
                let word = Text(emphasizedWord ?? AttributedString(plan.word))
                (Text("Can you say ") + word + Text("?"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.center)
                    .accessibilityLabel("Can you say " + plan.word + "?")
                    .accessibilityIdentifier("reading-speech-word")
                if plan.sayTimes > 1 {
                    HStack(spacing: 9) {
                        ForEach(0..<plan.sayTimes, id: \.self) { index in
                            Image(systemName: index < model.sayings ? "checkmark.circle.fill" : "circle")
                        }
                    }
                    .foregroundStyle(Color(red: 0.067, green: 0.498, blue: 0.518))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(model.sayings) of \(plan.sayTimes) sayings heard")
                    .accessibilityIdentifier("reading-speech-count")
                }
            }
            Text(model.status).font(.system(.subheadline, design: .rounded).weight(.semibold))
                .multilineTextAlignment(.center).accessibilityIdentifier("reading-speech-status")
            controls
            HStack(spacing: 20) {
                if let onSkip, model.phase != .unavailable {
                    Button { Task { await model.close(); onSkip() } } label: {
                        Text("Skip this word").frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityIdentifier("reading-speech-skip")
                }
                Button(action: leave) {
                    Text("Close").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }.accessibilityIdentifier("reading-speech-close")
            }
            .font(.footnote).frame(minHeight: 44)
        }
        .padding(18).frame(maxWidth: .infinity)
        .background(Color(red: 1, green: 0.97, blue: 0.92), in: RoundedRectangle(cornerRadius: 24))
    }
    @ViewBuilder private var controls: some View {
        switch model.phase {
        case .primer:
            HStack {
                Button { model.decline() } label: {
                    Text("Not now").frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("reading-speech-decline")
                primary("Yes", symbol: "mic.fill") { model.allowMicrophone() }
                    .accessibilityIdentifier("reading-speech-allow")
            }
        case .nudge, .paused:
            primary(model.needsToSave ? "Try saving again" : "Tap the mic",
                    symbol: model.needsToSave ? "arrow.clockwise" : "mic.fill") { model.retryAfterTap() }
                .accessibilityIdentifier("reading-speech-retry")
            hearIt
        case .listening, .gap, .opening, .speaking:
            hearIt
        case .unavailable:
            if model.plan?.isSupported == true {
                Text(NativeWordCheckHelp.grownUps).font(.footnote).multilineTextAlignment(.center)
            }
            primary("Keep reading", symbol: "book.fill") { model.keepReading() }
                .accessibilityIdentifier("reading-speech-keep-reading")
        default:
            EmptyView()
        }
    }
    private var hearIt: some View {
        Button("Hear it") { model.hearAgain() }.frame(minHeight: 44)
            .accessibilityIdentifier("reading-speech-replay")
    }
    private func primary(_ title: String, symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol).font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .modifier(EchoAction())
        }.buttonStyle(.plain)
    }
}

/// "Can you say rabbit?" It sits under every book page from the moment the
/// page opens, so it never pops in and moves the picture.
struct BookWordRow: View {
    let word: AttributedString
    let spoken, status, symbol: String
    var done = 0
    var total = 0
    /// The microphone has stopped: the round button turns the app's purple.
    var waitingForTap = false
    var tapLabel = "Hear it"
    var onTap: (() -> Void)?
    /// Keeps Skip's place before it is the child's turn, so the words stay put.
    var keepsSkipPlace = false
    var onSkip: (() -> Void)?

    private let teal = Color(red: 0.067, green: 0.498, blue: 0.518)

    var body: some View {
        HStack(spacing: 11) {
            Button { onTap?() } label: {
                Image(systemName: symbol).font(.system(size: 21, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 48, height: 48).background(waitingForTap ? EchoAction.fill : teal, in: Circle())
            }
            .buttonStyle(.plain).allowsHitTesting(onTap != nil)
            .accessibilityHidden(onTap == nil)
            .accessibilityLabel(tapLabel)
            .accessibilityIdentifier(waitingForTap ? "reading-speech-retry" : "reading-speech-replay")
            VStack(alignment: .leading, spacing: 4) {
                (Text("Can you say ") + Text(word) + Text("?"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Can you say " + spoken + "?")
                    .accessibilityIdentifier("reading-speech-word")
                HStack(spacing: 8) {
                    if total > 1 {
                        HStack(spacing: 6) {
                            ForEach(0..<total, id: \.self) { n in
                                Image(systemName: n < done ? "checkmark.circle.fill" : "circle")
                            }
                        }
                        .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(teal)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(done) of \(total) sayings heard")
                        .accessibilityIdentifier("reading-speech-count")
                    }
                    if !status.isEmpty {
                        Text(status).font(.system(.footnote, design: .rounded).weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("reading-speech-status")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { onTap?() }
            if onSkip != nil || keepsSkipPlace {
                Button { onSkip?() } label: {
                    Text("Skip").font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundStyle(Color(red: 0.35, green: 0.36, blue: 0.42))
                        .frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(onSkip == nil ? 0 : 1).disabled(onSkip == nil).accessibilityHidden(onSkip == nil)
                .accessibilityLabel("Skip this word").accessibilityIdentifier("reading-speech-skip")
            }
        }
        .padding(.leading, 11).padding(.trailing, 6).padding(.vertical, 8)
        .background(Color(red: 0.88, green: 0.96, blue: 0.93), in: RoundedRectangle(cornerRadius: 22))
    }
}
