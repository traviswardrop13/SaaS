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
    private var finale: Bool { game == .tiles && song.finale }

    private var goal: Int {
        if let progress = speechGameProgress { return progress.count }
        return game == .tiles ? song.notes.count : NativeArcadeDifficulty.stackGoal(level: level, stage: stage)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 19, weight: .bold))
                        .frame(width: 48, height: 48)
                        .background(.white, in: Circle())
                }
                .accessibilityLabel("Back to games")
                .accessibilityIdentifier("arcade-close")
                Spacer()
                Text(level > 1 ? "\(game.title) · Level \(level)" : game.title)
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                VStack(spacing: 6) {
                    ProgressView(value: Double(moves), total: Double(goal))
                        .frame(width: 48)
                        .tint(SonaPalette.teal)
                        .accessibilityLabel("Round progress")
                    if powerBoard && moves < goal && !finale { NativeArcadeHearts(count: lives.hearts) }
                }
            }
            .buttonStyle(SonaPressStyle())

            if moves == goal {
                finishCard
            } else {
                Text(game.instruction)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.center)

                board.id(round).allowsHitTesting(lives.hearts > 0)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(SonaPalette.ink)
        .background(SonaPalette.paper.ignoresSafeArea())
        .onAppear {
            if !preparedHearts { lives = NativeArcadeLives(startingHearts: startingHearts); preparedHearts = true }
        }
        .onDisappear { piano.stop() }
        .onChange(of: scenePhase) { phase in if phase != .active { piano.stop() } }
        .onChange(of: restoredLives) { _ in lives.restore(at: ProcessInfo.processInfo.systemUptime) }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: powerBoard && moves < goal && lives.hearts > 0 && !finale,
            fractionComplete: Double(moves) / Double(goal), clearsPower: finale, hearts: powerBoard ? lives.hearts : nil))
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
                         onMiss: { _ = arcadeRound?.record?.recordMove(qualifies: false); return miss().outOfHearts })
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
        if moves == goal { onRoundFinished() }
    }

    private func miss() -> (lostHeart: Bool, outOfHearts: Bool) {
        guard let onLifeLost, !finale else { return (false, false) }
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
                    else { moves = 0; round += 1 }
                }
                    .buttonStyle(RoundActionStyle())
                Button("Back to games", action: close)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .frame(minHeight: 48)
            }
            .padding(20)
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

private struct FallingPianoTile: View {
    let key: Int
    let color: Color
    @State private var tileArt: [String: UIImage] = [:]
    private static let names = ["tile-gold", "tile-green", "tile-purple", "tile-blue", "tile-coral"]
    var body: some View {
        Group {
            if let tile = tileArt[Self.names[key % Self.names.count]] {
                Image(uiImage: tile).resizable().scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 9).fill(color)
                    .overlay(Image(systemName: "music.note").font(.headline).foregroundStyle(SonaPalette.ink))
            }
        }
        .task {
            for name in Self.names {
                guard !Task.isCancelled else { return }
                if let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(name).webp"),
                   !Task.isCancelled { tileArt[name] = image }
            }
        }
    }
}

private struct PianoBoard: View {
    let song: NativeArcadeDifficulty.Song
    let move: Int
    let stage: Int
    let level: Int
    let running: Bool
    let piano: PianoVoice
    let hit: () -> Void
    let skip: () -> Void
    let miss: () -> (lostHeart: Bool, outOfHearts: Bool)

    @State private var lastKey: Int?
    @State private var readyMove: Int?
    @State private var starMove: Int?
    @State private var lastPlayedKey: Int?
    @State private var lastPlayedAt: TimeInterval = -.infinity
    @State private var helped = false
    @State private var clock = NativeArcadeMotionClock()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.willPlayArcadeGameAudio) private var willPlayAudio
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    private let names = ["C", "D", "E", "F", "G", "A", "B"]
    private let colors = [SonaPalette.yellow, SonaPalette.mint, SonaPalette.lavender,
                          Color(red: 0.62, green: 0.89, blue: 1), Color(red: 1, green: 0.72, blue: 0.62)]
    private var waitsAtKeys: Bool { starKey || song.finale || (stage == 0 && move < 3) || voiceOver || reduceMotion }
    private var starKey: Bool { power.earnedBoost || starMove == move }
    private var keyReady: Bool { waitsAtKeys || readyMove == move }
    private var timing: NativeArcadeDifficulty.Song {
        helped ? NativeArcadeDifficulty.songs(level: 1)[stage] : song
    }
    private func missNote() -> Bool {
        let result = miss()
        if result.lostHeart && level > 1 { helped = true }
        return result.outOfHearts
    }
    private var playbackSpeed: Double { running && scenePhase == .active ? power.speed : 0 }
    private var now: TimeInterval { Date().timeIntervalSinceReferenceDate }

    var body: some View {
        let expected = song.notes[move]
        VStack(spacing: 11) {
            Text(song.title)
                .font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            HStack(spacing: 4) {
                ForEach(song.notes.indices, id: \.self) { index in
                    Capsule()
                        .fill(index < move ? SonaPalette.mint : (index == move ? SonaPalette.yellow : Color.white.opacity(0.25)))
                        .frame(height: 7)
                }
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                GeometryReader { geometry in
                    let span = max(0, geometry.size.height - 42)
                    let fraction = min(1, clock.position(at: timeline.date.timeIntervalSinceReferenceDate) / timing.fall)
                    let width = geometry.size.width / CGFloat(names.count)
                    HStack(spacing: 0) {
                        ForEach(names.indices, id: \.self) { key in
                            lane(key, highlighted: key == expected)
                        }
                    }
                    FallingPianoTile(key: expected, color: colors[expected % colors.count])
                        .frame(width: max(16, width - 7), height: 39)
                        .shadow(color: .black.opacity(0.24), radius: 2, y: 2)
                        .position(x: width * (0.5 + CGFloat(expected)), y: 21 + span * (reduceMotion ? 1 : fraction))
                }
            }
            .frame(minHeight: 64, maxHeight: .infinity)
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                ForEach(names.indices, id: \.self) { key in
                    Button {
                        // The star and the hit window must agree. A quick
                        // second touch must not consume a repeated pitch.
                        guard playbackSpeed > 0, keyReady else { return }
                        let time = now
                        guard key != lastPlayedKey || time - lastPlayedAt >= 0.3 else { return }
                        if key == expected {
                            lastPlayedKey = key
                            lastPlayedAt = time
                            lastKey = nil
                            if willPlayAudio(PianoVoice.noteDuration) { piano.play(key) }
                            hit()
                        } else {
                            lastKey = key
                            if !waitsAtKeys { _ = missNote() }
                        }
                    } label: {
                        VStack {
                            Spacer()
                            if keyReady && key == expected {
                                Image(systemName: starKey ? "star.circle.fill" : "star.fill")
                                    .font(.system(size: starKey ? 25 : 16))
                                    .accessibilityHidden(true)
                            }
                            Text(names[key])
                                .font(.system(.subheadline, design: .rounded).weight(.heavy))
                        }
                        .padding(.bottom, 14)
                        .frame(maxWidth: .infinity, minHeight: 96, maxHeight: 144)
                        .background(keyReady && key == expected ? colors[key % colors.count] : .white, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(
                            keyReady && key == expected ? colors[key % colors.count] : SonaPalette.ink.opacity(0.11),
                            lineWidth: keyReady && key == expected ? 3 : 1
                        ))
                        .compositingGroup()
                        .shadow(color: .white.opacity(0.6), radius: 0, y: 3)
                        .padding(.horizontal, 1.5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SonaPressStyle())
                    .accessibilityLabel(keyReady && key == expected ?
                        (starKey ? "Star key \(names[key]), ready now" : "Play \(names[key]), highlighted") : "Play \(names[key])")
                    .accessibilityIdentifier("piano-key-\(names[key])")
                }
            }
            Text(starKey ? "Tap the star when you're ready." :
                    !keyReady ? "Wait for a bright key." : lastKey == nil ? "Tap the bright key." : "Try the key with the star.")
                .font(.system(.subheadline, design: .rounded))
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 10)
        .background(
            LinearGradient(colors: [Color(red: 0.22, green: 0.25, blue: 0.49),
                                    Color(red: 0.08, green: 0.13, blue: 0.30)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 25))
        .onAppear { clock.restart(at: now, speed: playbackSpeed) }
        .onChange(of: move) { _ in
            lastKey = nil
            clock.restart(at: now, speed: playbackSpeed)
        }
        .onChange(of: playbackSpeed) { clock.setSpeed($0, at: now) }
        .onReceive(timer) { date in
            guard playbackSpeed > 0 else { return }
            // An already-lit key stays playable through expiry. Never debit
            // the time spent holding it against a normal note's deadline.
            if power.earnedBoost && starMove != move { starMove = move }
            guard !waitsAtKeys else { return }
            let elapsed = clock.position(at: date.timeIntervalSinceReferenceDate)
            if readyMove != move, elapsed >= timing.fall - timing.beat * 0.8 { readyMove = move }
            guard elapsed >= timing.fall + 0.65 else { return }
            readyMove = nil
            clock.restart(at: now, speed: playbackSpeed)
            if !missNote() { skip() }
        }
    }

    private func lane(_ key: Int, highlighted: Bool) -> some View {
        let color = colors[key % colors.count]
        return RoundedRectangle(cornerRadius: 9)
            .fill(highlighted ? color.opacity(0.26) : Color.white.opacity(0.07))
            .overlay {
                if highlighted && starKey {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: [.clear, SonaPalette.yellow.opacity(0.62)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(SonaPalette.yellow, lineWidth: 2))
                }
            }
            .padding(.horizontal, 1.5)
    }
}

final class PianoVoice: ObservableObject {
    static let noteDuration: TimeInterval = 0.55
    private let frequencies = [261.63, 293.66, 329.63, 349.23, 392.0, 440.0, 493.88]
    private var notes: [Int: AVAudioPlayer] = [:]

    func play(_ key: Int) {
        guard frequencies.indices.contains(key) else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.soloAmbient)
            if notes[key] == nil {
                notes[key] = try AVAudioPlayer(data: tone(frequency: frequencies[key]))
            }
            guard let player = notes[key] else { return }
            player.currentTime = 0
            player.play()
        } catch {
            return
        }
    }

    func stop() { notes.values.forEach { $0.stop() } }

    private func tone(frequency: Double) -> Data {
        let sampleRate = 22050
        let frames = Int(Double(sampleRate) * Self.noteDuration)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); append(UInt32(36 + frames * 2))
        data.append(contentsOf: "WAVEfmt ".utf8); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2))
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: "data".utf8); append(UInt32(frames * 2))
        for index in 0..<frames {
            let time = Double(index) / Double(sampleRate)
            let phase = 2 * Double.pi * frequency * time
            let envelope = min(1, time * 100) * exp(-9 * time)
            let sample = (sin(phase) + 0.23 * sin(phase * 2)) * envelope * 9000
            append(Int16(sample))
        }
        return data
    }
}

private struct StackerBoard: View {
    let stage, level: Int
    let running: Bool
    let advance: () -> Void
    let onMiss: () -> Bool
    @State private var blocks = [Block(center: 0.5, width: 0.58)]
    @State private var clock = NativeArcadeMotionClock()
    @State private var missed = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.arcadePowerEffect) private var power

    private struct Block {
        let center: CGFloat
        let width: CGFloat
    }

    private let colors = [Color(red: 0.65, green: 0.51, blue: 0.93), SonaPalette.yellow,
                          Color(red: 0.17, green: 0.73, blue: 0.74), Color(red: 0.99, green: 0.53, blue: 0.38)]

    private func brick(_ i: Int) -> some View {
        let color = colors[i % colors.count]
        return RoundedRectangle(cornerRadius: 7)
            .fill(LinearGradient(colors: [color.opacity(0.78), color], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                Capsule().fill(.white.opacity(0.52)).frame(height: 3).padding(.horizontal, 6).padding(.top, 2)
            }
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(SonaPalette.ink.opacity(0.26), lineWidth: 1))
            .shadow(color: SonaPalette.ink.opacity(0.28), radius: 0, y: 2)
    }

    private func landscape(width w: CGFloat, height h: CGFloat) -> some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.55, green: 0.83, blue: 1), Color(red: 0.96, green: 0.99, blue: 1)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(SonaPalette.yellow).frame(width: w * 0.19, height: w * 0.19)
                .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 12)).position(x: w * 0.78, y: h * 0.18)
            Image(systemName: "cloud.fill").resizable().scaledToFit().foregroundStyle(.white.opacity(0.85))
                .frame(width: w * 0.25, height: h * 0.15).position(x: w * 0.15, y: h * 0.24)
            Image(systemName: "cloud.fill").resizable().scaledToFit().foregroundStyle(.white.opacity(0.75))
                .frame(width: w * 0.18, height: h * 0.1).position(x: w * 0.92, y: h * 0.39)
            Ellipse().fill(Color(red: 0.56, green: 0.83, blue: 0.67))
                .frame(width: w * 1.25, height: h * 0.55).position(x: w * 0.90, y: h * 1.03)
            Ellipse().fill(Color(red: 0.34, green: 0.72, blue: 0.60))
                .frame(width: w * 1.40, height: h * 0.47).position(x: w * 0.1, y: h * 1.05)
        }.frame(width: w, height: h)
    }

    private var now: TimeInterval { Date().timeIntervalSinceReferenceDate }
    private var speed: Double {
        guard running, scenePhase == .active else { return 0 }
        let pace = NativeArcadeDifficulty.stackSpeed(level: missed ? 1 : level, stage: stage)
        return power.speed * pace * (missed ? 0.42 : 0.60)
    }

    var body: some View {
        VStack(spacing: 12) {
            TimelineView(.animation(minimumInterval: 1.0 / 45)) { time in
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let rows = NativeArcadeDifficulty.stackGoal(level: level, stage: stage) + 2
                    let step = max(5, min(34, geometry.size.height / CGFloat(max(10, rows))))
                    let floor = geometry.size.height - step
                    let nextWidth = blocks.last?.width ?? 0.58

                    ZStack {
                        landscape(width: width, height: geometry.size.height)
                        let nextY = floor - CGFloat(blocks.count) * step
                        let topX = width * (blocks.last?.center ?? 0.5)
                        RoundedRectangle(cornerRadius: 7)
                            .fill(.white.opacity(0.68))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(SonaPalette.ink.opacity(0.75),
                                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                            .frame(width: width * nextWidth, height: max(2, step - 3))
                            .position(x: topX, y: nextY)
                        ForEach(blocks.indices, id: \.self) { index in
                            brick(index)
                                .frame(width: width * blocks[index].width, height: max(2, step - 3))
                                .position(x: width * blocks[index].center, y: floor - CGFloat(index) * step)
                        }
                        let moving = movingCenter(at: time.date)
                        let locked = blocks.last.map { magneticLock(center: moving, top: $0) } ?? false
                        brick(blocks.count)
                            .overlay(RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(locked ? .white : SonaPalette.ink, lineWidth: 2))
                            .overlay {
                                if power.earnedBoost {
                                    Image(systemName: locked ? "checkmark.circle.fill" : "arrow.left.and.right")
                                        .font(.system(size: max(6, min(17, step - 6)), weight: .heavy))
                                        .foregroundStyle(SonaPalette.ink)
                                }
                            }
                            .frame(width: width * nextWidth, height: max(2, step - 3))
                            .position(x: width * moving, y: nextY)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 25))
                }
                .accessibilityHidden(true)
            }
            Text(power.earnedBoost ? "Drop on the checkmark for a perfect fit." :
                    missed ? "Try again when the blocks line up." : "Line up the next block.")
                .font(.system(.subheadline, design: .rounded))
                .multilineTextAlignment(.center)
            Button("Drop block") { drop() }
                .buttonStyle(RoundActionStyle())
                .accessibilityIdentifier("stacker-drop")
        }
        .onAppear { clock.restart(at: now, speed: speed) }
        .onChange(of: speed) { clock.setSpeed($0, at: now) }
    }

    private func movingCenter(at date: Date) -> CGFloat {
        let fraction = clock.position(at: date.timeIntervalSinceReferenceDate)
        let phase = fraction.truncatingRemainder(dividingBy: 2)
        // Start successive blocks at opposite sides. Starting every block
        // at the same x allowed a flurry of taps to finish an entire tower.
        let width = blocks.last?.width ?? 0.58
        let position = phase <= 1 ? phase : 2 - phase
        let travel = blocks.count.isMultiple(of: 2) ? 1 - position : position
        return width / 2 + travel * (1 - width)
    }

    private func magneticLock(center: CGFloat, top: Block) -> Bool {
        // The same radius draws the checkmark and resolves a drop. Even
        // the wide first block starts outside the magnet on both edges.
        power.earnedBoost && abs(top.center - center) <= min(top.width * 0.44, 0.17)
    }

    private func drop() {
        guard speed > 0, let top = blocks.last else { return }
        let center = movingCenter(at: Date())
        let lower = max(top.center, center) - top.width / 2
        let upper = min(top.center, center) + top.width / 2
        let shared = upper - lower
        guard shared >= top.width * 0.5 else {
            missed = true
            _ = onMiss()
            clock.restart(at: now, speed: speed)
            return
        }
        // Snap a close drop, with more room after a miss. Even a narrow
        // landing keeps 60% of the first block and rests fully on the top.
        let snap = top.width * (missed ? 0.4 : [0.18, 0.15, 0.12][stage])
        let width = max(shared, blocks[0].width * 0.6)
        let offset = max(0, top.width - width) / 2
        let landing = min(top.center + offset, max(top.center - offset, (lower + upper) / 2))
        let flush = abs(top.center - center) < snap || magneticLock(center: center, top: top)
        let base = flush ? top : Block(center: landing, width: width)
        blocks.append(base)
        missed = false
        clock.restart(at: now, speed: speed)
        advance()
    }
}

private struct TargetBoard: View {
    let isSoccer: Bool
    let level, goals: Int
    let advance: () -> Void
    @State private var started = Date()
    @State private var ballPosition: CGPoint?
    @State private var launchTime: Date?
    @State private var launchAim: CGFloat = 0.5
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var feedback = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var shotTask: Task<Void, Never>?
    @State private var boardSize: CGSize = .zero
    @State private var missedShots = 0
    @State private var stoppedTarget: CGFloat?

    @State private var sportArt: [String: UIImage] = [:]
    @GestureState private var aim: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func backdrop(width w: CGFloat, height h: CGFloat) -> some View {
        ZStack(alignment: .top) {
            if isSoccer {
                LinearGradient(colors: [Color(red: 0.27, green: 0.66, blue: 0.29),
                                        Color(red: 0.08, green: 0.48, blue: 0.29)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { i in
                        Color.white.opacity(i % 2 == 0 ? 0.08 : 0)
                            .frame(height: h * (0.08 + 0.04 * CGFloat(i)))
                    }
                }.padding(.top, h * 0.2)
                Path { path in
                    path.move(to: CGPoint(x: w * 0.10, y: h * 0.36))
                    path.addLine(to: CGPoint(x: -0.03 * w, y: h * 0.58))
                    path.addLine(to: CGPoint(x: w * 1.03, y: h * 0.58))
                    path.addLine(to: CGPoint(x: w * 0.90, y: h * 0.36))
                    path.move(to: CGPoint(x: w * 0.22, y: h * 0.58))
                    path.addQuadCurve(to: CGPoint(x: w * 0.78, y: h * 0.58),
                                      control: CGPoint(x: w * 0.5, y: h * 0.76))
                }.stroke(.white.opacity(0.78), lineWidth: 2.5)
                if let stadium = sportArt["soccer-stadium"] {
                    Image(uiImage: stadium).resizable().frame(width: w, height: h * 0.24)
                }
            } else {
                SonaPalette.yellow.opacity(0.55)
                if let gym = sportArt["hoops-gym"] {
                    Image(uiImage: gym).resizable().frame(width: w, height: h * 0.58)
                }
                if let floor = sportArt["hoops-floor"] {
                    Image(uiImage: floor).resizable().frame(width: w, height: h * 0.42)
                        .offset(y: h * 0.58)
                }
            }
        }.frame(width: w, height: h, alignment: .top).clipped()
    }

    private func goal(width w: CGFloat, height h: CGFloat) -> some View {
        let netWidth = w * 0.70
        let netHeight = min(netWidth * 0.45, h * 0.24)
        return ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.24))
            Path { path in
                for i in 1..<16 {
                    let x = CGFloat(i) * netWidth / 16
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: netHeight))
                }
                for i in 1..<6 {
                    let y = CGFloat(i) * netHeight / 6
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: netWidth, y: y))
                }
            }.stroke(.white.opacity(0.48), lineWidth: 1.3)
            RoundedRectangle(cornerRadius: 8).stroke(.white, lineWidth: 5)
        }
        .frame(width: netWidth, height: netHeight)
        .shadow(color: .black.opacity(0.22), radius: 2, y: 3)
    }

    @ViewBuilder private func opponent(width w: CGFloat, height h: CGFloat) -> some View {
        if isSoccer {
            let size = min(w * 0.26, h * 0.24)
            if let keeper = sportArt["soccer-keeper"] {
                Image(uiImage: keeper).resizable().scaledToFit().frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.24), radius: 2, y: 3)
            } else { Text("🐻").font(.system(size: size * 0.75)) }
        } else {
            let size = min(w * 0.44, h * 0.45)
            ZStack {
                Group {
                    if let board = sportArt["hoops-board"] { Image(uiImage: board).resizable() }
                    else { RoundedRectangle(cornerRadius: 8).fill(.white) }
                }.frame(width: size, height: size * 0.68).offset(y: -size * 0.21)
                Path { path in
                    for i in 0...6 {
                        let x = CGFloat(i) / 6
                        path.move(to: CGPoint(x: size * 0.46 * x, y: 0))
                        path.addLine(to: CGPoint(x: size * (0.09 + 0.28 * x), y: size * 0.24))
                    }
                    for i in 1...3 {
                        let r = CGFloat(i) / 3
                        path.move(to: CGPoint(x: size * 0.09 * r, y: size * 0.24 * r))
                        path.addLine(to: CGPoint(x: size * (0.46 - 0.09 * r), y: size * 0.24 * r))
                    }
                }.stroke(.white, lineWidth: 2).frame(width: size * 0.46, height: size * 0.24)
                    .shadow(color: .black.opacity(0.6), radius: 1, y: 1).offset(y: size * 0.13)
                Ellipse().fill(Color(red: 0.45, green: 0.18, blue: 0.07))
                    .overlay(Ellipse().stroke(Color(red: 0.97, green: 0.28, blue: 0.04), lineWidth: 5))
                    .frame(width: size * 0.49, height: size * 0.10)
            }.frame(width: size, height: size * 0.68).shadow(color: .black.opacity(0.18), radius: 3, y: 3)
        }
    }

    private func aimX(_ drag: DragGesture.Value, width: CGFloat, height: CGFloat) -> CGFloat? {
        guard width > 0, height > 0, drag.startLocation.y > height * 0.60,
              drag.translation.height < -max(24, height * 0.05) else { return nil }
        let slope = drag.translation.width / max(25, -drag.translation.height)
        return min(width, max(0, width * 0.5 + slope * height * 0.55))
    }

    /// The dotted prediction and the actual shot follow the same curve.
    /// Kicks bend away from a glove, while shots rise above the rim and
    /// drop back through it. The child's original direction sets the bend.
    private func flightPoint(t: CGFloat, from start: CGPoint, to end: CGPoint, aimX: CGFloat) -> CGPoint {
        let bend = t * (1 - t)
        let x = start.x + (end.x - start.x) * t + (aimX - end.x) * bend * 1.7
        let arc = isSoccer ? 0.0 : (start.y - end.y) * 1.65
        return CGPoint(x: x, y: start.y + (end.y - start.y) * t - arc * bend)
    }

    @ViewBuilder private func powerGuide(width: CGFloat, height: CGFloat, targetX: CGFloat, targetY: CGFloat, at date: Date) -> some View {
        let badgeSize = min(28, width * 0.077, height * 0.09)
        ForEach([-1, 1], id: \.self) { side in
            let x = isSoccer ? width * (side < 0 ? 0.22 : 0.78) : targetX + CGFloat(side) * width * 0.158
            if !isSoccer || openCorner(side, at: date) {
                let pointsRight = isSoccer ? side > 0 : side < 0
                let arrow = pointsRight ? "arrow.turn.up.right" : "arrow.turn.up.left"
                Image(systemName: isSoccer ? arrow : (pointsRight ? "chevron.right.2" : "chevron.left.2"))
                    .font(.system(size: badgeSize * 0.54, weight: .black))
                    .foregroundStyle(SonaPalette.ink)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(.yellow, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                    .shadow(color: .black.opacity(0.32), radius: 2, y: 2)
                    .position(x: x, y: targetY)
            }
        }
    }

    private func aimGuide(x: CGFloat, from start: CGPoint, width: CGFloat, targetY: CGFloat,
                          at date: Date, powered: Bool) -> some View {
        let result = projectedShot(at: x / max(1, width), now: date, powered: powered)
        let end = CGPoint(x: powered ? result.landing * width : x, y: targetY)
        let guided = powered && result.hit
        return ZStack {
            Path { path in
                path.move(to: start)
                for index in 1...28 {
                    path.addLine(to: flightPoint(t: CGFloat(index) / 28, from: start, to: end, aimX: x))
                }
            }
            .stroke(guided ? Color.yellow : .white, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 12]))
            .shadow(color: .black.opacity(0.45), radius: 2)
            if guided {
                Image(systemName: "star.fill").font(.headline).foregroundStyle(.yellow)
                    .shadow(color: .black.opacity(0.55), radius: 1).position(end)
            }
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            TimelineView(.animation(minimumInterval: 1.0 / 45, paused: scenePhase != .active || speechGameProgress?.isMoveActive == false)) { time in
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let height = geometry.size.height
                    let targetX = movingTarget(at: time.date) * width
                    let ballHome = CGPoint(x: width * 0.5, y: height * 0.82)
                    let targetY = height * 0.27
                    let powered = scenePhase == .active && speechGameProgress?.hasVoicePower == true
                    let travel = reduceMotion ? 1.0 : min(1.0, max(0.0, time.date.timeIntervalSince(launchTime ?? time.date) / 0.43))
                    let ball = ballPosition.map { flightPoint(t: travel, from: ballHome, to: $0, aimX: launchAim * width) } ?? ballHome

                    let diameter = min(82, width * 0.22, height * 0.20)
                    ZStack {
                        backdrop(width: width, height: height)
                        if isSoccer {
                            goal(width: width, height: height).position(x: width * 0.5, y: targetY)
                        }
                        opponent(width: width, height: height).position(x: targetX, y: targetY)
                        if powered, ballPosition == nil {
                            powerGuide(width: width, height: height, targetX: targetX, targetY: targetY, at: time.date)
                        }
                        if let aim, ballPosition == nil {
                            aimGuide(x: aim, from: ballHome, width: width, targetY: targetY, at: time.date, powered: powered)
                        }
                        Circle().strokeBorder(.white.opacity(0.86), style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                            .frame(width: diameter * 1.35, height: diameter * 1.35).position(ballHome)
                        Group {
                            if let sprite = sportArt[isSoccer ? "soccer-ball" : "ball"] {
                                Image(uiImage: sprite).resizable().scaledToFit()
                            } else { Text(isSoccer ? "⚽" : "🏀").font(.system(size: diameter * 0.85)) }
                        }
                        .frame(width: diameter, height: diameter)
                        .rotationEffect(.degrees(reduceMotion || ballPosition == nil ? 0 : travel * (ball.x >= ballHome.x ? 240 : -240)))
                        .scaleEffect(ballPosition == nil ? 1 : 1 - 0.43 * travel)
                        .position(ball)
                    }
                    .frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 17)
                        .updating($aim) { value, state, _ in state = aimX(value, width: width, height: height) }
                        .onEnded { value in
                            guard let x = aimX(value, width: width, height: height) else { return }
                            fire(at: x / width, width: width, height: height)
                        })
                    .accessibilityHidden(true)
                    .onAppear { boardSize = geometry.size }
                    .onChange(of: geometry.size) { cancelShot(); boardSize = $0 }
                }
            }
            Text(feedback.isEmpty ? shotHint : feedback)
                .font(.system(.subheadline, design: .rounded))
            Button(isSoccer ? "Kick straight" : "Shoot straight") {
                fire(at: 0.5, width: boardSize.width, height: boardSize.height)
            }
            .buttonStyle(RoundActionStyle())
            .disabled(boardSize == .zero || shotTask != nil || scenePhase != .active || speechGameProgress?.isMoveActive == false)
            .accessibilityAction(named: isSoccer ? "Kick left" : "Shoot left") {
                fire(at: 0.22, width: boardSize.width, height: boardSize.height)
            }
            .accessibilityAction(named: isSoccer ? "Kick right" : "Shoot right") {
                fire(at: 0.78, width: boardSize.width, height: boardSize.height)
            }
        }
        .task {
            let names = isSoccer ? ["soccer-ball", "soccer-keeper", "soccer-stadium"]
                                 : ["ball", "hoops-board", "hoops-gym", "hoops-floor"]
            for name in names {
                guard !Task.isCancelled else { return }
                if let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(name).webp"),
                   !Task.isCancelled { sportArt[name] = image }
            }
        }
        .onChange(of: scenePhase) { phase in if phase != .active { cancelShot() } }
        .onChange(of: speechGameProgress?.isMoveActive) { active in
            if active == true { feedback = "" } else { cancelShot() }
        }
        .onDisappear { cancelShot() }
    }

    private var shotHint: String {
        if speechGameProgress?.hasVoicePower == true {
            return isSoccer ? "Aim at a gold arrow." : "Aim between the gold arrows."
        }
        return isSoccer ? "Aim away from the keeper." : "Aim for the hoop."
    }

    private func cancelShot() {
        shotTask?.cancel()
        shotTask = nil
        launchTime = nil
        ballPosition = nil
    }

    private func movingTarget(at date: Date) -> CGFloat {
        if let stoppedTarget { return stoppedTarget }
        let playingLevel = missedShots == 0 ? level : 1
        let seconds = date.timeIntervalSince(started)
        let slowdown = missedShots == 1 ? 2.0 : 1.0
        if isSoccer {
            let stillGoals = [2, 1, 0][playingLevel - 1]
            if goals < stillGoals { return goals == 0 ? 0.32 : 0.68 }
            let early = goals < (playingLevel == 1 ? 5 : 4)
            let amp = playingLevel == 3 ? 1.6 : early ? 1.25 : 1.6
            let period = [[5.2, 4], [4.8, 3.8], [4.2, 3.4]][playingLevel - 1][early ? 0 : 1]
            return 0.5 + amp * 0.15 * sin(seconds * 2 * .pi / (period * slowdown))
        }
        let early = goals < (playingLevel == 1 ? 5 : 3)
        let amp = playingLevel == 1 && goals < 2 ? 0 : playingLevel == 3 ? (early ? 0.9 : 1) : early ? 0.6 : 0.9
        let period = [[5.6, 4.3], [5, 4], [4.4, 3.6]][playingLevel - 1][early ? 0 : 1]
        return 0.5 + amp * 0.24 * sin(seconds * 2 * .pi / (period * slowdown))
    }

    /// A moving keeper must leave a corner visibly open now *and* when
    /// the ball will land. Both markers sit comfortably inside the posts.
    private func openCorner(_ side: Int, at date: Date) -> Bool {
        let current = movingTarget(at: date)
        let landing = movingTarget(at: date.addingTimeInterval(0.43))
        return side < 0 ? min(current, landing) > 0.39 : max(current, landing) < 0.61
    }

    private func projectedShot(at position: CGFloat, now: Date, powered: Bool) -> (hit: Bool, landing: CGFloat, target: CGFloat) {
        let target = movingTarget(at: now.addingTimeInterval(0.43))
        let assistance = min(missedShots, 2)
        let post: CGFloat = [0.16, 0.13, 0.08][assistance]
        let reach: CGFloat = [level == 3 ? 0.142 : 0.13, 0.10, 0.07][assistance]
        let gap = abs(target - position)
        if !isSoccer {
            let tolerance: CGFloat = [0.13, 0.19, 0.30][assistance] + (powered ? 0.055 : 0)
            let hit = missedShots >= 3 || min(gap, abs(movingTarget(at: now) - position)) <= tolerance
            return (hit, hit ? target : position, target)
        }
        if position >= post && position <= 1 - post && gap > reach {
            return (true, min(0.84, max(0.16, position)), target)
        }
        if powered && position >= 0.16 && position <= 0.84 {
            // Only near saves can bend past the keeper. A direct block,
            // a wide shot or a bend outside either post still misses.
            let bend = target + (position < target ? -1 : 1) * (reach + 0.025)
            if abs(bend - position) <= 0.08, (0.16...0.84).contains(bend) {
                return (true, bend, target)
            }
        }
        if missedShots >= 3 { return (true, target >= 0.5 ? 0.28 : 0.72, target) }
        return (false, position, target)
    }

    private func fire(at position: CGFloat, width: CGFloat, height: CGFloat) {
        guard scenePhase == .active, speechGameProgress?.isMoveActive != false, shotTask == nil,
              width > 0, height > 0, position.isFinite else { return }
        let now = Date()
        let (hit, landing, target) = projectedShot(at: position, now: now, powered: speechGameProgress?.hasVoicePower == true)
        launchTime = now
        launchAim = position
        ballPosition = CGPoint(x: landing * width, y: height * 0.27)
        shotTask = Task { @MainActor [turn = speechGameProgress] in
            try? await Task.sleep(nanoseconds: 430_000_000)
            guard !Task.isCancelled else { return }
            launchTime = nil
            ballPosition = nil
            shotTask = nil
            guard scenePhase == .active, turn?.isMoveActive != false else { return }
            feedback = hit ? (isSoccer ? "Goal!" : "Nice shot!") : "Try another shot."
            missedShots = hit ? 0 : missedShots + 1
            if hit { stoppedTarget = nil; advance() }
            else if missedShots == 2 { stoppedTarget = isSoccer ? (target < 0.5 ? 0.29 : 0.71) : target }
        }
    }
}
