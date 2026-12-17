import Combine
import SwiftUI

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
    private(set) var score = 0
    private let id = UUID()
    private let game: NativeGame
    private let ledger: ArcadeLedger
    private let isCurrent: () -> Bool
    private let credit: (GameSayingCredit) async throws -> Bool
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var seen: [UUID: Int] = [:]
    @Published private(set) var volume: Float?
    var total: Int { 5 + liveReps }

    lazy var ear = NativeArcadePowerController(isCurrent: { [weak self] in
        guard let self else { return false }
        return self.isCurrent() && self.state != .results && self.state != .leaving
    }, credit: { [weak self] saying in
        guard let self, self.state == .playing, self.isCurrent(), saying.gameID == self.game.shippingID,
              self.seen[saying.gateID, default: 0] < saying.sequence else { return }
        self.seen[saying.gateID] = saying.sequence
        guard try await self.credit(saying), self.isCurrent(), let ticket = self.ticket else { return }
        self.liveReps += 1
        self.ledger.update(ticket, reps: self.total)
        if self.state == .playing { self.pace.boost() }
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
            guard isCurrent(), !Task.isCancelled, state != .results, state != .leaving else { return }
            guard selection.isSupported, selection.gameID == game.shippingID else { loadFailed = true; return }
            volume = selection.volume
            ear.install(selection)
            if state == .playing { ear.poll(playing: true) }
        } catch { if !Task.isCancelled { loadFailed = true } }
    }

    func observe(_ board: NativeArcadePowerBoard) {
        guard isCurrent(), state == .playing || state == .ready else { return }
        score = max(score, board.score)
        guard state == .ready, board.playing else { return }
        ticket = ledger.start(game: game.shippingID, id: id, day: ArcadeCalendar.day())
        state = .playing
        pace.advance(to: now, active: true)
        ear.poll(playing: true)
    }

    func tick() {
        if state == .playing && isCurrent() { pace.advance(to: now, active: true) }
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
    let gentle: Bool
    private let load: () async throws -> NativeArcadeCheckpointSelection
    private let onFinish: (Bool) -> Void
    private let onReplay: () -> Void
    private let onExit: () -> Void
    private let board: (@escaping () -> Void, @escaping () -> Void) -> Content
    @StateObject private var run: ArcadeSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.arcadeRoundContext) private var round
    @State private var loadAttempt = 0
    private let clock = Timer.publish(every: 1.0 / 20, on: .main, in: .common).autoconnect()

    init(game: NativeGame, ledger: ArcadeLedger, gentle: Bool,
         isCurrent: @escaping () -> Bool,
         load: @escaping () async throws -> NativeArcadeCheckpointSelection,
         credit: @escaping (GameSayingCredit) async throws -> Bool, onFinish: @escaping (Bool) -> Void,
         onReplay: @escaping () -> Void, onExit: @escaping () -> Void,
         @ViewBuilder board: @escaping (@escaping () -> Void, @escaping () -> Void) -> Content) {
        self.game = game; self.ledger = ledger; self.gentle = gentle
        self.load = load; self.onFinish = onFinish; self.onReplay = onReplay; self.onExit = onExit
        self.board = board
        _run = StateObject(wrappedValue: ArcadeSession(game: game, ledger: ledger, isCurrent: isCurrent, credit: credit))
    }

    private var active: Bool {
        scenePhase == .active && (run.state == .playing || run.state == .ready)
    }
    private var effect: NativeArcadePowerEffect {
        NativeArcadePowerEffect(speed: active ? (game == .dino ? 1 : run.pace.speed(gentle: gentle)) : 0,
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
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        ArcadeMicrophoneBar(ear: run.ear, run: run, dino: game == .dino,
                                            retry: { loadAttempt += 1 })
                            .disabled(!active)
                    }
                    .onPreferenceChange(NativeArcadePowerBoardPreference.self) { report in
                        if let report, scenePhase == .active { run.observe(report) }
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
                Text("\(run.total) reps").font(.headline)
                Button("Resume") { run.resume() }.buttonStyle(RoundActionStyle())
                Button("Back to games") { run.leave(onExit) }.frame(minHeight: 44)
            }
            .foregroundStyle(SonaPalette.ink)
            .padding(24).frame(maxWidth: 360)
            .background(SonaPalette.paper, in: RoundedRectangle(cornerRadius: 28)).padding()
        }
    }

    private var unit: String {
        switch game {
        case .sprint: return "stars caught"
        case .rise: return "blocks pushed"
        case .glide: return "gates in a row"
        case .tiles: return "notes in a row"
        case .slice: return "fruit in a row"
        default: return "bones found"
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
                    Text("5 to start · \(run.liveReps) while playing").font(.subheadline.bold())
                    Divider().padding(.vertical, 6)
                    Text("\(count) \(unit)").font(.title3.bold())
                    if game != .dino { Text("Best ever · \(best)").font(.subheadline) }
                }.padding(20).frame(maxWidth: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24))
                if let ticket = run.ticket, let number = ticket.number {
                    Text("Try \(number) of 2 · Best \(ledger.board(ticket.day).best(game.shippingID)) reps")
                        .font(.headline)
                } else {
                    Text("Practice round · Your reps still count toward your streak.")
                }
                Button(left > 0 ? "Play again" : "Play for practice") { run.leave(onReplay) }
                    .buttonStyle(RoundActionStyle())
                Button("Back to games") { run.leave(onExit) }.frame(minHeight: 44)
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
    let dino: Bool
    let retry: () -> Void

    private var active: Bool { run.pace.remaining > 0 }
    private var text: String {
        if run.loadFailed || ear.phase == .unavailable { return "Retry microphone" }
        if run.state == .ready { return "Charged up! Make your first move." }
        if active { return dino ? "Big brush!" : "Slow motion!" }
        if ear.title.isEmpty || ear.phase != .listening { return "Getting ready…" }
        return dino ? "Say \(ear.title) to brush more" : "Say \(ear.title) to slow down"
    }
    var body: some View {
        HStack(spacing: 10) {
            Button(action: run.pause) {
                Image(systemName: "pause.fill").frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: Circle())
            }.accessibilityLabel("Pause game")
            if run.loadFailed || ear.phase == .unavailable {
                Button { if run.loadFailed { retry() } else { ear.retry() } } label: {
                    Label(text, systemImage: "mic.slash.fill").frame(minHeight: 44)
                }
            } else {
                Image(systemName: ear.phase == .listening ? "mic.fill" : "mic")
                    .accessibilityLabel(ear.phase == .listening ? "Listening" : "Microphone idle")
                VStack(alignment: .leading, spacing: 5) {
                    Text(text).font(.system(.subheadline, design: .rounded).bold())
                        .minimumScaleFactor(0.8).lineLimit(2)
                    GeometryReader { g in
                        Capsule().fill(.white.opacity(0.2))
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color.yellow)
                                    .frame(width: g.size.width * CGFloat(run.pace.remaining))
                            }
                    }.frame(height: 5).accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
            Text("\(run.total)").monospacedDigit().font(.headline)
                .accessibilityLabel("\(run.total) reps")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14).padding(.vertical, 6)
        .foregroundStyle(.white)
        .background(active ? Color(red: 0.01, green: 0.39, blue: 0.39) : Color(red: 0.13, green: 0.12, blue: 0.25))
        .onChange(of: ear.phase) { if $0 == .interrupted { run.pause() } }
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
