import Combine
import StoreKit
import SwiftUI

/// The prize after Today's story. It is the ordinary game, but the story was
/// its warm-up: it opens without a charge-up and keeps no score.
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
    /// Moves twenty times a second. Publish only what changes the picture, or
    /// the whole board is rebuilt that often and the game stutters.
    private(set) var pace = ArcadePace() { didSet { show() } }
    @Published private(set) var speed = ArcadePace.start
    @Published private(set) var slowing = false
    @Published private(set) var boostStrength = 0.0
    let meter = ArcadeMeter()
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
        if game == .dino { speed = 1 }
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
            // Open the microphone now, not at the child's first tap, where it
            // froze the board. Nothing counts until the game has started.
            if state == .playing || state == .ready { ear.poll(playing: true) }
        } catch { if !Task.isCancelled { loadFailed = true } }
    }

    func observe(_ board: NativeArcadePowerBoard, reward: Bool = false) {
        guard isCurrent(), state == .playing || state == .ready else { return }
        if state == .ready {
            guard board.playing else { return }
            self.reward = reward
            let day = ArcadeCalendar.day()
            // A story's prize is not kept as a saved run.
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

    private func show() {
        let next = game == .dino ? 1 : pace.speed
        if abs(next - speed) >= 0.01 { speed = next }
        if (pace.remaining > 0) != slowing { slowing = pace.remaining > 0 }
        let help = (pace.help * 20).rounded() / 20
        if help != boostStrength { boostStrength = help }
        meter.show(remaining: pace.remaining, faster: game != .dino && pace.steppedUp)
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
        if state == .playing { tick() }
        ear.poll(playing: true)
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

/// The parts that move all the time. Only the small banner watches this.
@MainActor private final class ArcadeMeter: ObservableObject {
    @Published private(set) var remaining = 0.0
    @Published private(set) var faster = false
    func show(remaining next: Double, faster: Bool) {
        let step = (next * 40).rounded(.up) / 40
        if step != remaining { remaining = step }
        if faster != self.faster { self.faster = faster }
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
    @State private var reviewOffered = false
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
        NativeArcadePowerEffect(speed: active ? run.speed : 0,
            revision: run.liveReps, live: true, slowing: run.slowing,
            effectsVolume: run.volume.map { $0 * NativeArcadePowerController.gameShare },
            boostStrength: run.boostStrength)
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
                    .environment(\.mayPlayArcadeCue, { run.ear.mayPlayCue(duration: $0) })
                    .environment(\.arcadePause, { run.pause() })
                    .environment(\.arcadeBanner, AnyView(ArcadeVoiceBanner(ear: run.ear, run: run, meter: run.meter, game: game,
                                                                          retry: { loadAttempt += 1 })))
                    .background(ArcadeEarWatcher(ear: run.ear) { run.pause() })
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .onPreferenceChange(NativeArcadePowerBoardPreference.self) { report in
                        if let report, scenePhase == .active { run.observe(report, reward: reward) }
                    }
                if run.state == .paused { paused }
            }
        }
        .onReceive(clock) { _ in if active { run.tick() } }
        .onChange(of: scenePhase) { if $0 != .active { run.pause() } }
        .task(id: loadAttempt) {
            #if DEBUG
            // No microphone, so no permission question over the picture.
            if ArcadePicture.posing { if ArcadePicture.paused { run.pause() }; return }
            #endif
            await run.install(load)
        }
        .nativeReminderAudioOwner(run.ear) { await $0.interrupt() }
        .onDisappear { run.ear.cancel() }
    }

    private var paused: some View {
        ArcadePauseCard(title: game.title, reps: run.repCount(reward: reward),
                        exitLabel: reward ? "Back to Home" : "Back to games",
                        resume: { run.resume() }, exit: { run.leave(onExit) })
    }

    /// One big number: how many times the child said their sound. No ranks, no
    /// tries left, no other scores (Travis, 31 Dec 2026).
    private var result: some View {
        let said = run.total, sound = run.ear.title
        return ScrollView {
            VStack(spacing: 18) {
                Image("echo-cheer").resizable().scaledToFit().frame(height: 170).accessibilityHidden(true)
                Text(game == .dino ? "Dinosaur found!" : "Great job!")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                if said > 0 {
                    VStack(spacing: 2) {
                        Text("\(said)").font(.system(size: 96, weight: .black, design: .rounded))
                            .foregroundStyle(SonaPalette.teal)
                        Text("\(said == 1 ? "time" : "times") you said \(sound.isEmpty ? "your sound" : sound)!")
                            .font(.system(.title3, design: .rounded).weight(.heavy))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("arcade-result-count")
                }
                Button("Play again") { run.leave(onReplay) }
                    .buttonStyle(RoundActionStyle()).padding(.top, 8)
                Button(reward ? "Back to Home" : "Back to games") { run.leave(onExit) }.frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(SonaPalette.ink).padding(22)
            .frame(maxWidth: 460).frame(maxWidth: .infinity)
        }
        .background(SonaPalette.paper.ignoresSafeArea())
        .task { await round?.record?.flush() }
        .background(ReviewPrompt(offered: $reviewOffered))
    }
}

/// Apple's own review prompt, over the results of the first finished game.
private struct ReviewPrompt: View {
    @Binding var offered: Bool

    var body: some View {
        if #available(iOS 16, *) {
            ReviewRequest(offered: $offered)
        } else {
            Color.clear.task {
                await askForReview(offered: $offered) { SKStoreReviewController.requestReview(in: $0) }
            }
        }
    }
}

// Its own view because a view that also runs on iOS 15 cannot hold this
// environment value.
@available(iOS 16, *) private struct ReviewRequest: View {
    @Environment(\.requestReview) private var requestReview
    @Binding var offered: Bool

    var body: some View {
        Color.clear.task { await askForReview(offered: $offered) { _ in requestReview() } }
    }
}

/// Leaving the results cancels the wait, and nothing is asked or saved: the
/// next finished game tries again. `offered` belongs to the whole game, because
/// "Play again" puts the old results back for a moment while the new one loads.
@MainActor private func askForReview(offered: Binding<Bool>, request: (UIWindowScene) -> Void) async {
    let gate = ReviewPromptGate()
    guard !offered.wrappedValue, gate.mayAsk else { return }
    offered.wrappedValue = true
    try? await Task.sleep(nanoseconds: UInt64(ReviewPromptGate.delay * 1_000_000_000))
    // Apple shows nothing unless the app is in front, so don't spend the one ask.
    guard !Task.isCancelled,
          let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .first(where: { $0.activationState == .foregroundActive }),
          gate.claim() else { return }
    request(scene)
}

/// Pauses the run when a call or another app takes the microphone.
@MainActor private struct ArcadeEarWatcher: View {
    @ObservedObject var ear: NativeArcadePowerController
    let onInterrupt: () -> Void
    var body: some View {
        Color.clear.accessibilityHidden(true)
            .onChange(of: ear.phase) { if $0 == .interrupted { onInterrupt() } }
    }
}

/// One line under the hearts: what to say, and what saying it does.
@MainActor private struct ArcadeVoiceBanner: View {
    @ObservedObject var ear: NativeArcadePowerController
    @ObservedObject var run: ArcadeSession
    @ObservedObject var meter: ArcadeMeter
    let game: NativeGame
    let retry: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var dino: Bool { game == .dino }
    private var broken: Bool { run.loadFailed || ear.phase == .unavailable }

    /// Empty when there is nothing worth covering the board for.
    private var line: (text: String, bright: Bool) {
        #if DEBUG
        if ArcadePicture.posing { return dino ? ("Say rrrr to brush more", false) : ("Say rrrr to slow it down!", true) }
        #endif
        if run.state == .ready {
            // These boards open with their own card about the first move.
            let own: [NativeGame] = [.glide, .rise, .sprint, .slice]
            return (own.contains(game) ? "" : "Make your first move!", false)
        }
        guard !ear.title.isEmpty, ear.phase == .listening else { return ("", false) }
        if ear.askAgain { return ("One more time! Say \(ear.title)", true) }
        if dino { return ("Say \(ear.title) to brush more", false) }
        // Gold for a moment when the game has just sped up.
        return ("Say \(ear.title) to slow it down!", ear.talking || meter.faster)
    }

    var body: some View {
        VStack(spacing: 6) {
            if broken {
                Button { if run.loadFailed { retry() } else { ear.retry() } } label: {
                    ArcadeBannerPill(text: "Retry microphone", symbol: "mic.slash.fill", bright: true).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            } else if run.state == .playing && meter.remaining > 0 {
                ArcadeBannerPill(text: dino ? "BIG BRUSH!" : "SLOW-MO!", symbol: dino ? "paintbrush.fill" : "tortoise.fill",
                                 bright: true, remaining: meter.remaining)
                    .transition(reduceMotion ? .identity : .scale(scale: 0.88).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(dino ? "Big brush active" : "Slow motion active")
                    .accessibilityIdentifier("arcade-active-boost")
            } else if !line.text.isEmpty {
                ArcadeBannerPill(text: line.text, bright: line.bright)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("arcade-voice-line")
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: meter.remaining > 0)
        .frame(maxWidth: 480)
    }
}
