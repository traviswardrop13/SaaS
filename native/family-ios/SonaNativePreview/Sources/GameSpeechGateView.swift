import SwiftUI
import SonaSpeechCore

/// Inline overlay: the host retains its gameplay scene and controls dismissal.
/// This gate cannot give a move or a saying through a tap or elapsed time.
@MainActor struct GameSpeechGateView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model: GameSpeechGateController
    private let markedWord: AttributedString
    private let onExit: @MainActor () -> Void
    private let isOptionalHelp: Bool

    init(plan: GameSpeechGatePlan?, markedWord: AttributedString,
         isCurrent: @escaping @MainActor () -> Bool,
         creditPlayRep: @escaping @MainActor (GameSayingCredit) async throws -> Void,
         onEarnedMove: @escaping @MainActor () -> Void,
         onExit: @escaping @MainActor () -> Void,
         onOptionalReturn: (@MainActor () -> Void)? = nil,
         acousticCarry: GameSpeechAcousticCarry? = nil,
         provider: GameSpeechPromptProviding? = nil) {
        _model = StateObject(wrappedValue: GameSpeechGateController(
            plan: plan, isCurrent: isCurrent, creditPlayRep: creditPlayRep, onEarnedMove: onEarnedMove, onOptionalReturn: onOptionalReturn, acousticCarry: acousticCarry, provider: provider))
        self.markedWord = markedWord
        self.onExit = onExit; self.isOptionalHelp = onOptionalReturn != nil
    }

    var body: some View {
        GeometryReader { geometry in
            if let plan = model.plan, plan.isSupported, !isOptionalHelp,
               ![.retry, .paused, .unavailable].contains(model.phase),
               !typeSize.isAccessibilitySize, geometry.size.height >= 455 {
                WordTurnPanel(word: plan.word, marked: markedWord, emoji: plan.emoji ?? "",
                    echo: echoArt, status: model.status, heard: model.sayings, required: plan.sayTimes,
                    listening: model.listeningReady && model.phase == .listening,
                    canReplay: ![.ready, .permission, .preparing, .saving, .earned, .closed].contains(model.phase),
                    canPause: ![.ready, .earned, .closed].contains(model.phase),
                    reward: VoicePower.guide[plan.gameID]?.name,
                    close: { Task { await model.close(); onExit() } },
                    pause: { model.pause() }, replay: { model.hearAgain() })
            } else {
                expandedGate
            }
        }
        .preferredColorScheme(.light)
        .onAppear { if scenePhase == .active && model.phase == .ready { model.startAfterConsent() } }
        .onChange(of: scenePhase) { phase in
            model.setForeground(phase == .active)
            if phase == .active && model.phase == .ready { model.startAfterConsent() }
        }
        .nativeReminderAudioOwner(model) { await $0.close() }
        .onDisappear { Task { await model.close() } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game-speech-gate")
    }

    private var expandedGate: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Button { Task { await model.close(); onExit() } } label: {
                            Image(systemName: "xmark").font(.body.weight(.bold))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Leave game")
                        .accessibilityIdentifier("game-speech-close")
                        Spacer()
                        if !isOptionalHelp, let id = model.plan?.gameID, let power = VoicePower.guide[id] {
                            HStack(spacing: 7) {
                                VoicePowerSeal(symbol: "bolt.fill", size: 25)
                                Text(power.name)
                                    .font(.system(.headline, design: .rounded).weight(.heavy))
                                    .multilineTextAlignment(.center)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Say and play. " + power.name + ". " + power.effect)
                            .accessibilityIdentifier("voice-power-preview")
                        } else {
                            Text("Say & play").font(.system(.headline, design: .rounded))
                        }
                        Spacer()
                        Button { model.pause() } label: {
                            Image(systemName: "pause.fill").frame(width: 44, height: 44)
                        }
                        .disabled([.ready, .paused, .earned, .closed, .unavailable].contains(model.phase))
                        .accessibilityLabel("Pause")
                        .accessibilityIdentifier("game-speech-pause")
                    }
                    if let id = model.plan?.gameID, let game = NativeGame(rawValue: id == "run" ? "sprint" : id) {
                        GamePracticeArtwork(game: game, echoArt: echoArt, height: geometry.size.height < 600 ? 76 : 110)
                    } else {
                        NativeSetupArtworkImage(path: "/assets/crafted/\(echoArt).webp")
                            .frame(height: geometry.size.height < 600 ? 92 : 134).accessibilityHidden(true)
                    }
                    if let plan = model.plan, plan.isSupported, model.phase != .unavailable {
                        VStack(spacing: 12) {
                            if let emoji = plan.emoji, !emoji.isEmpty {
                                DiscoveryWordPicture(word: plan.word, emoji: emoji, size: 66).accessibilityHidden(true)
                            }
                            Text(markedWord)
                                .font(.system(size: plan.word.count > 14 ? 32 : 44, weight: .heavy, design: .rounded))
                                .multilineTextAlignment(.center)
                                .accessibilityIdentifier("game-speech-word")
                            if plan.sayTimes > 1 {
                                HStack(spacing: 12) {
                                    ForEach(0..<plan.sayTimes, id: \.self) { index in
                                        Image(systemName: index < model.sayings ? "checkmark.circle.fill" : "circle")
                                            .font(.title2).foregroundStyle(teal)
                                    }
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("\(model.sayings) of \(plan.sayTimes) sayings heard")
                                .accessibilityIdentifier("game-speech-count")
                                Text("Say it \(plan.sayTimes) times").font(.subheadline.weight(.semibold))
                            }
                        }
                        .padding(20).frame(maxWidth: .infinity)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 25))
                    }
                    Text(model.status).font(.system(.headline, design: .rounded))
                        .multilineTextAlignment(.center).frame(minHeight: 26)
                        .accessibilityIdentifier("game-speech-status")
                    controls
                    if isOptionalHelp {
                        Button("Back to the game") { model.returnToMove() }
                            .font(.system(.body, design: .rounded).weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .accessibilityIdentifier("game-speech-help-back")
                    }
                }
                .padding(20).frame(maxWidth: 440)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
        .foregroundStyle(Color(red: 0.15, green: 0.14, blue: 0.22))
        .background(Color(red: 1, green: 0.96, blue: 0.91).ignoresSafeArea())
    }

    @ViewBuilder private var controls: some View {
        switch model.phase {
        case .ready:
            EmptyView()
        case .paused:
            action("Resume", symbol: "play.fill") { model.startAfterConsent() }
                .accessibilityIdentifier("game-speech-resume")
        case .retry:
            action("Try again", symbol: "mic.fill") { model.startAfterConsent() }
                .accessibilityIdentifier("game-speech-retry")
            Button("Hear it") { model.hearAgain() }.frame(minHeight: 44)
                .accessibilityIdentifier("game-speech-replay")
        case .unavailable:
            if let issue = model.audioIssue {
                Text(issue.help).font(.body).multilineTextAlignment(.center)
                action("Try again", symbol: "mic.fill") { model.startAfterConsent() }
                    .accessibilityIdentifier("game-speech-audio-retry")
                Button("Back to games") { Task { await model.close(); onExit() } }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("game-speech-unavailable-exit")
            } else {
                action("Back to games", symbol: "arrow.backward") { Task { await model.close(); onExit() } }
                    .accessibilityIdentifier("game-speech-unavailable-exit")
            }
        case .earned, .closed:
            EmptyView()
        default:
            action("Hear it", symbol: "speaker.wave.2.fill") { model.hearAgain() }
                .disabled([.permission, .preparing, .saving].contains(model.phase))
                .accessibilityIdentifier("game-speech-replay")
        }
    }

    private var echoArt: String {
        switch model.phase {
        case .speaking: return "echo-talk"
        case .listening, .gap: return "echo-listen"
        case .checking, .retry, .paused: return "echo-think"
        case .earned: return "echo-cheer"
        default: return "echo-welcome"
        }
    }
    private var teal: Color { Color(red: 0.067, green: 0.498, blue: 0.518) }
    private func action(_ title: String, symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol).font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50).padding(.horizontal, 12)
                .foregroundStyle(.white).background(teal, in: RoundedRectangle(cornerRadius: 17))
        }.buttonStyle(.plain)
    }
}
