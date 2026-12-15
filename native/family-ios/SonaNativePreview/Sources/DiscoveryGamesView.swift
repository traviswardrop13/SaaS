import Combine
import UIKit
import SwiftUI

private struct DiscoveryTargetKey: EnvironmentKey {
    static let defaultValue: NativeSpeechGameSelection.Target? = nil
}

extension EnvironmentValues {
    var discoveryTarget: NativeSpeechGameSelection.Target? {
        get { self[DiscoveryTargetKey.self] }
        set { self[DiscoveryTargetKey.self] = newValue }
    }
}

private struct DiscoveryPicture {
    let word, emoji: String

    init(_ target: NativeSpeechGameSelection.Target?) {
        word = target?.word ?? "ball"
        emoji = target?.emoji ?? "⚽️"
    }

    func view(size: CGFloat) -> some View {
        DiscoveryWordPicture(word: word, emoji: emoji, size: size)
    }
}

enum DiscoveryGame {
    case bubbles, peekaboo, dino

    fileprivate var title: String {
        switch self {
        case .bubbles: return "Bubble Pop"
        case .peekaboo: return "Peekaboo"
        case .dino: return "Dino Dig"
        }
    }

    fileprivate var identifier: String {
        switch self {
        case .bubbles: return "bubbles"
        case .peekaboo: return "peekaboo"
        case .dino: return "dino"
        }
    }
}

/// Native boards; the voice host owns each move's speaking turn.
struct DiscoveryGamesView: View {
    let game: DiscoveryGame
    let onRoundFinished: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.guidedReplay) private var guidedReplay
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var minimumBoardHeight: CGFloat = 400
    @State private var discoveryArt: [String: UIImage] = [:]
    @State private var roundID = UUID()
    @State private var finished = false
    @State private var dinoCompletion: NativeDinoCompletion?

    var body: some View {
        GeometryReader { geometry in
            Group {
                if typeSize >= .xxLarge || geometry.size.height < 490 {
                    ScrollView {
                        content(boardHeight: max(minimumBoardHeight, geometry.size.height - 112))
                    }
                } else {
                    content(boardHeight: nil)
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background {
            background.overlay {
                if let image = discoveryArt[assets[0]] {
                    GeometryReader { geo in
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                            .opacity(game == .dino ? 0.18 : 1)
                            .clipped()
                    }
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .task(id: game) {
            var images: [String: UIImage] = [:]
            for name in assets {
                let folder = name == "echo-wave" ? "crafted" : "crafted/game"
                images[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/\(folder)/\(name).webp")
                guard !Task.isCancelled else { return }
            }
            discoveryArt = images
        }
        .foregroundStyle(DiscoveryPalette.ink)
        .preferredColorScheme(.light)
        .overlay {
            if finished { finishCard }
        }
        .accessibilityIdentifier("discovery-\(game.identifier)")
    }

    private var assets: [String] {
        switch game {
        case .bubbles: return ["bubbles-sky", "bubble", "bubbles-wand", "bubbles-basket", "echo-wave"]
        case .peekaboo: return ["monster-salon-v1", "peekaboo-door"]
        case .dino: return ["dino-site"]
        }
    }

    private var background: Color {
        switch game {
        case .bubbles: return Color(red: 0.90, green: 0.96, blue: 1)
        case .peekaboo: return Color(red: 0.96, green: 0.93, blue: 1)
        case .dino: return Color(red: 1, green: 0.96, blue: 0.87)
        }
    }

    private func content(boardHeight: CGFloat?) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.bold))
                        .frame(width: 46, height: 46)
                        .background(.white.opacity(0.9), in: Circle())
                }
                .accessibilityLabel("Back to games")
                .accessibilityIdentifier("discovery-close")
                Spacer(minLength: 0)
                Text(game.title)
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22).padding(.vertical, 8)
                    .background(DiscoveryPalette.paper, in: Capsule())
                    .shadow(color: .brown.opacity(0.25), radius: 0, y: 3)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Color.clear.frame(width: 46, height: 1).accessibilityHidden(true)
            }

            Group {
                switch game {
                case .bubbles: BubblePopRound(artwork: discoveryArt, onComplete: complete)
                case .peekaboo: PeekabooRound(artwork: discoveryArt, onComplete: complete)
                case .dino:
                    NativeDinoDigRound(onFound: { dinoCompletion = $0 }, onComplete: complete)
                        .tint(DiscoveryPalette.teal)

                }
            }
            .id(roundID)
            .frame(height: boardHeight)
            .disabled(finished)
            .accessibilityHidden(finished)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private var finishCard: some View {
        ZStack {
            Color.black.opacity(0.25)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            GeometryReader { screen in
                ScrollView {
                    prize
                        .frame(maxWidth: .infinity, minHeight: screen.size.height)
                }
            }
        }
    }

    private var prize: some View {
            VStack(spacing: 18) {
                Image("echo-cheer").resizable().scaledToFit().frame(height: 86)
                    .accessibilityHidden(true)
                Text(dinoCompletion.map { "You found \($0.dino.a) \($0.dino.name)!" } ?? "You did it!")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let dinoCompletion {
                    NativeDinoPicture(dino: dinoCompletion.dino, found: true).frame(height: 125)
                    NativeDinoCollectionRow(catalog: (try? NativeDinoCatalog.load()) ?? NativeDinoCatalog(dinos: [dinoCompletion.dino]), collection: dinoCompletion.collection).frame(height: 64)
                }
                Text(game == .dino ? "Eight words, eight bones. What a digger!" : "\(game.title) round finished.")
                    .font(.body)
                    .foregroundStyle(DiscoveryPalette.muted)
                    .multilineTextAlignment(.center)
                DiscoveryAction(title: "Play again", systemImage: "arrow.clockwise") {
                    if let guidedReplay { guidedReplay() }
                    else { finished = false; dinoCompletion = nil; roundID = UUID() }
                }
                .accessibilityIdentifier("discovery-replay")
                Button("Back to games") { dismiss() }
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("discovery-finish-close")
            }
            .padding(28)
            .frame(maxWidth: 370)
            .background(.white, in: RoundedRectangle(cornerRadius: 30))
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier("discovery-finished")
    }

    private func complete() {
        guard !finished else { return }
        finished = true
        onRoundFinished()
    }
}

private struct BubblePopRound: View {
    let artwork: [String: UIImage]
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @State private var wave = 0
    @State private var popped: Set<Int> = []
    @State private var completedPops = 0
    @State private var bonus = false
    @State private var giant = false
    private var waves: Int { speechGameProgress?.count ?? 5 }
    private var level: Int { arcadeRound?.level ?? 1 }
    private var bubbles: Int { bonus ? 3 : NativeArcadeDifficulty.bubbleCount(level: level, wave: wave) }
    /// One linked pair per spoken wave. Its two bubble IDs are also the
    /// receipt, so neither another tap nor a resume can restore the link.
    private var twinPair: Range<Int>? {
        guard scenePhase == .active, speechGameProgress?.hasVoicePower == true,
              !bonus, !giant, bubbles >= 2 else { return nil }
        let start = 2 * (wave % (bubbles / 2))
        let pair = start..<(start + 2)
        return popped.isDisjoint(with: pair) ? pair : nil
    }
    private var total: Int {
        (0..<waves).map { NativeArcadeDifficulty.bubbleCount(level: level, wave: $0) }.reduce(0, +)
            + (level == 3 ? max(0, waves - 1) * 3 : 0) + 1
    }

    @Environment(\.discoveryTarget) private var target
    @State private var basket: [DiscoveryPicture] = []
    @State private var effects = DiscoveryEffects()
    @State private var clock = NativeArcadeMotionClock()
    @State private var started = false
    @State private var pending: Int?
    @State private var lateHelp = false
    @State private var bursts: [Int: Burst] = [:]
    private struct Burst {
        let spot: DiscoveryCloud.Spot
        let time: Double
    }
    private var active: Bool { scenePhase == .active && speechGameProgress?.isMoveActive != false }
    private var now: Double { Date.timeIntervalSinceReferenceDate }
    private var hint: String {
        if pending != nil { return "You got them!" }
        if giant { return "Pop the big bubble!" }
        if bonus { return "Pop the bonus bubbles!" }
        return twinPair == nil ? "Pop the bubbles!" : "Tap a twin to pop both!"
    }

    var body: some View {
        let cloud = DiscoveryCloud(wave: wave, count: bubbles, bonus: bonus)
        return VStack(spacing: 8) {
            DiscoveryProgress(value: completedPops, total: total, label: "bubbles popped")
                .accessibilityIdentifier("bubbles-progress")
            GeometryReader { geo in
                let scale = min(geo.size.width / 440, geo.size.height / 520)
                TimelineView(.animation(minimumInterval: 1 / 30.0, paused: !active)) { frame in
                    let age = started ? clock.position(at: frame.date.timeIntervalSinceReferenceDate) : 3
                    sky(cloud, age: age)
                        .frame(width: 440, height: 520)
                        .scaleEffect(scale)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            }
            DiscoveryBanner(text: hint)
        }
        .onAppear { if active { blow() } }
        .onChange(of: active) { enabled in
            if enabled && !started { blow() }
            else { clock.setSpeed(enabled ? 1 : 0, at: now) }
            if !enabled { effects.stop() }
        }
        .onDisappear { effects.stop() }
        .task(id: active && pending != nil) {
            guard active, let index = pending else { return }
            // Let the last picture land and Echo cheer before the next voice gate.
            do { try await Task.sleep(nanoseconds: giant ? 700_000_000 : 900_000_000) } catch { return }
            guard active, !Task.isCancelled, pending == index else { return }
            effects.stop()
            pending = nil
            bursts.removeAll()
            started = false
            if giant { finishGiant(); return }
            pop(index)
            if bonus || giant || speechGameProgress == nil { blow() }
        }
    }

    private func blow() {
        started = true
        clock.restart(at: now, speed: 1)
        if !bonus { lateHelp = false }
        effects.play(.blow, volume: speechGameProgress?.effectsVolume)
    }

    private func sky(_ cloud: DiscoveryCloud, age: Double) -> some View {
        let shownWave = wave, shownBonus = bonus, shownGiant = giant
        let pair = twinPair
        return ZStack {
            Color.clear
            if !giant {
                let excited = pending != nil
                let jump = excited && !reduceMotion ? sin(min(1, ageSinceLastBurst(age) / 0.65) * .pi) * 32 : 0
                Group {
                    if !excited, let echo = artwork["echo-wave"] { Image(uiImage: echo).resizable().scaledToFit() }
                    else { Image(excited ? "echo-cheer" : "echo-welcome").resizable().scaledToFit() }
                }
                .frame(width: 116, height: 118)
                .rotationEffect(.degrees(-jump / 3))
                .shadow(color: .black.opacity(0.18), radius: 4, y: 5)
                .position(x: 62, y: 450 - jump)
                if !excited, let wand = artwork["bubbles-wand"] {
                    Image(uiImage: wand).resizable().scaledToFit().frame(width: 68)
                        .position(x: 134, y: 404)
                }
            }
            basketView(age: age)
            if giant {
                if pending == nil {
                    let big = giantSpot(age: age)
                    bubble(big, help: age > 5, age: age)
                        .overlay { Image("echo-cheer").resizable().scaledToFit().padding(34) }
                        .position(big.center)
                }
            } else {
                if let pair, pending == nil {
                    twinLink(pair, cloud: cloud, age: age)
                }
                ForEach(cloud.spots.indices, id: \.self) { i in
                    if !popped.contains(i), bursts[i] == nil, cloud.rise(i, age: age, calm: reduceMotion) > 0 {
                        let spot = cloud.position(i, age: age, calm: reduceMotion)
                        bubble(spot, help: age >= 8 || lateHelp, age: age)
                            .overlay {
                                if spot.gold { DiscoveryPicture(target).view(size: spot.radius * 1.28) }
                                else if pair?.contains(i) == true {
                                    Image(systemName: "sparkle").font(.title.weight(.heavy))
                                        .foregroundStyle(.yellow).shadow(color: .orange, radius: 2)
                                }
                            }
                            .position(spot.center)
                    }
                }
            }
            sparks(age: age)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
            guard wave == shownWave, bonus == shownBonus, giant == shownGiant else { return }
            if giant {
                let spot = giantSpot(age: age)
                if age >= 6 || hypot(touch.location.x - spot.center.x, touch.location.y - spot.center.y) <= spot.radius * 1.14 {
                    tap(-1, cloud: cloud, age: age)
                }
            } else if let hit = cloud.hit(touch.location, popped: popped, age: age, calm: reduceMotion, lateHelp: lateHelp) {
                tap(hit, cloud: cloud, age: age)
            }
        })
        .accessibilityRepresentation {
            if giant {
                Button("Pop the big bubble") { tap(-1, cloud: cloud, age: age) }
                    .accessibilityIdentifier("bubbles-giant")
            } else {
                ForEach(cloud.spots.indices, id: \.self) { i in
                    if !popped.contains(i), bursts[i] == nil {
                        Button(bubbleName(i, cloud: cloud)) { tap(i, cloud: cloud, age: age) }
                            .accessibilityIdentifier("bubble-\(i)")
                    }
                }
            }
        }
    }

    private func ageSinceLastBurst(_ age: Double) -> Double {
        max(0, age - (bursts.values.map(\.time).max() ?? 0))
    }

    private func giantSpot(age: Double) -> DiscoveryCloud.Spot {
        let e = reduceMotion ? 1 : 1 - pow(1 - min(1, age / 1.4), 3)
        let x = reduceMotion ? 220 : 220 + 8 * sin(age * 0.9) * e
        let y = reduceMotion ? 187 : 624 - 437 * e + 6 * cos(age * 1.1) * e
        return .init(center: CGPoint(x: x, y: y), radius: 104, gold: false)
    }

    private func bubbleName(_ i: Int, cloud: DiscoveryCloud) -> String {
        let name = cloud.spots[i].gold ? "gold bubble with \(DiscoveryPicture(target).word)" : "bubble \(i + 1)"
        return twinPair?.contains(i) == true ? "Pop \(name) and its twin" : "Pop \(name)"
    }

    private func bubble(_ spot: DiscoveryCloud.Spot, help: Bool, age: Double) -> some View {
        let size = 2 * spot.radius
        let pulse = reduceMotion ? 0 : (age * 1.5).truncatingRemainder(dividingBy: 1)
        return ZStack {
            Circle().fill(spot.gold ? Color.yellow.opacity(0.56) : Color.white.opacity(0.23))
            if let image = artwork["bubble"] {
                Image(uiImage: image).resizable().frame(width: size * 1.01, height: size * 1.08)
                    .offset(y: size * 0.04)
            } else {
                Circle().strokeBorder(.white, lineWidth: 4)
            }
            if spot.gold { Circle().strokeBorder(Color.orange, lineWidth: 4) }
            if help {
                Circle().strokeBorder(Color.yellow.opacity(1 - pulse), lineWidth: 5)
                    .scaleEffect(1.08 + pulse * 0.3)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .cyan.opacity(0.3), radius: 6, y: 4)
    }

    private func twinLink(_ pair: Range<Int>, cloud: DiscoveryCloud, age: Double) -> some View {
        let a = cloud.position(pair.lowerBound, age: age, calm: reduceMotion).center
        let b = cloud.position(pair.upperBound - 1, age: age, calm: reduceMotion).center
        return Group {
            if cloud.rise(pair.upperBound - 1, age: age, calm: reduceMotion) > 0.55 {
                Path { path in path.move(to: a); path.addLine(to: b) }
                    .stroke(.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [4, 10]))
                Image(systemName: "link").font(.system(size: 15, weight: .heavy))
                    .frame(width: 30, height: 30).background(.yellow, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                    .position(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            }
        }
    }

    private func basketView(age: Double) -> some View {
        let step = 260.0 / Double(max(1, waves))
        let diameter = min(46, step - 3)
        return ZStack {
            if let tray = artwork["bubbles-basket"] {
                Image(uiImage: tray).resizable().frame(width: 302, height: 114).position(x: 278, y: 456)
            }
            ForEach(0..<waves, id: \.self) { i in
                let x = 148 + step * (Double(i) + 0.5)
                Circle().fill(DiscoveryPalette.paper.opacity(basket.indices.contains(i) ? 1 : 0.7))
                    .overlay { Circle().strokeBorder(basket.indices.contains(i) ? Color.yellow : Color.brown.opacity(0.35), lineWidth: 2) }
                    .frame(width: diameter, height: diameter)
                    .position(x: x, y: 454)
                if basket.indices.contains(i) {
                    let gold = i == wave ? bursts[bubbles - 1] : nil
                    let fly = reduceMotion ? 1 : max(0, min(1, (age - (gold?.time ?? -1)) / 0.56))
                    let origin = gold?.spot.center ?? CGPoint(x: x, y: 454)
                    let px = origin.x + (x - origin.x) * fly
                    let py = origin.y + (454 - origin.y) * fly - sin(fly * .pi) * 58
                    basket[i].view(size: 64 + (diameter - 68) * fly).position(x: px, y: py)
                }
            }
        }
    }

    private func sparks(age: Double) -> some View {
        Canvas { ctx, _ in
            for burst in bursts.values {
                let t = max(0, (age - burst.time) / 0.58)
                guard t < 1 else { continue }
                let center = burst.spot.center
                let r = burst.spot.radius * (1 + (reduceMotion ? 0 : 0.84 * t))
                let circle = CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
                let color = burst.spot.gold ? Color.yellow : Color.white
                ctx.stroke(Path(ellipseIn: circle), with: .color(color.opacity(1 - t)), lineWidth: 5)
                if reduceMotion { continue }
                for i in 0..<10 {
                    let a = Double(i) * .pi / 5
                    let x = center.x + cos(a) * r
                    let y = center.y + sin(a) * r + 30 * t * t
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(color.opacity(1 - t)))
                }
            }
        }
    }

    private func tap(_ index: Int, cloud: DiscoveryCloud, age: Double) {
        guard active, pending == nil, cloud.spots.count == bubbles else { return }
        if giant {
            guard index == -1 else { return }
            bursts[index] = Burst(spot: giantSpot(age: age), time: age)
            effects.play(.burst, volume: speechGameProgress?.effectsVolume)
            pending = index
            return
        }
        guard cloud.spots.indices.contains(index), !popped.contains(index) else { return }
        let ids = twinPair.flatMap { $0.contains(index) ? Array($0) : nil } ?? [index]
        let gold = ids.contains { cloud.spots[$0].gold }
        for id in ids {
            bursts[id] = Burst(spot: cloud.position(id, age: age, calm: reduceMotion), time: age)
        }
        if gold && basket.count == wave { basket.append(DiscoveryPicture(target)) }
        effects.play(gold ? .gold : .pop, volume: speechGameProgress?.effectsVolume)
        if age >= 15 { lateHelp = true }
        if popped.count + ids.count == bubbles { pending = index }
        else { pop(index) }
    }
    private func pop(_ index: Int) {
        guard scenePhase == .active, !giant, (0..<bubbles).contains(index),
              speechGameProgress?.isMoveActive != false, !popped.contains(index) else { return }
        if let pair = twinPair, pair.contains(index) {
            popped.formUnion(pair)
            completedPops += pair.count
        } else {
            popped.insert(index)
            completedPops += 1
        }
        guard popped.count == bubbles else { return }
        if wave == waves - 1 { giant = true }
        else if level == 3 && !bonus { bonus = true; popped = [] }
        else {
            wave += 1; popped = []; bonus = false
            speechGameProgress?.advance()
        }
    }

    private func finishGiant() {
        guard scenePhase == .active, giant, speechGameProgress?.isMoveActive != false else { return }
        giant = false
        completedPops += 1
        speechGameProgress?.advance()
        onComplete()
    }
}

private struct PeekabooRound: View {
    let artwork: [String: UIImage]
    private enum Phase: Equatable { case watch, shuffling, guess, found }
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var phase: Phase = .watch
    @State private var order = [0, 1, 2]
    @State private var hidingDoor = 1
    @State private var wrongDoor: Int?
    @State private var finds = 0
    @State private var clue = false
    private let colors: [Color] = [Color(red: 0.96, green: 0.66, blue: 0.61), Color(red: 0.58, green: 0.80, blue: 0.85), Color(red: 0.97, green: 0.82, blue: 0.43)]
    private var goal: Int { speechGameProgress?.count ?? 5 }
    /// Pawprints narrow the search to two doors. Echo's optional clue still
    /// points out the exact door. IDs move with the artwork during a shuffle.
    private var excludedDoor: Int? {
        guard scenePhase == .active, speechGameProgress?.hasVoicePower == true,
              phase != .found, !clue, wrongDoor == nil else { return nil }
        return (hidingDoor + 1 + finds % 2) % 3
    }

    @Environment(\.discoveryTarget) private var target
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var prizes: [DiscoveryPicture] = []
    @State private var effects = DiscoveryEffects()
    @State private var step = 0
    @State private var elapsed = 0.0
    @State private var lastTick: TimeInterval?
    @State private var lastTap = -1.0
    @State private var misses = 0
    @State private var revealAt: Double?
    @State private var round = 0
    private let clock = Timer.publish(every: 1 / 30.0, on: .main, in: .common).autoconnect()
    private var active: Bool { scenePhase == .active && speechGameProgress?.isMoveActive != false }
    private var plan: DiscoveryShuffle { DiscoveryShuffle(turn: finds, round: round) }
    private var picture: DiscoveryPicture { DiscoveryPicture(target) }
    private var searching: Bool { phase == .guess && revealAt == nil }
    private var status: String {
        if revealAt != nil { return "Peekaboo! You found it!" }
        switch phase {
        case .watch: return "Here is your picture!"
        case .shuffling: return "Watch the doors!"
        case .guess: return clue ? "Tap the glowing door!" : "Where is the picture?"
        case .found: return "You found them all!"
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            DiscoveryProgress(value: finds, total: goal, label: "pictures found")
                .accessibilityIdentifier("peekaboo-progress")
            DiscoveryBanner(text: status).accessibilityIdentifier("peekaboo-status")
            GeometryReader { geo in
                let width = max(140, min(geo.size.width, (geo.size.height - 56) / 0.61))
                VStack(spacing: 12) {
                    cottage(width: width)
                    shelf(width: width)
                }
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .frame(minHeight: 182)
            HStack(spacing: 12) {
                Button {
                    guard active, searching else { return }
                    restartWatch()
                } label: {
                    Label("Watch again", systemImage: "arrow.counterclockwise")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .padding(.horizontal, 12).frame(minHeight: 48)
                        .background(DiscoveryPalette.paper, in: Capsule())
                }
                .disabled(!searching)
                .opacity(searching ? 1 : 0)
                .accessibilityHidden(!searching)
                .accessibilityIdentifier("peekaboo-shuffle")
                if let requestHelp = speechGameProgress?.requestHelp {
                    let showHelp = (phase == .shuffling || searching) && !clue
                    Button {
                        guard active, showHelp else { return }
                        effects.stop()
                        _ = requestHelp { earned in if earned { clue = true } }
                    } label: {
                        HStack(spacing: 4) {
                            Image("echo-welcome").resizable().scaledToFit().frame(width: 34, height: 34)
                            Text("Echo’s clue").font(.system(.subheadline, design: .rounded).weight(.bold))
                        }
                        .padding(.horizontal, 12).frame(minHeight: 48)
                        .foregroundStyle(.white).background(DiscoveryPalette.teal, in: Capsule())
                    }
                    .disabled(!showHelp)
                    .opacity(showHelp ? 1 : 0)
                    .accessibilityHidden(!showHelp)
                    .accessibilityIdentifier("peekaboo-help")
                }
            }
        }
        .onReceive(clock) { _ in tick() }
        .onChange(of: active) { enabled in
            lastTick = nil
            if !enabled { effects.stop() }
        }
        .onDisappear { effects.stop(); lastTick = nil }
    }

    private func cottage(width: CGFloat) -> some View {
        let height = width * 0.398
        return ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [DiscoveryPalette.paper, Color(red: 0.90, green: 0.78, blue: 0.60)], startPoint: .top, endPoint: .bottom))
                .frame(width: width * 0.92, height: height * 1.2)
                .position(x: width / 2, y: width * 0.355)
            Canvas { ctx, _ in
                var roof = Path()
                roof.move(to: CGPoint(x: 0, y: width * 0.135))
                roof.addLine(to: CGPoint(x: width * 0.5, y: width * 0.01))
                roof.addLine(to: CGPoint(x: width, y: width * 0.135))
                roof.addQuadCurve(to: CGPoint(x: 0, y: width * 0.135), control: CGPoint(x: width * 0.5, y: width * 0.16))
                let paint = Gradient(colors: [Color(red: 0.65, green: 0.77, blue: 0.69), Color(red: 0.33, green: 0.56, blue: 0.55)])
                ctx.fill(roof, with: .linearGradient(paint, startPoint: .zero, endPoint: CGPoint(x: 0, y: width * 0.145)))
                ctx.stroke(roof, with: .color(.white.opacity(0.64)), lineWidth: 2)
                for i in 0..<9 {
                    let x = width * (0.08 + Double(i) * 0.105)
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: width * 0.135))
                    line.addLine(to: CGPoint(x: width * 0.5 + (x - width * 0.5) * 0.55, y: width * 0.077))
                    ctx.stroke(line, with: .color(.white.opacity(0.42)), lineWidth: 2)
                }
            }
            Capsule().fill(Color(red: 0.72, green: 0.56, blue: 0.36))
                .frame(width: width * 0.97, height: width * 0.036)
                .position(x: width / 2, y: width * 0.59)
            ForEach(0..<3) { id in
                let slot = order.firstIndex(of: id) ?? id
                let showing = (phase == .watch || revealAt != nil) && id == hidingDoor
                let shaking = wrongDoor == id && !reduceMotion
                Button { choose(id) } label: {
                    door(id, width: width * 0.254, height: height, showing: showing)
                }
                .buttonStyle(DoorPressStyle())
                .disabled(!searching || wrongDoor == id || excludedDoor == id)
                .rotationEffect(.degrees(shaking ? sin((elapsed - lastTap) * 30) * 4 : 0))
                .position(doorCenter(slot: slot, width: width))
                .accessibilityLabel("Door \(slot + 1)")
                .accessibilityHint(doorHint(id))
                .accessibilityIdentifier("peekaboo-door-\(id)")
            }
        }
        .frame(width: width, height: width * 0.61)
        .shadow(color: .brown.opacity(0.22), radius: 4, y: 6)
    }

    private func doorCenter(slot: Int, width: CGFloat) -> CGPoint {
        var x = 0.19 + 0.31 * Double(slot), y = 0.37
        if phase == .shuffling, plan.swaps.indices.contains(step), !reduceMotion {
            let swap = plan.swaps[step]
            if slot == swap.a || slot == swap.b {
                let other = slot == swap.a ? swap.b : swap.a
                let t = min(1, max(0, elapsed / 1.25))
                x += 0.31 * Double(other - slot) * t * t * (3 - 2 * t)
                y += sin(t * .pi) * (slot == swap.a ? -0.048 : 0.032)
            }
        }
        return CGPoint(x: x * width, y: y * width)
    }

    private func door(_ id: Int, width: CGFloat, height: CGFloat, showing: Bool) -> some View {
        let glow = clue && searching && hidingDoor == id
        let arch = DiscoveryArch()
        let open = showing || wrongDoor == id
        return ZStack {
            arch.fill(DiscoveryPalette.muted)
            if id == hidingDoor {
                picture.view(size: width * 0.77).padding(width * 0.05)
                    .background(DiscoveryPalette.paper, in: RoundedRectangle(cornerRadius: width * 0.19))
                    .offset(y: height * 0.1)
                    .opacity(showing ? 1 : 0)
            }
            Group {
                if let leaf = artwork["peekaboo-door"] {
                    Image(uiImage: leaf).resizable().scaledToFill()
                } else {
                    colors[id]
                }
            }
            .frame(width: width, height: height)
            .clipShape(arch)
            .rotation3DEffect(.degrees(open && !reduceMotion ? (showing ? -86 : -42) : 0),
                              axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.32)
            .opacity(open && reduceMotion ? 0 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: open)
            arch.stroke(glow ? Color.yellow : DiscoveryPalette.paper, lineWidth: 4)
                .shadow(color: .yellow.opacity(glow ? 1 : 0), radius: 10)
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            Image(systemName: ["heart.fill", "moon.fill", "star.fill"][id])
                .font(.system(size: width * 0.17))
                .frame(width: width * 0.32, height: width * 0.32)
                .background(colors[id], in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .offset(y: -width * 0.12)
        }
        .overlay(alignment: .bottom) {
            if let excludedDoor, id != excludedDoor, searching {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: width * 0.19))
                    .frame(width: width * 0.34, height: width * 0.34)
                    .background(.yellow, in: Circle()).offset(y: width * 0.08)
            }
        }
        .opacity(excludedDoor == id && searching ? 0.5 : 1)
    }

    private func shelf(width: CGFloat) -> some View {
        let side = min(46, (width - 48) / Double(max(1, goal)) - 5)
        return HStack(spacing: 5) {
            ForEach(0..<goal, id: \.self) { index in
                Circle().fill(DiscoveryPalette.paper)
                    .frame(width: side, height: side)
                    .overlay {
                        if prizes.indices.contains(index) { prizes[index].view(size: side - 4) }
                        else { Circle().strokeBorder(.brown.opacity(0.35), lineWidth: 2) }
                    }
            }
        }
        .padding(6)
        .background(.brown.opacity(0.34), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pictures found")
        .accessibilityValue(prizes.map(\.word).joined(separator: ", "))
    }

    private func doorHint(_ id: Int) -> String {
        if let excludedDoor { return excludedDoor == id ? "No tracks here." : "This door has a paw print." }
        if (clue || voiceOver) && id == hidingDoor { return "\(picture.word) is behind this door." }
        return "Look for \(picture.word)."
    }

    private struct DoorPressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
        }
    }

    private func restartWatch() {
        step = 0
        phase = .watch
        elapsed = 0
        lastTap = -1
        wrongDoor = nil
        hidingDoor = order[plan.start]
    }

    private func tick() {
        guard active, finds < goal else { lastTick = nil; return }
        let time = ProcessInfo.processInfo.systemUptime
        let delta = min(0.05, max(0, time - (lastTick ?? time)))
        lastTick = time
        guard phase != .guess || revealAt != nil || wrongDoor != nil || elapsed - lastTap < 0.31 else { return }
        elapsed += delta
        switch phase {
        case .watch where elapsed >= 1.9:
            phase = .shuffling
            elapsed = -0.6
        case .shuffling where elapsed >= 1.25:
            let swap = plan.swaps[step]
            order.swapAt(swap.a, swap.b)
            effects.play(.swap, volume: speechGameProgress?.effectsVolume)
            step += 1
            if step == plan.swaps.count {
                phase = .guess
                lastTap = -1
                elapsed = 0
            } else { elapsed = -0.22 }
        case .guess:
            if let revealAt, elapsed - revealAt >= 1.15 {
                effects.stop()
                self.revealAt = nil
                guess(hidingDoor)
                guard finds < goal else { return }
                nextFind()
                misses = 0
                restartWatch()
            } else if elapsed - lastTap > 0.7 { wrongDoor = nil }
        default: break
        }
    }

    private func choose(_ id: Int) {
        guard active, searching, id != excludedDoor, elapsed - lastTap >= 0.3 else { return }
        lastTap = elapsed
        if id == hidingDoor || misses >= 2 {
            wrongDoor = nil
            revealAt = elapsed
            prizes.append(picture)
            effects.play(.found, volume: speechGameProgress?.effectsVolume)
        } else {
            guess(id)
            misses += 1
            effects.play(.miss, volume: speechGameProgress?.effectsVolume)
        }
    }

    private func guess(_ door: Int) {
        guard scenePhase == .active, phase == .guess, speechGameProgress?.isMoveActive != false,
              excludedDoor != door, wrongDoor != door, order.contains(door) else { return }
        if door == hidingDoor {
            finds += 1
            phase = .found
            speechGameProgress?.advance()
            if finds == goal { onComplete() }
        } else {
            wrongDoor = door
            clue = true
        }
    }

    private func nextFind() {
        wrongDoor = nil
        clue = false
        phase = .watch
    }
}

private struct DiscoveryArch: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.width / 2))
        p.addArc(center: CGPoint(x: rect.midX, y: rect.width / 2), radius: rect.width / 2,
                 startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.closeSubpath()
        return p
    }
}

private struct DiscoveryBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.headline, design: .rounded).weight(.bold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 11)
            .background(DiscoveryPalette.paper, in: Capsule())
            .shadow(color: .brown.opacity(0.22), radius: 0, y: 3)
    }
}

private struct DiscoveryProgress: View {
    let value: Int
    let total: Int
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            Text("\(value) / \(total)")
                .font(.system(.headline, design: .rounded))
                .monospacedDigit()
            ProgressView(value: Double(value), total: Double(total))
                .tint(DiscoveryPalette.teal)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(DiscoveryPalette.paper, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) of \(total) \(label)")
    }
}

private struct DiscoveryAction: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 12)
                .foregroundStyle(.white)
                .background(DiscoveryPalette.teal, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}

private enum DiscoveryPalette {
    static let paper = Color(red: 1, green: 0.98, blue: 0.94).opacity(0.97)
    static let ink = Color(red: 0.153, green: 0.137, blue: 0.216)
    static let muted = Color(red: 0.40, green: 0.36, blue: 0.46)
    static let teal = Color(red: 0.067, green: 0.498, blue: 0.518)
}
