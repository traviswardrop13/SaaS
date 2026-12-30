import Combine
import SwiftUI

/// The prize after Today's story. It is the ordinary game, but the story was
/// its warm-up: it opens without a charge-up and never spends a ranked try.
private struct StoryRewardKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var storyReward: Bool {
        get { self[StoryRewardKey.self] }
        set { self[StoryRewardKey.self] = newValue }
    }
}

/// Lifetime of the actual board, independent of SwiftUI body evaluations.
/// Navigation, a loss, or a profile change terminates the listener before a
/// subsequent charge can take ownership of the microphone.
@MainActor private final class ArcadeSession: ObservableObject {
    enum State: Equatable { case ready, playing, paused, results, leaving }
    @Published private(set) var state = State.ready
    @Published private(set) var pace = ArcadePace()
    @Published private(set) var liveReps = 0
    @Published private(set) var ticket: ArcadeLedger.Ticket?
    @Published private(set) var loadFailed = false
    private var beforePause = State.ready
    @Published private(set) var score = 0
    private var reward = false
    /// When Echo next says the game is getting faster. The first speed-up,
    /// then every other one.
    private var sayAt = ArcadePace.step
    private let id = UUID()
    private let game: NativeGame
    private let ledger: ArcadeLedger
    private let isCurrent: () -> Bool
    private let credit: (GameSayingCredit) async throws -> Bool
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var seen: [UUID: Int] = [:]
    @Published private(set) var volume: Float?
    func repCount(reward: Bool) -> Int {
        // Reading reps were already recorded by the story. A normal arcade
        // launch comes from the five-rep charge, a story's prize starts at zero.
        liveReps + (reward ? 0 : 5)
    }
    var total: Int { repCount(reward: reward) }
    private var canListen: Bool { state == .ready || state == .playing || state == .paused }

    lazy var ear = NativeArcadePowerController(isCurrent: { [weak self] in
        guard let self else { return false }
        return self.isCurrent() && self.canListen
    }, credit: { [weak self] saying in
        guard let self, self.state == .playing, self.isCurrent(), saying.gameID == self.game.shippingID,
              self.seen[saying.gateID, default: 0] < saying.sequence else { return false }
        self.seen[saying.gateID] = saying.sequence
        guard try await self.credit(saying), self.isCurrent(), let ticket = self.ticket else { return false }
        self.liveReps += 1
        self.ledger.update(ticket, reps: self.total)
        guard self.state == .playing else { return false }
        // A repeat refreshes the active boost without taking the mic away again.
        let playCue = self.pace.remaining == 0
        self.pace.boost()
        return playCue
    })

    init(game: NativeGame, ledger: ArcadeLedger, isCurrent: @escaping () -> Bool,
         credit: @escaping (GameSayingCredit) async throws -> Bool) {
        self.game = game
        self.ledger = ledger
        self.isCurrent = isCurrent
        self.credit = credit
    }

    func install(_ load: () async throws -> NativeArcadeCheckpointSelection) async {
        loadFailed = false
        do {
            let selection = try await load()
            guard isCurrent(), !Task.isCancelled, canListen else { return }
            guard selection.isSupported, selection.gameID == game.shippingID else { loadFailed = true; return }
            volume = selection.volume
            ear.install(selection)
            if game != .dino { ear.prepareSpeedUp() }
            if state == .playing { ear.poll(playing: true) }
        } catch { if !Task.isCancelled { loadFailed = true } }
    }

    func observe(_ board: NativeArcadePowerBoard, reward: Bool = false) {
        guard isCurrent(), state == .playing || state == .ready else { return }
        if state == .ready {
            guard board.playing else { return }
            self.reward = reward
            let day = ArcadeCalendar.day()
            // A story's prize is an unranked run even with two tries left.
            ticket = reward
                ? ArcadeLedger.Ticket(id: id, day: day, game: game.shippingID, number: nil)
                : ledger.start(game: game.shippingID, id: id, day: day)
            state = .playing
            pace.advance(to: now, active: true)
            ear.poll(playing: true)
        }
        if board.score > score { score = board.score }
    }

    func tick() {
        guard state == .playing, isCurrent() else { return }
        pace.advance(to: now, active: true)
        // Never while the child's sound is slowing the game: "getting faster"
        // would be untrue. It waits for the slowdown to finish.
        guard game != .dino, pace.climbing, pace.elapsed >= sayAt else { return }
        guard ear.speedUpReady else {
            // A line that loads late must not say "getting faster" long after
            // the game sped up. Once that moment has passed, keep it for the
            // next speed-up.
            ear.prepareSpeedUp()
            if !pace.steppedUp { sayAt = Double(pace.steps + 1) * ArcadePace.step }
            return
        }
        if pace.remaining == 0, ear.saySpeedUp() {
            sayAt = Double(pace.steps + 2) * ArcadePace.step
        }
    }

    func pause() {
        guard state == .playing || state == .ready else { return }
        beforePause = state
        state = .paused
        pace.advance(to: now, active: false)
        ear.cancel()
    }

    func resume() {
        guard state == .paused, isCurrent() else { return }
        state = beforePause
        if state == .playing { tick(); ear.poll(playing: true) }
    }

    func finish(_ action: () -> Void) {
        guard state == .playing, isCurrent() else { return }
        state = .results
        ear.cancel()
        action()
    }

    func leave(_ action: @escaping () -> Void) {
        guard state != .leaving else { return }
        let previous = state
        state = .leaving
        ear.cancel()
        Task {
            await ear.interrupt()
            guard isCurrent() else { return }
            action()
            // A failed reload leaves a working Back button on the old result.
            if previous == .results { state = .results }
        }
    }
}

@MainActor struct NativeGuidedArcadeView<Content: View>: View {
    let game: NativeGame
    let ledger: ArcadeLedger
    private let load: () async throws -> NativeArcadeCheckpointSelection
    private let onFinish: (Bool) -> Void
    private let onReplay: () -> Void
    private let onExit: () -> Void
    private let board: (@escaping () -> Void, @escaping () -> Void) -> Content
    @StateObject private var run: ArcadeSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.arcadeRoundContext) private var round
    @Environment(\.storyReward) private var reward
    @State private var loadAttempt = 0
    private let clock = Timer.publish(every: 1.0 / 20, on: .main, in: .common).autoconnect()

    init(game: NativeGame, ledger: ArcadeLedger,
         isCurrent: @escaping () -> Bool,
         load: @escaping () async throws -> NativeArcadeCheckpointSelection,
         credit: @escaping (GameSayingCredit) async throws -> Bool, onFinish: @escaping (Bool) -> Void,
         onReplay: @escaping () -> Void, onExit: @escaping () -> Void,
         @ViewBuilder board: @escaping (@escaping () -> Void, @escaping () -> Void) -> Content) {
        self.game = game; self.ledger = ledger
        self.load = load; self.onFinish = onFinish; self.onReplay = onReplay; self.onExit = onExit
        self.board = board
        _run = StateObject(wrappedValue: ArcadeSession(game: game, ledger: ledger, isCurrent: isCurrent, credit: credit))
    }

    private var active: Bool {
        scenePhase == .active && (run.state == .playing || run.state == .ready)
    }
    private var effect: NativeArcadePowerEffect {
        NativeArcadePowerEffect(speed: active ? (game == .dino ? 1 : run.pace.speed) : 0,
            revision: run.liveReps, live: true, slowing: run.pace.remaining > 0,
            effectsVolume: run.volume, boostStrength: run.pace.help)
    }

    var body: some View {
        ZStack {
            if run.state == .results {
                result
            } else {
                board({ run.finish { onFinish(true) } }, { run.finish { onFinish(false) } })
                    .environment(\.guidedArcadeExit, { run.leave(onExit) })
                    .environment(\.arcadePowerEffect, effect)
                    .environment(\.willPlayArcadeGameAudio, { run.ear.willPlayGameAudio(duration: $0) })
                    .environment(\.mayPlayArcadeCue, { run.ear.mayPlayCue(duration: $0, minor: $1) })
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        ArcadeMicrophoneBar(ear: run.ear, run: run, game: game, reward: reward,
                                            retry: { loadAttempt += 1 })
                            .disabled(!active)
                    }
                    .onPreferenceChange(NativeArcadePowerBoardPreference.self) { report in
                        if let report, scenePhase == .active { run.observe(report, reward: reward) }
                    }
                if run.state == .paused { paused }
            }
        }
        .onReceive(clock) { _ in if active { run.tick() } }
        .onChange(of: scenePhase) { if $0 != .active { run.pause() } }
        .task(id: loadAttempt) { await run.install(load) }
        .nativeReminderAudioOwner(run.ear) { await $0.interrupt() }
        .onDisappear { run.ear.cancel() }
    }

    private var paused: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("Taking a break").font(.title2.bold())
                Text("\(run.repCount(reward: reward)) reps").font(.headline)
                Button("Resume") { run.resume() }.buttonStyle(RoundActionStyle())
                Button(reward ? "Back to Home" : "Back to games") { run.leave(onExit) }.frame(minHeight: 44)
            }
            .foregroundStyle(SonaPalette.ink)
            .padding(24).frame(maxWidth: 360)
            .background(SonaPalette.paper, in: RoundedRectangle(cornerRadius: 28)).padding()
        }
    }

    private var result: some View {
        let count = game == .dino ? 8 : max(run.score, round?.record?.roundBest ?? 0)
        let best = max(count, round?.startingBest ?? 0)
        let today = ledger.board(ArcadeCalendar.day())
        let left = today.left(game.shippingID)
        return ScrollView {
            VStack(spacing: 16) {
                Image("echo-cheer").resizable().scaledToFit().frame(height: 124).accessibilityHidden(true)
                Text(game == .dino ? "Dinosaur found!" : "Great effort!")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                VStack(spacing: 6) {
                    Text("\(run.total) reps").font(.system(size: 44, weight: .black, design: .rounded))
                        .foregroundStyle(SonaPalette.teal)
                    if !reward { Text("5 to start · \(run.liveReps) while playing").font(.subheadline.bold()) }
                    Divider().padding(.vertical, 6)
                    Text("\(count) \(game.scoreUnit)").font(.title3.bold())
                    if round?.record != nil { Text("Best ever · \(best)").font(.subheadline) }
                }.padding(20).frame(maxWidth: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24))
                if !reward, today.best(game.shippingID) > 0 {
                    Text("Best today: \(today.best(game.shippingID))").font(.headline)
                }
                if !reward, run.ticket?.number == nil {
                    Text("Practice round · Your reps still count toward your streak.")
                }
                Button(reward || left > 0 ? "Play again" : "Play for practice") { run.leave(onReplay) }
                    .buttonStyle(RoundActionStyle())
                Button(reward ? "Back to Home" : "Back to games") { run.leave(onExit) }.frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(SonaPalette.ink).padding(22)
            .frame(maxWidth: 460).frame(maxWidth: .infinity)
        }
        .background(SonaPalette.paper.ignoresSafeArea())
        .task { await round?.record?.flush() }
    }
}

@MainActor private struct ArcadeMicrophoneBar: View {
    @ObservedObject var ear: NativeArcadePowerController
    @ObservedObject var run: ArcadeSession
    let game: NativeGame
    private var dino: Bool { game == .dino }
    let reward: Bool
    let retry: () -> Void

    private var active: Bool { run.pace.remaining > 0 }
    private var text: String {
        if run.loadFailed || ear.phase == .unavailable { return "Retry microphone" }
        if run.state == .ready { return reward ? "Make your first move!" : "Charged up! Make your first move." }
        if ear.talking { return "It’s getting faster!" }
        if ear.title.isEmpty || ear.phase != .listening { return "Getting ready…" }
        if ear.askAgain { return "One more time! Say \(ear.title)" }
        if !dino && !active && run.pace.steppedUp { return "Faster! Say \(ear.title) to slow down" }
        switch game {
        case .dino: return "Say \(ear.title) to brush more"
        case .bubbles: return "Say \(ear.title) to slow the bubbles"
        case .feed: return "Say \(ear.title) to slow the plates"
        case .soccer: return "Say \(ear.title) to help your kick"
        case .hoops: return "Say \(ear.title) to help your shot"
        case .stack: return "Say \(ear.title) to slow the block"
        case .train: return "Say \(ear.title) to help you stop"
        default: return "Say \(ear.title) to slow down"
        }
    }
    var body: some View {
        VStack(spacing: 4) {
            microphone
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14).padding(.vertical, 6)
        .foregroundStyle(.white)
        .background(active ? Color(red: 0.01, green: 0.39, blue: 0.39) : Color(red: 0.13, green: 0.12, blue: 0.25))
        .onChange(of: ear.phase) { if $0 == .interrupted { run.pause() } }
    }

    private var boostTarget: String? {
        switch game {
        case .bubbles, .feed, .soccer, .hoops, .stack, .train:
            return ear.title.isEmpty ? nil : ear.title
        default:
            return nil
        }
    }

    private var microphone: some View {
        ArcadeVoiceStrip(
            remaining: run.state == .playing ? run.pace.remaining : 0, dino: dino, target: boostTarget,
            listening: ear.phase == .listening, hearing: ear.hearing, reps: run.repCount(reward: reward),
            instruction: text, pause: run.pause,
            retry: run.loadFailed || ear.phase == .unavailable ? {
                if run.loadFailed { retry() } else { ear.retry() }
            } : nil)
    }
}

// Keep the celebration in the existing control area. A floating overlay
// could hide an approaching obstacle, piano key or fruit.
private struct ArcadeVoiceStrip: View {
    let remaining: Double
    let dino: Bool
    let target: String?
    let listening: Bool
    // The mic glows while a voice is loud enough, so a child can see they are heard.
    let hearing: Bool
    let reps: Int
    let instruction: String
    let pause: () -> Void
    let retry: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Button(action: pause) {
                Image(systemName: "pause.fill").frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: Circle())
            }.accessibilityLabel("Pause game")
            if let retry {
                Button(action: retry) {
                    Label(instruction, systemImage: "mic.slash.fill").frame(minHeight: 44)
                }
            } else {
                Image(systemName: listening ? "mic.fill" : "mic")
                    .frame(width: 34, height: 34)
                    .background(Color(red: 0.07, green: 0.68, blue: 0.67).opacity(listening && hearing ? 1 : 0), in: Circle())
                    .scaleEffect(listening && hearing && !reduceMotion ? 1.15 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hearing)
                    .accessibilityLabel(listening ? "Listening" : "Microphone idle")
                Group {
                    if remaining > 0 {
                        banner.transition(reduceMotion ? .identity : .scale(scale: 0.88).combined(with: .opacity))
                    } else {
                        Text(instruction).font(.system(.subheadline, design: .rounded).bold())
                            .minimumScaleFactor(0.8).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: remaining > 0)
            }
            Spacer(minLength: 0)
            Text("\(reps)").monospacedDigit().font(.headline)
                .accessibilityLabel("\(reps) reps")
        }
    }

    private var banner: some View {
        let ink = Color(red: 0.16, green: 0.12, blue: 0.32)
        return HStack(spacing: 7) {
            Image(systemName: dino ? "paintbrush.fill" : "tortoise.fill")
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Text(dino ? "BIG BRUSH!" : "SLOW-MO!")
                    .font(.system(.title3, design: .rounded).weight(.black))
                    .minimumScaleFactor(0.65).lineLimit(1)
                if let target {
                    Text(target)
                        .font(.system(.footnote, design: .rounded).bold())
                        .minimumScaleFactor(0.7).lineLimit(1)
                }
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 8).padding(.bottom, 5)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(Color(red: 1, green: 0.86, blue: 0.35))
        .overlay(alignment: .bottom) {
            GeometryReader { g in
                Rectangle().fill(ink.opacity(0.15))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(ink)
                            .frame(width: g.size.width * CGFloat(remaining))
                    }
            }
            .frame(height: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dino ? "Big brush active" : (target.map { "Slow motion active. Say \($0) again to keep going." } ?? "Slow motion active"))
        .accessibilityIdentifier("arcade-active-boost")
    }
}

private struct GuidedArcadeRestoredLivesKey: EnvironmentKey {
    static let defaultValue = 0
}
extension EnvironmentValues {
    var guidedArcadeRestoredLives: Int {
        get { self[GuidedArcadeRestoredLivesKey.self] }
        set { self[GuidedArcadeRestoredLivesKey.self] = newValue }
    }
}
