import AVFoundation
import Combine
import SwiftUI

struct ArcadeRoundView: View {
    let game: NativeGame
    let onRoundFinished: () -> Void
    var stage: Int = 0
    var onLifeLost: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.guidedReplay) private var guidedReplay
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.guidedArcadeRestoredLives) private var restoredLives
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var piano = PianoVoice()
    @State private var round = 0
    @State private var moves = 0
    @State private var lives = NativeArcadeLives()
    @State private var preparedHearts = false

    private var level: Int { arcadeRound?.level ?? 1 }
    private var song: NativeArcadeDifficulty.Song { NativeArcadeDifficulty.songs(level: level)[stage] }
    private var powerBoard: Bool { [.tiles, .stack].contains(game) && onLifeLost != nil }

    private var goal: Int {
        if let progress = speechGameProgress { return progress.count }
        return game == .tiles ? Int.max : NativeArcadeDifficulty.stackGoal(level: level, stage: stage)
    }

    @State private var streak = 0
    @State private var stackCelebrating = false
    @State private var finished = false

    private var musicOrTower: Bool { game == .tiles || game == .stack }

    var body: some View {
        ZStack(alignment: .top) {
            if finished {
                finishCard
            } else {
                board.id(round)
                    .padding(.top, musicOrTower ? 0 : 60)
                    .allowsHitTesting(lives.hearts > 0 && moves < goal)
            }
            if game == .tiles {
                ArcadeRunHeader(symbol: "music.note", count: streak, unit: "best note streak",
                                hearts: lives.hearts, close: close)
            } else {
                ArcadeHUD(game: game, stage: stage, level: level, moves: stackCelebrating ? goal : moves, goal: goal,
                          streak: streak, hearts: powerBoard && moves < goal ? lives.hearts : nil,
                          finale: false, close: close)
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(SonaPalette.ink)
        .background(ArcadeStage(game: game))
        .onPreferenceChange(ArcadeStreakKey.self) { streak = max(streak, $0) }
        .onAppear {
            if !preparedHearts { lives = NativeArcadeLives(startingHearts: startingHearts); preparedHearts = true }
        }
        .onDisappear { piano.stop() }
        .onChange(of: scenePhase) { phase in if phase != .active { piano.stop() } }
        .onChange(of: restoredLives) { _ in lives.restore(at: ProcessInfo.processInfo.systemUptime) }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: powerBoard && !stackCelebrating && moves < goal && lives.hearts > 0 && (game != .tiles || moves > 0),
            fractionComplete: game == .tiles ? nil : Double(moves) / Double(goal),
            hearts: powerBoard ? lives.hearts : nil, score: streak))
    }

    @ViewBuilder
    private var board: some View {
        switch game {
        case .tiles:
            PianoBoard(song: song, move: moves, stage: stage, level: level, running: lives.hearts > 0,
                       piano: piano, hit: { advance() }, skip: { advance(qualifies: false) },
                       miss: { _ = arcadeRound?.record?.recordMove(qualifies: false); return miss() })
        case .stack:
            StackerBoard(stage: stage, level: level, running: lives.hearts > 0, advance: { advance() },
                         onMiss: { _ = arcadeRound?.record?.recordMove(qualifies: false); return miss().outOfHearts },
                         onStackCelebrating: { stackCelebrating = true })
        case .hoops, .soccer:
            TargetBoard(isSoccer: game == .soccer, level: level, goals: moves) { advance() }
        default:
            EmptyView()
        }
    }

    private func advance(qualifies: Bool = true) {
        guard moves < goal, lives.hearts > 0 else { return }
        if qualifies { _ = arcadeRound?.record?.recordMove(qualifies: true) }
        moves += 1
        speechGameProgress?.advance()
        if moves == goal, game != .tiles { finished = true; onRoundFinished() }
    }

    private func miss() -> (lostHeart: Bool, outOfHearts: Bool) {
        guard let onLifeLost else { return (false, false) }
        let lostHeart = lives.miss(at: ProcessInfo.processInfo.systemUptime, protected: power.protectsHearts)
        let outOfHearts = lives.hearts == 0
        if lostHeart && outOfHearts { piano.stop(); onLifeLost() }
        return (lostHeart, outOfHearts)
    }

    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }

    private var finishCard: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image("echo-cheer")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 172)
                    .accessibilityHidden(true)
                Text("You did it!")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .accessibilityIdentifier("arcade-complete")
                Button("Play again") {
                    if let guidedReplay { guidedReplay() }
                    else {
                        moves = 0; round += 1; streak = 0
                        finished = false; stackCelebrating = false
                    }
                }
                    .buttonStyle(RoundActionStyle())
                Button("Back to games", action: close)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .frame(minHeight: 48)
            }
            .padding(20)
            .background(.white, in: RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 20).padding(.top, 76)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct GuidedReplayKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var guidedReplay: (() -> Void)? {
        get { self[GuidedReplayKey.self] }
        set { self[GuidedReplayKey.self] = newValue }
    }
}

/// No course indicator or target to refill in an endless run.
struct ArcadeRunHeader: View {
    let symbol: String
    let count: Int
    let unit: String
    let hearts: Int
    let close: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: close) {
                Image(systemName: "xmark").frame(width: 46, height: 46).background(.white, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to games")
            .accessibilityIdentifier("arcade-close")
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(Color(red: 0.77, green: 0.3, blue: 0.11))
                Text("\(count)").monospacedDigit()
            }
            .padding(.horizontal, 13).frame(height: 44).background(.white, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(unit), \(count)")
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            NativeArcadeHearts(count: hearts)
                .padding(.horizontal, 12).frame(height: 44)
                .background(Color(red: 1, green: 0.98, blue: 0.92), in: Capsule())
                .allowsHitTesting(false)
        }
        .font(.system(size: 19, weight: .heavy, design: .rounded))
        .lineLimit(1).minimumScaleFactor(0.7)
        .foregroundStyle(SonaPalette.ink)
        .shadow(color: .black.opacity(0.16), radius: 4, y: 3)
        .padding(.horizontal, 14).frame(height: 60)
    }
}

struct RoundActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(SonaPalette.teal.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct PianoBoard: View {
    let move: Int
    let running: Bool
    let piano: PianoVoice
    let hit: () -> Void
    let skip: () -> Void
    let miss: () -> (lostHeart: Bool, outOfHearts: Bool)

    @State private var roll: PianoRoll
    @State private var lastTick: TimeInterval?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.arcadeRoundContext) private var round
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.willPlayArcadeGameAudio) private var willPlayAudio
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let timer = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()

    init(song: NativeArcadeDifficulty.Song, move: Int, stage: Int, level: Int, running: Bool,
         piano: PianoVoice, hit: @escaping () -> Void, skip: @escaping () -> Void,
         miss: @escaping () -> (lostHeart: Bool, outOfHearts: Bool)) {
        _roll = State(initialValue: PianoRoll(song: song, stage: stage, level: level))
        self.move = move
        self.running = running
        self.piano = piano
        self.hit = hit
        self.skip = skip
        self.miss = miss
    }

    private var active: Bool { running && scenePhase == .active && power.speed > 0 }
    private var playing: Bool { active }

    var body: some View {
        GeometryReader { geometry in
            let layout = PianoRoll.Layout(geometry.size)
            ZStack {
                PianoKeyboard(roll: roll, reduceMotion: reduceMotion)
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { lane in
                        PianoLane(lane: lane, label: label(lane, layout)) { tap(lane, layout) }
                    }
                }
                .allowsHitTesting(playing)
            }
            .clipped()
            .onReceive(timer) { _ in
                guard active else { lastTick = nil; return }
                let now = ProcessInfo.processInfo.systemUptime
                let delta = now - (lastTick ?? now)
                lastTick = now
                guard roll.tick(delta, layout: layout, power: power, accessible: voiceOver || reduceMotion) != nil else { return }
                let result = miss()
                roll.slip()
                if !result.outOfHearts { skip() }
            }
        }
        .preference(key: ArcadeStreakKey.self, value: roll.longest)
        .onAppear {
            if let record = round?.record { roll.resume(streak: record.currentCount, longest: record.roundBest) }
        }
        .onChange(of: active) { active in
            lastTick = nil
            if !active { piano.stop() }
        }
        .onChange(of: power.suppressesAudio) { if $0 { piano.stop() } }
        .task { await piano.prepare() }
    }

    private func label(_ lane: Int, _ layout: PianoRoll.Layout) -> String {
        let key = "Piano key \(lane + 1)"
        guard let index = roll.ready(in: lane, layout: layout) else { return key }
        let note = roll.notes[index]
        let name = ["C", "D", "E", "F", "G", "A", "B"][note.pitch]
        return "\(key), play \(name) now"
    }

    private func tap(_ lane: Int, _ layout: PianoRoll.Layout) {
        guard playing else { return }
        switch roll.tap(lane, layout: layout, startingBest: round?.startingBest ?? 0) {
        case let .played(pitch):
            sound(pitch)
            hit()
        case .wrong:
            _ = round?.record?.recordMove(qualifies: false)
            sound(PianoSound.thud)
        case .ignored:
            break
        }
    }

    private func sound(_ pitch: Int) {
        let volume = power.effectsVolume ?? 1
        guard volume > 0, !power.suppressesAudio, willPlayAudio(PianoSound.duration(pitch)) else { return }
        piano.play(pitch, volume: volume)
    }
}

private struct PianoLane: View {
    let lane: Int
    let label: String
    let play: () -> Void
    @GestureState private var down = false

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($down) { _, pressed, _ in pressed = true })
            .onChange(of: down) { if $0 { play() } }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(label)
            .accessibilityIdentifier("piano-key-\(lane)")
            .accessibilityAction { play() }
    }
}

@MainActor final class PianoVoice: ObservableObject {
    private var players: [Int: AVAudioPlayer] = [:]

    // Generate the original notes off the UI thread. Preparing the data must
    // not activate or change an audio session while Echo is listening.
    func prepare() async {
        let waves = await Task.detached(priority: .userInitiated) {
            PianoSound.notes.indices.map(PianoSound.wave)
        }.value
        guard !Task.isCancelled else { return }
        for (pitch, wave) in waves.enumerated() where players[pitch] == nil {
            players[pitch] = try? AVAudioPlayer(data: wave)
        }
    }

    func play(_ pitch: Int, volume: Float = 1) {
        guard volume > 0, PianoSound.notes.indices.contains(pitch) else { return }
        do {
            // The live microphone owns the audio session. Changing category here
            // tears down input each time a key is struck.
            if players[pitch] == nil { players[pitch] = try AVAudioPlayer(data: PianoSound.wave(pitch)) }
            guard let player = players[pitch] else { return }
            player.volume = min(1, volume)
            player.currentTime = 0
            player.play()
        } catch {
            return
        }
    }

    func stop() { players.values.forEach { $0.stop() } }
}

/// A new StackerBoard appears after each speech checkpoint. Keep only the
/// finished woodwork here, scoped to this run and never shared across children.
final class StackTowerCarry: ObservableObject {
    var floor = 0
    var rows: [(center: CGFloat, width: CGFloat, paint: String)] = []
    var streak = 0
}

private struct StackTowerKey: EnvironmentKey {
    static let defaultValue: StackTowerCarry? = nil
}

extension EnvironmentValues {
    var stackTowerCarry: StackTowerCarry? {
        get { self[StackTowerKey.self] }
        set { self[StackTowerKey.self] = newValue }
    }
}

private struct StackerBoard: View {
    let stage, level: Int
    let running: Bool
    let advance: () -> Void
    let onMiss: () -> Bool
    var onStackCelebrating: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.stackTowerCarry) private var carry
    @Environment(\.willPlayArcadeGameAudio) private var allowSound
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arcadeBuddy) private var buddy
    @StateObject private var resources = StackWorkshopResources()

    private struct Block {
        let center, width: CGFloat
        let paint: String

        // Normalized model coordinates. Width 0.58 is the top of the five
        // charge blocks. The drawing scales the base to min(62% of W, 240pt).
        static let base: CGFloat = 0.58 / 0.88
        static let foundation = ["green", "yellow", "orange", "coral", "purple"].enumerated().map {
            Block(center: 0.5, width: $0.offset == 4 ? 0.58 : base * (1 - 0.03 * CGFloat($0.offset)), paint: $0.element)
        }
        static let paints = ["coral", "orange", "yellow", "green", "blue", "purple", "pink"]
        static func unit(_ w: CGFloat) -> CGFloat { min(w * 0.62, 240) / base }
    }

    @State private var blocks = Block.foundation
    @State private var playWidth: CGFloat = 0
    @State private var clock = NativeArcadeMotionClock()
    @State private var animationClock = NativeArcadeMotionClock()
    @State private var built = 0
    @State private var streak = 0
    @State private var misses = 0
    @State private var golden = false
    @State private var offcut: Block?
    @State private var direction: CGFloat = 1
    @State private var impact: TimeInterval = -.infinity
    @State private var finish: TimeInterval?
    @State private var launched: TimeInterval?
    @State private var handedOff = false
    @State private var pressing = false
    @State private var prepared = false

    private var now: TimeInterval { Date().timeIntervalSinceReferenceDate }
    private var goal: Int { NativeArcadeDifficulty.stackGoal(level: level, stage: stage) }
    private var active: Bool { running && scenePhase == .active }
    private var speed: Double {
        guard running, scenePhase == .active, finish == nil else { return 0 }
        let pace = NativeArcadeDifficulty.stackSpeed(level: misses > 0 ? 1 : level, stage: stage)
        let unit = Block.unit(playWidth)
        let travel = max(1, playWidth + 16 - unit * (blocks.last?.width ?? 0.58))
        let stride = max(2.1, playWidth * 0.0042)
        let step = misses > 0 ? max(stride * 0.7, stride * pace - Double(misses) * 0.16)
                              : min(4.5, stride * pace + Double(built) * 0.08)
        return power.speed * step * 60 / travel
    }

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !active)) { frame in
                let time = animationClock.position(at: frame.date.timeIntervalSinceReferenceDate)
                let finale = celebration(at: time, height: geometry.size.height)
                ZStack {
                    Canvas { canvas, size in
                        draw(&canvas, size: size, date: frame.date, time: time, finale: finale)
                    }
                    overlay(size: geometry.size, time: time, finale: finale)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in
                    guard !pressing else { return }
                    pressing = true
                    tap()
                }.onEnded { _ in pressing = false })
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(finale == .ready ? "Tap to blast off!" : "Drop block")
                .accessibilityValue("Floor \(stage + 1), \(built) of \(goal) blocks")
                .accessibilityHint(finale == .ready ? "Launch the rocket." : "Tap when the blocks line up.")
                .accessibilityIdentifier("stacker-drop")
                .accessibilityAction { tap() }
                .onChange(of: finale) { phase in
                    if phase == .launching { play(.blast) }
                }
                .onChange(of: active && finale == .done) { complete in
                    if complete && !handedOff {
                        handedOff = true
                        advance()
                    }
                }
            }
            .onAppear {
                playWidth = geometry.size.width
                guard !prepared else { return }
                if let carry, stage > 0, carry.floor == stage, !carry.rows.isEmpty {
                    blocks = carry.rows.map { Block(center: $0.center, width: $0.width, paint: $0.paint) }
                    streak = carry.streak
                }
                prepared = true
                clock.restart(at: now, speed: speed)
                animationClock.restart(at: now, speed: active ? 1 : 0)
            }
            .onChange(of: geometry.size.width) { playWidth = $0 }
        }
        .task(id: buddy) { await resources.load(buddy: buddy) }
        .onChange(of: speed) { clock.setSpeed($0, at: now) }
        .onChange(of: active) { playing in
            animationClock.setSpeed(playing ? 1 : 0, at: now)
            if !playing { pressing = false; resources.stop() }
        }
        .onChange(of: power.suppressesAudio) { if $0 { resources.stop() } }
        .onDisappear { resources.stop() }
    }

    private func play(_ sound: StackWorkshopResources.Sound) {
        guard active, !power.suppressesAudio, allowSound(sound.duration) else { return }
        resources.play(sound)
    }

    private func tap() {
        guard active else { return }
        if let finish {
            let time = animationClock.position(at: now)
            if stage == 2, launched == nil, time >= finish + 2.2, time < finish + 8.2 {
                launched = time
            }
            return
        }
        drop(whenComplete: {
            if let carry {
                carry.rows = blocks.map { ($0.center, $0.width, $0.paint) }
                carry.floor = stage + 1
                carry.streak = streak
            }
            onStackCelebrating()
        })
        play(misses > 0 ? .miss : blocks.last?.paint == "gold" ? .gold : streak > 0 ? .perfect : .thunk)
    }

    private enum Celebration: Equatable { case playing, floor, ready, launching, moon, done }

    private func celebration(at time: TimeInterval, height: CGFloat) -> Celebration {
        guard let finish else { return .playing }
        if time < finish + 2.2 { return .floor }
        guard stage == 2 else { return .done }
        let flight = time - (launched ?? (finish + 8.2))
        if flight < 0 { return .ready }
        let duration = sqrt((height * 0.5 + 140) / 396)
        if flight < duration { return .launching }
        return flight < duration + 1.8 ? .moon : .done
    }

    private func plaque(at time: TimeInterval, finale: Celebration) -> String {
        switch finale {
        case .ready: return "Tap to blast off!"
        case .launching: return "3… 2… 1… BLAST OFF!"
        case .moon: return "To the moon!"
        default: break
        }
        if misses > 0 { return "Try again when they line up!" }
        if time - impact < 0.52 {
            if blocks.last?.paint == "gold" { return "GOLDEN! WIDER!" }
            if streak > 0 { return streak < 3 ? "PERFECT!" : "PERFECT x\(streak)!" }
        }
        if finish != nil { return "Great building!" }
        return power.earnedBoost ? "Drop on the checkmark!" : "Tap to drop the block!"
    }

    @ViewBuilder private func overlay(size: CGSize, time: TimeInterval, finale: Celebration) -> some View {
        let width = size.width
        let height = size.height
        let intro = finale == .playing && time < 1.9
        let floorEnd = finale == .floor && time - (finish ?? 0) >= 0.5
        let moon = finale == .moon
        if intro || floorEnd || moon {
            VStack(spacing: 0) {
                Text(moon ? "To the moon!" : intro ? "Floor \(stage + 1)" :
                        stage == 2 ? "What a tower!" : "Floor \(stage + 1) done!")
                    .font(.system(size: min(25, width * 0.064), weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.33, green: 0.25, blue: 0.44))
                Text(moon ? "Your tower sent the rocket up!" : intro ? "Stack \(goal) blocks!" :
                        stage == 2 ? "Now for the rocket…" : "Great building!")
                    .font(.system(size: min(17, width * 0.044), weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.48, green: 0.34, blue: 0.24))
            }
            .padding(.horizontal, 22).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color(red: 1, green: 0.97, blue: 0.91))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color(red: 0.94, green: 0.86, blue: 0.72), lineWidth: 2))
                .shadow(color: .black.opacity(0.22), radius: 0, y: 4))
            .opacity(intro ? min(1, (1.9 - time) * 4) : 1)
            .position(x: width / 2, y: max(100, height * 0.20))
        }
        Text(plaque(at: time, finale: finale))
            .font(.system(size: max(16, min(22, width * 0.055)), weight: .heavy, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.6).frame(width: width * 0.70)
            .foregroundStyle(Color(red: 1, green: 0.95, blue: 0.84))
            .position(x: width / 2, y: height * 0.90)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, date: Date, time: TimeInterval, finale: Celebration) {
        let w = size.width, h = size.height
        guard w > 0, h > 0, let top = blocks.last else { return }
        let table = h * 0.8, step = min(52, max(30, h * 0.06))
        let age = max(0, time - impact)
        let camera = max(0, CGFloat(blocks.count) * step - 0.3 * h)
        let bounce = reduceMotion || misses > 0 ? 0 : min(step, camera) * exp(-5 * age)
        let topY = table - CGFloat(blocks.count) * step + camera - bounce
        let unit = Block.unit(w) * 0.8
        func x(_ center: CGFloat) -> CGFloat { w * 0.5 + (center - 0.5) * unit }
        func rect(_ block: Block, y: CGFloat) -> CGRect {
            CGRect(x: x(block.center - block.width / 2), y: y, width: block.width * unit, height: step - 3)
        }
        let backdrop = CGRect(origin: .zero, size: size)
        if let village = resources.art("stack-workshop-v2", alternative: "stack-workshop-v3") {
            ctx.draw(village, in: backdrop)
        } else {
            ctx.fill(Path(backdrop), with: .color(Color(red: 0.15, green: 0.16, blue: 0.39)))
        }
        let cheering = !reduceMotion && age < 0.7 && (streak == 3 || top.paint == "gold" || finish != nil)
        if let helper = resources.companion(cheering ? "cheer" : "sit") {
            let side = w * 0.42
            ctx.draw(helper, in: CGRect(x: w * 0.17 - side / 2, y: table - 0.94 * side, width: side, height: side))
        }
        for i in 0..<24 {
            let px = CGFloat(i * 89).truncatingRemainder(dividingBy: w)
            let py = (CGFloat(i * 173) + (camera - bounce) * 0.3).truncatingRemainder(dividingBy: h)
            ctx.fill(Path(CGRect(x: px, y: py, width: 2, height: 2)), with: .color(.white.opacity(0.22)))
        }
        if cheering {
            for i in 0..<6 {
                let px = (i < 3 ? 0.17 : 0.83) * w + CGFloat(i % 3 - 1) * 12
                let py = table - h * 0.20 - age * 44 - CGFloat(i % 3) * 13
                sparkle(&ctx, x: px, y: py, alpha: 1 - age / 0.7)
            }
        }
        ctx.clip(to: Path(CGRect(x: 0, y: 0, width: w, height: table + 1)))
        for (i, block) in blocks.enumerated().reversed() {
            let y = topY + CGFloat(blocks.count - i - 1) * step
            if y > table { break }
            let face = (i == 2 || i > 4 && i % 6 == 3) && block.width * unit > 72
            wood(&ctx, rect(block, y: y), paint: block.paint, face: face)
        }
        if !reduceMotion && age < 1 {
            if let offcut {
                var falling = ctx
                let whole = misses > 0
                let dx = (whole ? 96 : 77) * age * direction
                let dy = 900 * age * age - (whole ? 180 : 90) * age
                let origin = rect(offcut, y: topY - (whole ? step : 0))
                falling.translateBy(x: origin.midX + dx, y: origin.midY + dy)
                falling.rotate(by: .radians(direction * age * (whole ? 3.6 : 4.2)))
                let frame = origin.offsetBy(dx: -origin.midX, dy: -origin.midY)
                wood(&falling, frame, paint: offcut.paint)
            }
            if misses == 0 && age < 0.45 {
                let row = rect(top, y: topY)
                for i in 0..<6 {
                    let f = CGFloat(i) / 5
                    let px = row.minX + row.width * f + (f - 0.5) * age * 50
                    let py = row.maxY - age * CGFloat(25 + i % 3 * 18)
                    let radius = CGFloat(4 + i % 4) * (1 - age)
                    puff(&ctx, x: px, y: py, r: radius, alpha: 0.62 * (1 - age / 0.45))
                }
            }
        }
        if finale == .playing {
            let center = movingCenter(at: date)
            let shade = golden ? "gold" : Block.paints[blocks.count % Block.paints.count]
            let block = Block(center: center, width: top.width, paint: shade)
            let row = rect(block, y: topY - step - min(60, h * 0.075))
            let below = rect(top, y: topY)
            let cream = Color(red: 1, green: 0.96, blue: 0.77)
            var plumb = Path()
            plumb.move(to: CGPoint(x: row.midX, y: row.maxY + 5))
            plumb.addLine(to: CGPoint(x: row.midX, y: topY - 6))
            ctx.stroke(plumb, with: .color(cream.opacity(0.85)), style: StrokeStyle(lineWidth: 2, dash: [4, 7]))
            let lo = max(row.minX, below.minX), hi = min(row.maxX, below.maxX)
            if hi > lo {
                var glow = ctx
                glow.addFilter(.shadow(color: .yellow.opacity(0.85), radius: 6))
                glow.fill(Path(roundedRect: CGRect(x: lo, y: topY - 4, width: hi - lo, height: 3),
                               cornerRadius: 1.5), with: .color(cream))
            }
            wood(&ctx, row, paint: shade)
            if golden {
                let pulse = reduceMotion ? 1 : 0.65 + 0.35 * sin(time / 0.12)
                ctx.stroke(Path(roundedRect: row.insetBy(dx: -3, dy: -3), cornerRadius: 9),
                           with: .color(cream.opacity(pulse)), lineWidth: 3)
            }
            if power.earnedBoost {
                let locked = magneticLock(center: center, top: top)
                let mark = Image(systemName: locked ? "checkmark.circle.fill" : "arrow.left.and.right")
                let side = min(24, row.height - 4)
                ctx.fill(Path(ellipseIn: CGRect(x: row.midX - side / 2 - 2, y: row.midY - side / 2 - 2,
                                                 width: side + 4, height: side + 4)), with: .color(cream))
                var symbol = ctx.resolve(mark)
                symbol.shading = .color(locked ? .green : .indigo)
                ctx.draw(symbol, in: CGRect(x: row.midX - side / 2, y: row.midY - side / 2, width: side, height: side))
            }
        } else if finale == .ready || finale == .launching {
            let flight = max(0, time - (launched ?? ((finish ?? 0) + 8.2)))
            rocket(&ctx, x: x(top.center), y: topY, size: size, flight: flight, time: time)
        } else if finale == .moon {
            var flag = ctx.resolve(Image(systemName: "flag.fill"))
            flag.shading = .color(.red)
            ctx.draw(flag, at: CGPoint(x: 0.925 * w, y: max(76, h * 0.14)))
            for i in 0..<28 {
                let px = CGFloat((i * 217) % 100) * 0.01 * w
                let py = (CGFloat(i * 83) + (reduceMotion ? 0 : time * 115)).truncatingRemainder(dividingBy: table)
                sparkle(&ctx, x: px, y: py, alpha: 1)
            }
        }
    }

    private func wood(_ ctx: inout GraphicsContext, _ frame: CGRect, paint: String, face: Bool = false) {
        let edge = Path(roundedRect: frame.offsetBy(dx: 0, dy: 2), cornerRadius: 6)
        ctx.fill(edge, with: .color(.black.opacity(0.30)))
        if let image = resources.art("stack-block-\(paint)-v2") {
            ctx.draw(image, in: frame)
        } else {
            let colors: [String: Color] = ["blue": .blue, "pink": .pink, "green": .green, "orange": .orange,
                                           "purple": .purple, "coral": .red, "gold": .yellow]
            ctx.fill(Path(roundedRect: frame, cornerRadius: 6), with: .color(colors[paint] ?? .yellow))
        }
        guard face else { return }
        let x = frame.midX, y = frame.midY + 1
        let ink = Color(red: 0.25, green: 0.20, blue: 0.20)
        for side in [-1.0, 1.0] {
            let eye = CGRect(x: x + side * 11 - 2.5, y: y - 6, width: 5, height: 8)
            let cheek = CGRect(x: x + side * 18 - 3, y: y + 2, width: 6, height: 4)
            ctx.fill(Path(ellipseIn: eye), with: .color(ink))
            ctx.fill(Path(ellipseIn: cheek), with: .color(.pink.opacity(0.55)))
        }
        var smile = Path()
        smile.addArc(center: CGPoint(x: x, y: y + 1), radius: 4, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
        ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    private func puff(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, r: CGFloat, alpha: Double) {
        let cloud = CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
        ctx.fill(Path(ellipseIn: cloud), with: .color(.white.opacity(alpha)))
    }

    private func sparkle(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, alpha: Double) {
        var star = Path()
        star.addRect(CGRect(x: x - 4, y: y - 1, width: 8, height: 2))
        star.addRect(CGRect(x: x - 1, y: y - 4, width: 2, height: 8))
        ctx.fill(star, with: .color(Color(red: 1, green: 0.9, blue: 0.64).opacity(alpha)))
    }

    private func rocket(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, size: CGSize, flight: Double, time: Double) {
        let h = size.height, lift = 396 * flight * flight
        let cx = x + (size.width * 0.82 - x) * min(1, lift / h) * 0.4
        let cy = y - lift
        if flight > 0 {
            for i in 0..<16 where !reduceMotion {
                let age = CGFloat(i) * 0.035
                if age > flight { break }
                let trail = 396 * (flight - age) * (flight - age)
                let mid = x + (size.width * 0.82 - x) * min(1, trail / h) * 0.4
                puff(&ctx, x: mid + sin(Double(i) * 4) * 9, y: y - trail + 6 + age * 40,
                     r: 7 + age * 8, alpha: 0.9 - age * 1.6)
            }
            let flame = 30 + 8 * sin(time * 45)
            for scale in [1.0, 0.55] {
                var path = Path()
                path.move(to: CGPoint(x: cx - 11 * scale, y: cy - 2))
                path.addQuadCurve(to: CGPoint(x: cx + 11 * scale, y: cy - 2), control: CGPoint(x: cx, y: cy + flame * scale))
                ctx.fill(path, with: .color(scale == 1 ? .orange : .yellow))
            }
        } else {
            let prompt = Text("Rocket time!").font(.system(size: 20, weight: .black, design: .rounded)).foregroundColor(.white)
            var label = ctx
            label.opacity = reduceMotion ? 1 : 0.77 + 0.23 * sin(time * 5)
            label.draw(prompt, at: CGPoint(x: size.width / 2, y: max(84, cy - 139)))
        }
        let rect = CGRect(x: cx - 41, y: cy - 119, width: 82, height: 123)
        if let rocket = resources.art("stack-rocket-v2", alternative: "stack-rocket-v3") {
            ctx.draw(rocket, in: rect)
            if let portrait = resources.companion("v2") {
                let glass = CGRect(x: cx - 11.65, y: cy - 79.15, width: 23, height: 23)
                var window = ctx
                window.clip(to: Path(ellipseIn: glass))
                window.draw(portrait, in: glass)
            }
        } else {
            ctx.draw(Text("🚀").font(.system(size: 64)), at: CGPoint(x: cx, y: cy - 40))
        }
    }

    private func movingCenter(at date: Date) -> CGFloat {
        let phase = clock.position(at: date.timeIntervalSinceReferenceDate).truncatingRemainder(dividingBy: 2)
        let position = phase <= 1 ? phase : 2 - phase
        let travel = blocks.count.isMultiple(of: 2) ? 1 - position : position
        let span = playWidth > 0 ? (playWidth + 16) / Block.unit(playWidth) : 1
        return 0.5 + (travel - 0.5) * (span - (blocks.last?.width ?? 0.58))
    }

    private func magneticLock(center: CGFloat, top: Block) -> Bool {
        power.earnedBoost && abs(top.center - center) <= min(top.width * 0.44, 0.17)
    }

    private func drop(whenComplete: (() -> Void)? = nil) {
        guard speed > 0, let top = blocks.last else { return }
        let date = Date()
        let center = movingCenter(at: date)
        let lower = max(top.center, center) - top.width / 2
        let upper = min(top.center, center) + top.width / 2
        let shared = upper - lower
        let paint = golden ? "gold" : Block.paints[blocks.count % Block.paints.count]
        impact = animationClock.position(at: date.timeIntervalSinceReferenceDate)
        direction = center > top.center ? 1 : -1
        offcut = nil
        if shared < top.width * 0.5 {
            offcut = Block(center: center, width: top.width, paint: paint)
            streak = 0
            misses += 1
            _ = onMiss()
        } else {
            let snap = top.width * (misses > 0 ? 0.4 : [0.18, 0.15, 0.12][stage])
            let flush = abs(top.center - center) < snap || magneticLock(center: center, top: top)
            var width = top.width, landing = top.center
            if flush {
                streak += 1
            } else {
                streak = 0
                let trim = top.width - shared
                let outside = center + direction * shared / 2
                offcut = Block(center: outside, width: trim, paint: paint)
                width = max(shared, Block.base * 0.6)
                let offset = (top.width - width) / 2
                landing = min(top.center + offset, max(top.center - offset, (lower + upper) / 2))
            }
            if golden {
                width = Block.base
                let margin = playWidth > 0 ? (playWidth / 2 - 4) / Block.unit(playWidth) - width / 2 : (1 - width) / 2
                landing = min(0.5 + margin, max(0.5 - margin, landing))
            }
            blocks.append(Block(center: landing, width: width, paint: paint))
            built += 1
            misses = 0
            if built == NativeArcadeDifficulty.stackGoal(level: level, stage: stage), let whenComplete {
                // Hold the last move until the floor celebration (and the
                // final rocket) has finished. No bonus repetitions are granted.
                finish = impact
                whenComplete()
            } else {
                advance()
            }
        }
        golden = stage > 0 && built > 0 && misses < 2 && Double.random(in: 0..<1) < 0.18
        clock.restart(at: now, speed: speed)
    }
}

@MainActor private final class StackWorkshopResources: ObservableObject {
    @Published private var stackArt: [String: UIImage] = [:]
    private var companionName: String?

    func load(buddy: String) async {
        var names = ["stack-workshop-v2", "stack-rocket-v2"]
        names += ["green", "yellow", "orange", "coral", "purple", "pink", "blue", "gold"].map { "stack-block-\($0)-v2" }
        let custom = buddy != "fox" && buddy != "echo"
        let extras = ["stack-workshop-v3", "stack-rocket-v3", "buddy-\(buddy)-sit", "buddy-\(buddy)-cheer", "buddy-\(buddy)-v2"]
        if custom { names += extras }
        var loaded: [String: UIImage] = [:]
        for name in names {
            guard !Task.isCancelled else { return }
            loaded[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(name).webp")
        }
        guard !Task.isCancelled else { return }
        companionName = custom && extras.allSatisfy({ loaded[$0] != nil }) ? buddy : nil
        stackArt = loaded
    }

    func art(_ name: String, alternative: String? = nil) -> Image? {
        let key = companionName != nil ? alternative ?? name : name
        guard let image = stackArt[key] else { return nil }
        return Image(uiImage: image)
    }

    func companion(_ pose: String) -> Image? {
        guard let companionName else { return nil }
        return art("buddy-\(companionName)-\(pose)")
    }

    enum Sound {
        case thunk, perfect, gold, miss, blast
        var duration: TimeInterval {
            switch self {
            case .thunk: return 0.16
            case .perfect, .gold: return 0.34
            case .miss: return 0.24
            case .blast: return 1.1
            }
        }
    }
    private var players: [Sound: AVAudioPlayer] = [:]
    func stop() { players.values.forEach { $0.stop() } }

    func play(_ sound: Sound) {
        if players[sound] == nil {
            players[sound] = try? AVAudioPlayer(data: Self.wave(sound))
        }
        guard let player = players[sound] else { return }
        player.currentTime = 0
        player.volume = 0.6
        player.play()
    }

    // The workshop's falling sine tone and swept, low-pass noise. Local
    // synthesis uses no microphone and never changes the audio session.
    private static func wave(_ sound: Sound) -> Data {
        let rate = 24_000, frames = Int(sound.duration * 24_000)
        var data = Data(capacity: 44 + frames * 2)
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); append(UInt32(36 + frames * 2))
        data.append(contentsOf: "WAVEfmt ".utf8); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1)); append(UInt32(rate)); append(UInt32(rate * 2))
        append(UInt16(2)); append(UInt16(16)); data.append(contentsOf: "data".utf8)
        append(UInt32(frames * 2))
        let blast = sound == .blast
        let frequency = blast ? 90.0 : sound == .gold ? 180 : sound == .miss ? 235 : 150
        var phase = 0.0, filtered = 0.0
        var seed: UInt32 = 1
        for frame in 0..<frames {
            let time = Double(frame) / Double(rate)
            let progress = time / sound.duration
            phase += 2 * Double.pi * frequency * pow(0.46, progress) / Double(rate)
            let cutoff = blast ? 400 + 2200 * progress : 1800 - 1400 * progress
            seed = seed &* 1664525 &+ 1013904223
            let noise = Double(seed) / Double(UInt32.max) * 2 - 1
            filtered += (1 - exp(-2 * Double.pi * cutoff / Double(rate))) * (noise - filtered)
            var sample = 0.42 * sin(phase) * exp(-8 * progress)
            sample += filtered * (blast ? 0.34 : 0.14) * pow(1 - progress, 1.5)
            if sound == .gold || sound == .perfect {
                let bell = sound == .gold ? 1046.5 : 659.25
                sample += 0.22 * sin(2 * Double.pi * bell * time) * exp(-5 * progress)
            }
            append(Int16(sample * min(1, time / 0.008) * 30_000))
        }
        return data
    }
}

private struct TargetBoard: View {
    let isSoccer: Bool
    let level, goals: Int
    let advance: () -> Void
    @Environment(\.arcadeBuddy) private var buddy
    @State private var sportArt: [String: UIImage] = [:]

    var body: some View {
        SportTurn(match: SportMatch(soccer: isSoccer, level: level, goals: goals), art: sportArt,
                  buddy: buddy, advance: advance)
            .id(goals)
            .task(id: buddy) {
                let arena = isSoccer ? ["soccer-stadium", "soccer-keeper", "soccer-ball"]
                                     : ["hoops-gym", "hoops-floor", "hoops-board", "ball"]
                let fans = ["echo-welcome", "echo-cheer", "buddy-\(buddy)-rest", "buddy-\(buddy)-cheer"]
                var pictures: [String: UIImage] = [:]
                for name in arena + fans {
                    let directory = arena.contains(name) ? "game/" : ""
                    let path = "/assets/crafted/\(directory)\(name).webp"
                    pictures[name] = try? await NativeArtworkLoader.shared.image(path: path)
                    guard !Task.isCancelled else { return }
                }
                sportArt = pictures
            }
    }
}

private struct SportTurn: View {
    @State var match: SportMatch
    let art: [String: UIImage]
    let buddy: String
    let advance: () -> Void
    @Environment(\.speechGameProgress) private var progress
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @StateObject private var effects = SportEffects()
    @GestureState private var tracking = false
    @State private var samples: [(Date, CGFloat)] = []
    @State private var held: CGSize?
    private var active: Bool { scene == .active && progress?.isMoveActive != false }
    private var soccer: Bool { match.soccer }
    private var powered: Bool { active && progress?.hasVoicePower == true }
    private var volume: Float? { progress == nil ? 0.65 : progress?.effectsVolume }

    var body: some View {
        GeometryReader { proxy in
            let camera = SportCamera(size: proxy.size, soccer: soccer)
            let scene = SportScene(match: match, camera: camera, art: art, buddy: buddy,
                                   held: held, powered: powered, reduced: reduced)
            Canvas { context, _ in scene.draw(context) }
                .background(soccer ? Color(red: 0.75, green: 0.90, blue: 0.98) : Color(red: 0.95, green: 0.82, blue: 0.66))
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(soccer ? Color(red: 1, green: 0.99, blue: 0.95)
                                             : Color(red: 0.78, green: 0.64, blue: 0.44), lineWidth: 5)
                }
                .shadow(color: soccer ? .green.opacity(0.55) : .brown, radius: 0, y: 3)
                .contentShape(Rectangle())
                .gesture(flick(camera))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(soccer ? "Kick past Bo" : "Shoot a basket")
                .accessibilityValue(match.feedback.isEmpty ? guidance : match.feedback)
                .accessibilityHint("Double tap to aim, or use the left and right actions.")
                .accessibilityAction { launch(soccer ? match.openSide : match.target, from: camera.home) }
                .accessibilityAction(named: soccer ? "Kick left" : "Shoot left") {
                    launch(soccer ? -1.6 : -0.65, from: camera.home)
                }
                .accessibilityAction(named: soccer ? "Kick right" : "Shoot right") {
                    launch(soccer ? 1.6 : 0.65, from: camera.home)
                }
                .accessibilityAction(named: soccer ? "Kick straight" : "Shoot straight") {
                    launch(0, from: camera.home)
                }
                .onChange(of: proxy.size) { _ in release() }
        }
        .padding(.bottom, 4)
        .onChange(of: tracking) { down in if !down { release() } }
        .onChange(of: active) { enabled in if !enabled { release(); effects.stop() } }
        .onDisappear { effects.stop() }
        .task(id: active) { await play() }
    }

    private var guidance: String {
        if match.phase != .ready { return soccer ? "Ball rolling" : "Ball in play" }
        if soccer { return match.openSide < 0 ? "Left side open" : "Right side open" }
        return match.target < -0.3 ? "Hoop on the left" : match.target > 0.3 ? "Hoop on the right" : "Hoop in the middle"
    }

    @MainActor private func play() async {
        guard active else { return }
        if soccer && match.phase == .arriving && match.age == 0 { effects.play(.roll, volume: volume) }
        var previous = ProcessInfo.processInfo.systemUptime
        while active && !Task.isCancelled {
            do { try await Task.sleep(nanoseconds: 16_666_667) } catch { return }
            guard active, !Task.isCancelled else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let complete = match.tick(now - previous, active: active)
            previous = now
            if match.sound != nil { effects.play(match.takeSound(), volume: volume) }
            if complete {
                effects.stop()
                guard active, !Task.isCancelled else { return }
                advance()
                return
            }
        }
    }

    private func release() {
        samples.removeAll(keepingCapacity: true)
        held = nil
    }

    private func launch(_ x: Double, power: Double = 1, from: SIMD3<Double>) {
        if match.fire(aim: x, power: power, from: from, powered: powered, active: active) {
            effects.play(match.takeSound(), volume: volume)
        }
    }

    private func flick(_ camera: SportCamera) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($tracking) { _, down, _ in down = true }
            .onChanged { value in
                guard active, match.phase == .ready, value.startLocation.y >= camera.size.height * (soccer ? 0.45 : 0.38) else { return }
                samples.removeAll { value.time.timeIntervalSince($0.0) > 0.11 }
                samples.append((value.time, value.location.y))
                held = value.translation
            }
            .onEnded { value in
                defer { release() }
                guard active, match.phase == .ready, held != nil,
                      let aim = camera.aim(from: value.startLocation, delta: value.translation) else { return }
                let previous = samples.first { value.time.timeIntervalSince($0.0) <= 0.11 }
                let rise = (previous?.1 ?? value.startLocation.y) - value.location.y
                let duration = max(16, value.time.timeIntervalSince(previous?.0 ?? value.time) * 1000)
                // A very quick flick can produce a single drag event. Its
                // distance still counts, just like a long, slow upward push.
                guard rise >= 2 || samples.count == 1 else { return }
                #if os(iOS)
                let screen = UIScreen.main.bounds.height
                #else
                let screen = camera.size.height + 170
                #endif
                let power = camera.power(up: -value.translation.height, speed: rise / duration, screenHeight: screen)
                launch(aim, power: power, from: camera.held(value.translation))
            }
    }
}
