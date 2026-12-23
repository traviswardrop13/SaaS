import SwiftUI
import UIKit
import Combine

enum MeadowGame: String, CaseIterable {
    case balloon, flower, rocket, snowman, train, stars, cake

    var title: String {
        switch self {
        case .balloon: return "Balloon Party"
        case .flower: return "Grow a Flower"
        case .rocket: return "Rocket Blast"
        case .snowman: return "Build a Snowman"
        case .train: return "Choo-Choo Train"
        case .stars: return "Bedtime Stars"
        case .cake: return "Birthday Cake"
        }
    }

    fileprivate var background: String {
        switch self {
        case .balloon: return "meadow-balloon-bg"
        case .flower: return "meadow-flower-bg"
        case .rocket: return "meadow-rocket-bg"
        case .snowman: return "meadow-snowman-bg"
        case .train: return "meadow-train-bg"
        case .stars: return "meadow-stars-bg"
        case .cake: return "game/pizza-kitchen-v1"
        }
    }

    fileprivate var finish: String {
        switch self {
        case .balloon: return "Three balloons, up and away!"
        case .flower: return "Your garden is blooming!"
        case .rocket: return "Three planets explored!"
        case .snowman: return "A snowy new friend!"
        case .train: return "Everyone made it to the station!"
        case .stars: return "You lit up the night!"
        case .cake: return "Ready for a birthday!"
        }
    }
}

/// These boards report motor moves. The host alone earns each move by speech.
struct MeadowGamesView: View {
    let game: MeadowGame
    let onRoundFinished: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.guidedReplay) private var guidedReplay
    @State private var roundID = UUID()
    @State private var finished = false
    @State private var completedMoves = 0
    private var goal: Int { max(1, speechGameProgress?.count ?? 3) }

    init(game: MeadowGame, onRoundFinished: @escaping () -> Void = {}) {
        self.game = game
        self.onRoundFinished = onRoundFinished
    }

    var body: some View {
        GeometryReader { geo in
            Group {
                if geo.size.height < 440 || typeSize.isAccessibilitySize {
                    ScrollView { content.frame(height: max(600, geo.size.height)) }
                } else { content }
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(MeadowStyle.ink)
        .background {
            MeadowStyle.cream.overlay {
                if game == .cake {
                    MeadowPainting(name: game.background, fill: true)
                } else {
                    Image(game.background).resizable().scaledToFill()
                }
            }.clipped().ignoresSafeArea().accessibilityHidden(true)
        }
        .preferredColorScheme(.light)
        .overlay { if finished { finishCard } }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .heavy))
                        .frame(width: 46, height: 46)
                        .background(MeadowStyle.cream, in: Circle())
                }
                .accessibilityLabel("Back to games")
                .accessibilityIdentifier("nativeMeadowClose")
                VStack(spacing: 5) {
                    Text(game.title)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("nativeMeadow-\(game.rawValue)")
                    HStack(spacing: 4) {
                        ForEach(0..<goal, id: \.self) { step in
                            Capsule().fill(step < completedMoves ? MeadowStyle.teal : Color(red: 0.90, green: 0.84, blue: 0.72))
                                .frame(height: 6)
                        }
                    }.frame(maxWidth: 118)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(completedMoves) of \(goal)")
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(MeadowStyle.cream, in: RoundedRectangle(cornerRadius: 20))
                .frame(maxWidth: .infinity)
                Image("echo-cheer").resizable().scaledToFit().frame(width: 46, height: 46)
                    .accessibilityHidden(true)
            }
            .compositingGroup().shadow(color: .black.opacity(0.14), radius: 4, y: 3)
            .padding(.horizontal, 12).padding(.top, 6)
            board.id(roundID)
                .disabled(finished)
                .accessibilityHidden(finished)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var board: some View {
        switch game {
        case .balloon: MeadowBalloon(goal: goal, onMove: successfulMove, onComplete: complete)
        case .flower: MeadowFlower(goal: goal, onMove: successfulMove, onComplete: complete)
        case .rocket: MeadowRocket(goal: goal, onMove: successfulMove, onComplete: complete)
        case .snowman: MeadowSnowman(goal: goal, onMove: successfulMove, onComplete: complete)
        case .train: MeadowTrain(goal: goal, onMove: successfulMove, onComplete: complete)
        case .stars: MeadowStars(goal: goal, guided: speechGameProgress != nil, onMove: successfulMove, onComplete: complete)
        case .cake: MeadowCake(goal: goal, guided: speechGameProgress != nil, onMove: successfulMove, onComplete: complete)
        }
    }

    private var finishCard: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea().accessibilityHidden(true)
            VStack(spacing: 18) {
                Image(systemName: "sparkles")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(MeadowStyle.teal).accessibilityHidden(true)
                Text(speechGameProgress == nil ? game.finish : game == .balloon ? "Balloons, up and away!" : game == .rocket ? "Every planet explored!" : game.finish)
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                if speechGameProgress == nil || guidedReplay != nil {
                    MeadowButton(title: "Play again", symbol: "arrow.clockwise") {
                        if let guidedReplay { guidedReplay() }
                        else { finished = false; completedMoves = 0; roundID = UUID() }
                    }
                    .accessibilityIdentifier("nativeMeadowReplay")
                }
                Button("Back to games") { dismiss() }
                    .font(.body.weight(.semibold)).frame(minHeight: 44)
                    .accessibilityIdentifier("nativeMeadowHome")
            }
            .padding(26).frame(maxWidth: 370)
            .background(MeadowStyle.cream, in: RoundedRectangle(cornerRadius: 28))
            .padding(24)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier("nativeMeadowFinish")
        }
    }

    private func complete() {
        guard !finished else { return }
        finished = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onRoundFinished()
    }

    private func successfulMove() {
        guard !finished, completedMoves < goal, speechGameProgress?.isMoveActive != false,
              speechGameProgress?.wordIndex.map({ $0 == completedMoves }) != false else { return }
        completedMoves += 1
        speechGameProgress?.advance()
        if speechGameProgress != nil, completedMoves == goal { complete() }
    }
}

private struct MeadowPainting: View {
    let name: String
    var fill = false
    var body: some View {
        if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(name).webp") {
            Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                .accessibilityHidden(true)
        }
    }
}

private enum MeadowStyle {
    static let ink = Color(red: 0.20, green: 0.18, blue: 0.25)
    static let teal = Color(red: 0.04, green: 0.46, blue: 0.49)
    static let cream = Color(red: 1, green: 0.98, blue: 0.94)
    static func tick() { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65) }
}

private struct MeadowButton: View {
    let title: String
    var symbol: String = "hand.tap.fill"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 12)
                .foregroundStyle(.white)
                .background(MeadowStyle.teal, in: RoundedRectangle(cornerRadius: 17))
        }
        .buttonStyle(.plain)
    }
}

private struct MeadowCaption: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 15))
            .padding(12).allowsHitTesting(false)
    }
}

// BEGIN MEADOW_HELP_POLICY
private final class MeadowOptionalPower: ObservableObject {
    @Published private(set) var remaining = 0.0
    private(set) var armed = true
    var active: Bool { remaining > 0 }
    func grant(waitForTouch: Bool = false) { remaining = 10; armed = !waitForTouch }
    func touch() { armed = true }
    func clear() { remaining = 0 }
    func tick(_ delta: Double, canAdvance: Bool, maximumDelta: Double = 0.05) {
        guard canAdvance, armed, delta.isFinite, delta >= 0 else { return }
        remaining = max(0, remaining - min(maximumDelta, delta))
    }
}
private enum MeadowHelpPhysics {
    static func pumpIncrement(powered: Bool) -> Int { powered ? 2 : 1 }
    static func balloonRingScale(powered: Bool) -> CGFloat { powered ? 1.3 : 1 }
    static func rocketRadius(base: CGFloat, powered: Bool) -> CGFloat { powered ? base * (0.125 / 0.085) : base }
    static func snowGrowth(powered: Bool) -> CGFloat { powered ? 2 : 1 }
    static func snowMagnet(base: CGFloat, accessory: Bool, powered: Bool) -> CGFloat {
        powered ? base * (accessory ? 1.2 / 0.85 : 0.85 / 0.6) : base
    }
    static func starReach(base: CGFloat, powered: Bool) -> CGFloat { powered ? base * (0.085 / 0.05) : base }
    static func stirGain(powered: Bool) -> CGFloat { powered ? 1.7 : 1 }
    static func cakeCatch(base: CGFloat, width: CGFloat, candles: Bool, powered: Bool) -> CGFloat {
        base + (powered ? width * (candles ? 0.08 - 0.045 : 0.05 - 0.01) : 0)
    }
}
// END MEADOW_HELP_POLICY

private struct MeadowHelpControls: ViewModifier {
    @ObservedObject var power: MeadowOptionalPower
    let title: String
    let id: String
    var enabled = true
    var waitForTouch = false
    var maximumDelta = 0.05
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var previous: Date?
    @State private var visible = false
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if let request = speechGameProgress?.requestHelp {
                HStack(spacing: 12) {
                    Button(title) { guard enabled else { return }; _ = request { earned in if earned { power.grant(waitForTouch: waitForTouch) } } }
                        .buttonStyle(.bordered).frame(minHeight: 46)
                        .disabled(!enabled)
                        .accessibilityLabel("Extra help: say your word for " + title.lowercased())
                        .accessibilityIdentifier(id)
                    if power.active {
                        ProgressView(value: power.remaining, total: 10).tint(MeadowStyle.teal)
                            .accessibilityLabel(title + " remaining")
                    }
                }.font(.system(.subheadline, design: .rounded).weight(.bold))
                .padding(.horizontal, 12).background(MeadowStyle.cream, in: Capsule()).padding(.bottom, 4)
                .accessibilityElement(children: .contain)
            }
        }
        .onReceive(clock) { now in
            let active = visible && scenePhase == .active && isEnabled && speechGameProgress?.isMoveActive == true && speechGameProgress?.isHelpActive != true
            guard active else { previous = nil; return }
            let delta = now.timeIntervalSince(previous ?? now); previous = now
            power.tick(delta, canAdvance: active, maximumDelta: maximumDelta)
        }
        .onAppear { visible = true; previous = nil }
        .onChange(of: scenePhase) { _ in previous = nil }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in previous = nil }
        .onChange(of: speechGameProgress?.isHelpActive) { _ in previous = nil }
        .onDisappear { visible = false; previous = nil }
    }
}

// A speech-earned assist is available only on the live move. It does not
// consume or refresh the separate, optional help timer.
private extension EnvironmentValues {
    var meadowVoice: MeadowVoice {
        MeadowVoice(active: scenePhase == .active && speechGameProgress?.hasVoicePower == true)
    }
}

private struct MeadowVoice {
    let active: Bool

    func balloonReach(_ radius: CGFloat) -> CGFloat { radius + (active ? 12 : 0) }
    var growth: Double { active ? 1.25 : 1 }
    func destination(_ point: CGPoint, target: CGPoint, radius: CGFloat) -> CGPoint {
        active && MeadowGeometry.distance(point, target) < radius + 16 ? target : point
    }
    func snowReach(_ radius: CGFloat) -> CGFloat { radius + (active ? 10 : 0) }
    func velocity(_ speed: Double, distance: Double) -> Double {
        guard active, distance < 0.085 else { return speed }
        let approach = min(1, max(0, (distance - 0.05) / 0.035))
        return speed * (0.60 + 0.40 * approach)
    }
    func starReach(_ radius: CGFloat) -> CGFloat { radius + (active ? 6 : 0) }
    var whisk: CGFloat { active ? 1.25 : 1 }
    func toppingReach(_ radius: CGFloat) -> CGFloat { radius + (active ? 8 : 0) }
}

/// A short, high-contrast trail that follows the object under the finger.
/// The white underlay keeps the trail readable over busy artwork.
private struct MeadowTrail: View {
    let from: CGPoint
    let to: CGPoint
    var tint = MeadowStyle.teal

    var body: some View {
        let path = Path { line in
            line.move(to: from)
            line.addLine(to: to)
        }
        ZStack {
            path.stroke(.white.opacity(0.84), style: StrokeStyle(lineWidth: 7, lineCap: .round, dash: [1, 13]))
            path.stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 13]))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct MeadowHalo: View {
    let diameter: CGFloat
    var linked = false
    var tint = MeadowStyle.teal
    var symbol = "sparkles"
    var badgeBelow = false
    var body: some View {
        Circle()
            .fill(tint.opacity(linked ? 0.22 : 0.08))
            .overlay(Circle().strokeBorder(.white, lineWidth: 5))
            .overlay(Circle().strokeBorder(tint, style: StrokeStyle(lineWidth: 2.5, dash: linked ? [] : [6, 4])))
            .overlay(alignment: badgeBelow ? .bottomTrailing : .topTrailing) {
                Image(systemName: linked ? "checkmark" : symbol)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(tint, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                    .offset(x: -diameter * 0.055, y: diameter * (badgeBelow ? -0.055 : 0.055))
            }
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct MeadowBalloon: View {
    @Environment(\.meadowVoice) private var voice
    let goal: Int
    let onMove: () -> Void
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var power = MeadowOptionalPower()
    @GestureState private var dragging = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var pumps = 0
    @State private var delivered = 0
    @State private var sway: CGFloat = 0
    @State private var missed = false
    @State private var palette = [0.0, 48, 130, 212, 278, 330, 177].shuffled()
    @Environment(\.arcadeBuddy) private var buddy
    private let swayClock = Timer.publish(every: 1.0/30, on: .main, in: .common).autoconnect()

    private func balloon(_ index: Int) -> some View {
        let tone = palette[index % palette.count]
        return Image("meadow-balloon").resizable().scaledToFit()
            .hueRotation(.degrees(tone)).brightness(tone == 48 ? 0.19 : tone == 0 ? 0 : 0.08)
            .shadow(color: .black.opacity(0.14), radius: 5, y: 6)
    }
    @State private var offset = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            let home = CGPoint(x: geo.size.width * 0.5, y: min(geo.size.height * 0.60, geo.size.height - 158))
            let ring = MeadowBoardLayout.partyRing(delivered, size: geo.size, sway: sin(sway))
            let radius = MeadowBoardLayout.partyRadius(geo.size) * MeadowHelpPhysics.balloonRingScale(powered: power.active)
            let center = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
            let reach = voice.balloonReach(radius + 21 + (missed ? 12 : 0))
            let linked = pumps == 6 && MeadowGeometry.distance(center, ring) < reach
            ZStack(alignment: .top) {
                ForEach(0..<delivered, id: \.self) { i in
                    let tied = MeadowBoardLayout.partyRing(i, size: geo.size)
                    balloon(i).frame(width: 1.37 * radius, height: 2.9 * radius)
                        .position(x: tied.x, y: tied.y + radius * 0.4)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                MeadowPainting(name: "buddy-\(buddy)-\(pumps == 6 ? "cheer" : "rest")")
                    .frame(width: min(116, geo.size.width * 0.26))
                    .position(x: geo.size.width * 0.17, y: geo.size.height - 98)
                    .allowsHitTesting(false)
                if pumps == 6 {
                    MeadowTrail(from: center, to: ring)
                }
                Circle().strokeBorder(.white, lineWidth: 11)
                    .background(Circle().fill(MeadowStyle.teal.opacity(0.22)))
                    .frame(width: 2 * radius, height: 2 * radius)
                    .shadow(color: linked ? .yellow : MeadowStyle.teal, radius: 8).position(ring)
                    .accessibilityHidden(true)
                if voice.active {
                    let edge = min(ring.x, geo.size.width - ring.x, ring.y - 46)
                    MeadowHalo(diameter: 2 * min(reach, edge - 3), linked: linked,
                               symbol: "bolt.fill", badgeBelow: true).position(ring)
                }
                balloon(delivered)
                    .frame(width: CGFloat(48 + pumps * 8), height: CGFloat(85 + pumps * 12))
                    .animation(reduceMotion ? nil : .spring(response: 0.29, dampingFraction: 0.6), value: pumps)
                    .position(center)
                    .gesture(DragGesture(minimumDistance: 0).updating($dragging) { _, active, _ in active = true }.onChanged { value in
                        guard pumps == 6 else { return }
                        offset = value.translation
                    }.onEnded { _ in
                        guard pumps == 6 else { return }
                        let end = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
                        if MeadowGeometry.distance(end, ring) < reach { missed = false; sway = 0; deliver() }
                        else { missed = true; withAnimation(reduceMotion ? nil : .spring(response: 0.35)) { offset = .zero } }
                    })
                    .accessibilityLabel(pumps == 6 ? "Full balloon. Drag to the ring." : "Balloon, \(pumps) of 6 pumps")
                    .accessibilityAction(named: "Move balloon into ring") { if pumps == 6 { deliver() } }
                    .accessibilityIdentifier("meadow-balloon-drag")
                VStack {
                    MeadowCaption(text: pumps < 6 ? "\(min(delivered + 1, goal)) of \(goal) · Tap the pump" : "Pull your balloon into the ring")
                    Spacer()
                    Button {
                        guard pumps < 6 else { return }
                        pumps = min(6, pumps + MeadowHelpPhysics.pumpIncrement(powered: power.active))
                        MeadowStyle.tick()
                    } label: {
                        VStack(spacing: 4) {
                            Image("meadow-pump").resizable().scaledToFit().frame(width: 78, height: 113)
                            Text(pumps < 6 ? "Pump · \(pumps)/6" : "All filled up!")
                                .font(.system(.body, design: .rounded).weight(.bold))
                                .padding(8).background(.white, in: Capsule())
                        }
                        .frame(minWidth: 110, minHeight: 145)
                    }
                    .buttonStyle(.plain).disabled(pumps == 6)
                    .accessibilityLabel("Pump balloon, \(pumps) of 6")
                    .accessibilityIdentifier("meadow-balloon-pump")
                    .padding(.bottom, 12)
                }
            }
        }
        .onReceive(swayClock) { _ in
            guard !reduceMotion, !dragging, !missed, !power.active, delivered >= 3,
                  scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
            sway += 1.0/30
        }
        .modifier(MeadowHelpControls(power: power, title: pumps < 6 ? "Big pumps" : "Big ring", id: "meadow-balloon-help", enabled: !dragging))
        .onChange(of: scenePhase) { if $0 != .active { offset = .zero } }
        .onChange(of: dragging) { held in if !held { offset = .zero } }
        .accessibilityElement(children: .contain)
    }

    private func deliver() {
        guard scenePhase == .active, speechGameProgress?.isMoveActive != false,
              pumps == 6, delivered < goal else { return }
        delivered += 1
        power.clear()
        pumps = 0
        offset = .zero
        MeadowStyle.tick()
        onMove()
        if delivered == goal { onComplete() }
    }
}

private struct MeadowFlower: View {
    @Environment(\.meadowVoice) private var voice
    let onMove: () -> Void
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var water: MeadowFlowerWater
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var prompt: String {
        ["Water the seed", "Grow the leaves", "Help a bud appear", "Open the flower", "One last drink", "You grew a flower!"][min(water.grown, 5)]
    }
    @State private var can: CGPoint?
    @State private var pouring = false
    @State private var carryingCan = false
    @State private var previousTick: Date?
    @StateObject private var power = StoryMovePower(duration: 10)
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    init(goal: Int, onMove: @escaping () -> Void, onComplete: @escaping () -> Void) {
        self.onMove = onMove; self.onComplete = onComplete
        _water = State(initialValue: MeadowFlowerWater(count: goal))
    }

    var body: some View {
        GeometryReader { geo in
            let origin = can ?? homeCan(geo.size)
            let target = water.current.map { bedPoint($0, size: geo.size) }
            let radius = water.catchRadius(width: geo.size.width, powered: power.active)
            let spout = CGPoint(x: origin.x - 21, y: origin.y + 13)
            let lands = target.map {
                spout.y < $0.y && water.isAligned(canX: origin.x, spoutX: spout.x, soilX: $0.x, radius: radius)
            } ?? false
            ZStack(alignment: .top) {
                MeadowCaption(text: "\(prompt) · Hold the can over the glow")
                if let target {
                    Ellipse().fill(MeadowStyle.teal.opacity(0.19))
                        .overlay(Ellipse().strokeBorder(MeadowStyle.teal, style: StrokeStyle(lineWidth: 2, dash: [5, 3])))
                        .frame(width: 2 * radius, height: 20).position(target)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    if voice.active {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.64, blue: 0.05))
                            .padding(4).background(.white.opacity(0.92), in: Circle())
                            .shadow(color: .yellow.opacity(lands && pouring ? 1 : 0.5), radius: lands && pouring ? 14 : 4)
                            .position(x: target.x + min(32, geo.size.width * 0.10), y: target.y - 64)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    if water.assistance > 0 {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundStyle(MeadowStyle.teal)
                            .position(x: target.x, y: target.y - 92)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                plant(in: geo.size)
                if let target, pouring, spout.y < target.y, water.reservoir > 0 {
                    Path { stream in
                        stream.move(to: spout)
                        stream.addLine(to: CGPoint(x: lands ? target.x : spout.x, y: target.y))
                    }
                    .stroke(.cyan, style: StrokeStyle(lineWidth: power.active ? 10 : 5, lineCap: .round, dash: [6, 4]))
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
                MeadowPainting(name: "game/flower-can-dry-v1")
                    .frame(width: 108, height: 86)
                    .rotationEffect(.degrees(pouring ? -19 : 0))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: pouring)
                    .contentShape(Rectangle()).position(origin)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("flower-bed"))
                        .onChanged { touch in
                            guard playing, let target else { return }
                            if !carryingCan {
                                carryingCan = true
                                guard water.beginPour(powered: power.active) else { return }
                                pouring = true
                            }
                            can = CGPoint(x: max(28, min(geo.size.width - 28, touch.location.x)),
                                          y: max(58, min(target.y - 24, touch.location.y)))
                        }.onEnded { _ in endPickup() })
                    .accessibilityLabel("Watering can")
                    .accessibilityHint("Drag and hold it above the highlighted flower.")
                    .accessibilityAction(named: "Water highlighted flower") {
                        guard playing, !pouring, water.beginPour(powered: power.active) else { return }
                        if water.pour(duration: 0.4, overSoil: true, gain: voice.growth) { bloom() }
                        else { water.stopPour() }
                    }
                    .accessibilityIdentifier("meadow-flower-can")
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            if playing && !pouring { water.refill(powered: power.active) }
                        } label: {
                            Label("Refill", systemImage: "drop.fill")
                        }
                            .buttonStyle(.bordered)
                            .disabled(pouring || water.reservoir >= water.capacity(powered: power.active) - 0.01)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("meadow-flower-refill")
                        ProgressView(value: water.reservoir, total: max(water.reservoir, water.capacity(powered: power.active)))
                            .tint(MeadowStyle.teal)
                            .accessibilityLabel("Water left in the can")
                    }
                    .padding(.horizontal, 12).background(.white.opacity(0.85), in: Capsule()).padding(8)
                }
            }
            .coordinateSpace(name: "flower-bed")
            .onReceive(clock) { now in
                guard playing, pouring, target != nil, water.reservoir > 0 else { previousTick = nil; return }
                let dt = max(0, min(0.05, now.timeIntervalSince(previousTick ?? now)))
                previousTick = now
                if water.pour(duration: dt, overSoil: lands, gain: voice.growth) { bloom() }
                else if water.reservoir <= 0 { stopPouring() }
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: "Gentle shower", id: "meadow-flower-help", enabled: !carryingCan))
        .onChange(of: scenePhase) { _ in endPickup() }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in endPickup() }
        .onDisappear(perform: endPickup)
    }

    private var playing: Bool { scenePhase == .active && speechGameProgress?.isMoveActive != false }
    private func homeCan(_ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * 0.22, y: max(93, size.height * 0.30))
    }
    private func bedPoint(_ index: Int, size: CGSize) -> CGPoint {
        CGPoint(x: size.width * 0.50, y: size.height * 0.68)
    }

    private func plant(in size: CGSize) -> some View {
        let bed = bedPoint(0, size: size)
        let height = min(250, size.width * 0.58, bed.y - 86)
        let fraction = water.current.map { water.amounts[$0] } ?? 1
        let stage = water.current == nil ? 5 : water.grown
        return ZStack(alignment: .bottom) {
            Ellipse().fill(Color.brown.opacity(0.68)).frame(width: 64, height: 15)
            if stage == 0 {
                Ellipse().fill(Color(red: 0.98, green: 0.81, blue: 0.53))
                    .overlay(Ellipse().stroke(.brown, lineWidth: 2))
                    .frame(width: 24, height: 14).rotationEffect(.degrees(-30)).padding(.bottom, 7)
            } else if stage == 1 {
                MeadowPainting(name: "game/flower-sprout").frame(height: height * 0.40)
            } else if stage < 4 {
                let stem = height * (stage == 2 ? 0.48 : 0.63)
                MeadowPainting(name: "game/flower-bloom").frame(height: stem / 0.54)
                    .frame(height: stem, alignment: .bottom).clipped()
                if stage == 3 {
                    Ellipse().fill(Color.pink).overlay(Ellipse().stroke(.white.opacity(0.5), lineWidth: 2))
                        .frame(width: 26, height: 39).offset(y: -stem + 7)
                }
            } else {
                MeadowPainting(name: "game/flower-bloom").frame(height: height * (stage == 4 ? 0.86 : 1))
            }
        }
        .scaleEffect(1 + 0.10 * fraction, anchor: .bottom)
        .animation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.65), value: stage)
        .frame(width: size.width, height: height, alignment: .bottom)
        .overlay(alignment: .bottom) {
            ProgressView(value: fraction).tint(MeadowStyle.teal)
                .frame(width: 88).padding(7).background(.white, in: Capsule()).offset(y: 30)
        }
        .position(x: bed.x, y: bed.y - height / 2 + 6)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(water.grown) of \(water.amounts.count) stages, \(Int(fraction * 100)) percent watered")
        .accessibilityIdentifier("meadow-flower-\(water.grown)")
    }

    private func stopPouring() { pouring = false; previousTick = nil; water.stopPour() }
    private func endPickup() { carryingCan = false; stopPouring() }
    private func bloom() {
        endPickup()
        MeadowStyle.tick()
        can = nil
        onMove()
        if water.current == nil { onComplete() }
    }
}

// BEGIN MEADOW_FLOWER_WATER
private struct MeadowFlowerWater {
    private(set) var amounts: [Double]
    private(set) var reservoir = 1.8
    private(set) var misses = 0
    private var emission = 0.0
    var current: Int? { amounts.firstIndex(where: { $0 < 1 }) }
    var grown: Int { current ?? amounts.count }
    var assistance: Int { misses >= 24 ? 2 : misses >= 9 ? 1 : 0 }

    init(count: Int) { amounts = Array(repeating: 0, count: count) }

    func capacity(powered: Bool) -> Double { powered ? 1.8 : 1 }
    func catchRadius(width: CGFloat, powered: Bool) -> CGFloat {
        max(24, min(42, width * 0.075)) * max(powered ? 2 : 1, assistance >= 1 ? 1.8 : 1)
    }
    func isAligned(canX: CGFloat, spoutX: CGFloat, soilX: CGFloat, radius: CGFloat) -> Bool {
        let canMargin = max(radius, 97 * (assistance >= 1 ? 0.55 : 0.35))
        return assistance >= 2 || abs(canX - soilX) <= canMargin || abs(spoutX - soilX) <= radius
    }

    mutating func refill(powered: Bool) { reservoir = max(reservoir, capacity(powered: powered)) }
    mutating func beginPour(powered: Bool) -> Bool {
        if reservoir <= 0 && assistance == 2 { refill(powered: powered) }
        guard reservoir > 0, current != nil else { return false }
        emission = 0.055
        return true
    }
    mutating func stopPour() { emission = 0 }

    /// Only water poured over soil grows a flower. Water otherwise spills.
    /// The child gets a fresh full can for the next heard move.
    mutating func pour(duration: Double, overSoil: Bool, gain: Double = 1) -> Bool {
        guard let current, duration > 0, duration.isFinite, reservoir > 0 else { return false }
        emission += duration
        while emission >= 0.055 && reservoir > 0 {
            emission -= 0.055
            reservoir = max(0, reservoir - 0.035)
            if overSoil {
                amounts[current] = min(1, amounts[current] + 0.03 * gain)
                if amounts[current] >= 1 {
                    if current + 1 < amounts.count { reservoir = 1.8 }
                    misses = 0
                    stopPour()
                    return true
                }
            } else { misses += 1 }
        }
        return false
    }
}
// END MEADOW_FLOWER_WATER

private struct MeadowRocket: View {
    @Environment(\.meadowVoice) private var voice
    let goal: Int
    let onMove: () -> Void
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var power = MeadowOptionalPower()
    @GestureState private var dragging = false
    @State private var planets = 0
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var direction: CGFloat = Bool.random() ? -1 : 1
    @State private var planetOrder = ["rocket-planet-mint-v1", "rocket-planet-lavender-v1", "space-planet-ring"].shuffled()
    @State private var drift: CGFloat = 0
    private let orbitClock = Timer.publish(every: 1.0/30, on: .main, in: .common).autoconnect()
    @State private var misses = 0
    @State private var pull = CGSize.zero
    @State private var flight: CGPoint?
    @State private var flying = false
    @State private var flightTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let start = MeadowBoardLayout.launchPoint(geo.size)
            let target = MeadowBoardLayout.planet(planets, size: geo.size, direction: direction, drift: sin(drift))
            let rocketHeight = min(120, geo.size.height * 0.28)
            let planetSize = min(target.y * 2 - 104, min(target.x, geo.size.width - target.x) * 1.95, MeadowHelpPhysics.rocketRadius(base: 120, powered: power.active))
            let aim = predicted(start: start, pull: pull, size: geo.size, target: target)
            let destination = voice.destination(aim, target: target, radius: landingRadius)
            let locked = pull.height > 18 && destination == target
            ZStack(alignment: .top) {
                MeadowPainting(name: "game/" + planetOrder[planets % planetOrder.count])
                    .frame(width: planetSize, height: planetSize).position(target)
                    .accessibilityHidden(true)
                if voice.active {
                    let rim = min(landingRadius + 16, min(target.x, geo.size.width - target.x, target.y - 46) - 4)
                    MeadowHalo(diameter: max(0, rim * 2), linked: locked,
                               tint: Color(red: 0.34, green: 0.26, blue: 0.77), symbol: "scope", badgeBelow: true)
                        .position(target)
                }
                if pull.height > 10 || misses > 0 || power.active {
                    Path { path in path.move(to: start); path.addLine(to: destination) }
                        .stroke(voice.active && locked ? Color.yellow : .white.opacity(0.8),
                                style: StrokeStyle(lineWidth: locked && voice.active ? 5 : 3, dash: [5, 8]))
                        .allowsHitTesting(false)
                }
                ZStack {
                    if flying {
                        MeadowPainting(name: "game/rocket-flame")
                            .frame(height: rocketHeight * 0.49)
                            .offset(y: rocketHeight * 0.62)
                    }
                    Image("meadow-rocket").resizable().scaledToFit()
                }
                .frame(width: rocketHeight * 0.65, height: rocketHeight)
                .rotationEffect(.degrees(flying ? 0 : -Double(pull.width) * 0.42))
                    .position(flight ?? CGPoint(x: start.x + pull.width, y: start.y + pull.height))
                    .gesture(DragGesture(minimumDistance: 2).updating($dragging) { _, active, _ in active = true }.onChanged { value in
                        guard !flying else { return }
                        pull = CGSize(width: max(-75, min(75, value.translation.width)), height: max(0, min(100, value.translation.height)))
                    }.onEnded { _ in
                        guard !flying, pull.height > 18 else { pull = .zero; return }
                        let aim = predicted(start: start, pull: pull, size: geo.size, target: target)
                        launch(start: start, end: voice.destination(aim, target: target, radius: landingRadius), target: target)
                    })
                    .accessibilityLabel("Rocket. Pull down to aim, then release.")
                    .accessibilityAction(named: "Launch toward the planet") { launch(start: start, end: target, target: target) }
                    .accessibilityIdentifier("meadow-rocket-launch")
                MeadowCaption(text: "\(planets) of \(goal) planets · \(misses == 0 ? "Pull down to aim" : "Try the dotted path")")
            }
        }
        .onReceive(orbitClock) { _ in
            guard planets == 4, !flying, !dragging, !reduceMotion, misses == 0, !power.active,
                  scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
            drift += 0.9 / 30
        }
        .modifier(MeadowHelpControls(power: power, title: "Big ring", id: "meadow-rocket-help", enabled: !flying && !dragging, maximumDelta: 0.045))
        .accessibilityElement(children: .contain)
        .onDisappear { flightTask?.cancel(); flightTask = nil }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                flightTask?.cancel()
                flightTask = nil
                flying = false
                flight = nil
                pull = .zero
            }
        }
    }

    private func predicted(start: CGPoint, pull: CGSize, size: CGSize, target: CGPoint) -> CGPoint {
        if misses >= 2 { return target }
        // A 100-point pull must reach the planet even on a tall iPad.
        let verticalGain = max(4.2, (start.y - target.y) / 100)
        return CGPoint(x: min(size.width - 25, max(25, start.x - pull.width * 3.5)),
                       y: max(40, start.y - pull.height * verticalGain))
    }

    private var landingRadius: CGFloat {
        max(misses > 0 ? 95 : 72, MeadowHelpPhysics.rocketRadius(base: 72, powered: power.active))
    }

    private func launch(start: CGPoint, end: CGPoint, target: CGPoint) {
        guard !flying, planets < goal, scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
        flying = true
        flight = start
        pull = .zero
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.65)) { flight = end }
        let radius = landingRadius
        flightTask = Task { @MainActor in
            do { try await Task.sleep(nanoseconds: reduceMotion ? 120_000_000 : 700_000_000) }
            catch { return }
            guard !Task.isCancelled else { return }
            guard scenePhase == .active, speechGameProgress?.isMoveActive != false else {
                flying = false; flight = nil; return
            }
            if MeadowGeometry.distance(end, target) < radius {
                planets += 1
                misses = 0
                MeadowStyle.tick()
                onMove()
            } else { misses += 1 }
            flying = false
            flight = nil
            if planets == goal { onComplete() }
        }
    }
}

private enum MeadowBoardLayout {
    static func launchPoint(_ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * 0.5, y: size.height * 0.68)
    }

    static func partyRadius(_ size: CGSize) -> CGFloat {
        min(43, max(29, size.width * 0.105))
    }

    static func partyRing(_ index: Int, size: CGSize, sway: CGFloat = 0) -> CGPoint {
        let slot = index % 5
        let padding = partyRadius(size) * 1.3 + 5
        let x: CGFloat = [0.5, 0.32, 0.68, 0.14, 0.86][slot]
        let y: CGFloat = [0, 12, 12, 34, 34][slot]
        let center = size.width * (x + (slot >= 3 ? sway * 0.05 : 0))
        let base = max(56 + padding, min(155, size.height * 0.23))
        return CGPoint(x: max(padding, min(size.width - padding, center)), y: min(size.height * 0.65 - padding, base + y))
    }

    static func planet(_ index: Int, size: CGSize, direction: CGFloat = 1, drift: CGFloat = 0) -> CGPoint {
        let slot = index % 5
        let offset: CGFloat = [0, -0.12, 0.20, -0.26, 0][slot]
        let rise: CGFloat = [0.46, 0.55, 0.60, 0.66, 0.60][slot]
        let dx = direction * offset + (slot == 4 ? 0.14 * drift : 0)
        let start = launchPoint(size)
        let y = max(100, start.y - min(445, rise * (size.height - 50) * 0.85))
        return CGPoint(x: size.width * (0.5 + dx), y: y)
    }

    static func star(_ point: CGPoint, size: CGSize) -> CGPoint {
        let height = max(0, size.height - 68)
        return CGPoint(x: point.x * size.width, y: 58 + point.y * height)
    }

    // Derive centers from actual diameters. Percentage-only positions left
    // daylight between the snowballs on tall boards and buried them on small ones.
    static func snowDiameters(_ size: CGSize) -> [CGFloat] {
        let scale = min(1.25, size.width / 320, size.height / 480)
        return [118, 92, 70].map { CGFloat($0) * scale }
    }

    static func snowCenters(_ size: CGSize) -> [CGPoint] {
        let diameters = snowDiameters(size)
        let middle = max(size.height * 0.47, 52 + diameters[2] * 2.45)
        let x = size.width * 0.53
        return [CGPoint(x: x, y: middle + (diameters[0] + diameters[1]) * 0.425),
                CGPoint(x: x, y: middle),
                CGPoint(x: x, y: middle - (diameters[1] + diameters[2]) * 0.425)]
    }
}

private struct MeadowSnowman: View {
    @Environment(\.meadowVoice) private var voice
    @Environment(\.speechGameProgress) private var speechGameProgress
    let goal: Int
    let onMove: () -> Void
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var power = MeadowOptionalPower()
    @GestureState private var rolling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stacked = 0
    @State private var travel: CGFloat = 0
    @State private var offset = CGSize.zero
    @State private var previous = CGSize.zero
    @State private var face: Set<String> = []
    @State private var clothes: Set<String> = []
    @State private var heldPiece: String?
    @State private var pieceOffset = CGSize.zero

    private var tray: [String] {
        if stacked == 3 { return ["coal", "nose"] }
        switch clothes.count {
        case 0: return ["hat", "party", "crown"]
        case 1: return ["scarf", "bow"]
        default: return ["arms"]
        }
    }

    private var prompt: String {
        if stacked < 3 {
            return travel < 180 ? "Roll your snowball · \(stacked) of 3 stacked" : "Lift it onto the glowing spot"
        }
        if stacked == 3 { return "Drag on the eyes, smile and carrot." }
        switch clothes.count {
        case 0: return "Choose a hat and drag it on."
        case 1: return "A cozy scarf or a bow tie?"
        case 2: return "Add the twig arms!"
        default: return "Hello, snowy friend!"
        }
    }

    var body: some View {
        GeometryReader { geo in
            let home = CGPoint(x: geo.size.width * 0.23, y: geo.size.height * 0.84)
            let targets = MeadowBoardLayout.snowCenters(geo.size)
            let diameters = MeadowBoardLayout.snowDiameters(geo.size)
            ZStack(alignment: .top) {
                MeadowCaption(text: prompt)
                if clothes.contains("arms") { accessory("arms", size: geo.size) }
                ForEach(0..<3) { index in
                    if index < stacked {
                        MeadowPainting(name: "game/snowman-ball-clean-v1")
                            .frame(width: diameters[index], height: diameters[index]).position(targets[index])
                    } else if index == stacked && !voice.active {
                        Circle().strokeBorder(MeadowStyle.teal, style: StrokeStyle(lineWidth: 4, dash: [6, 5]))
                            .background(Circle().fill(.white.opacity(0.5)))
                            .frame(width: diameters[index], height: diameters[index]).position(targets[index])
                    }
                }.accessibilityHidden(true)
                if stacked < 3 {
                    if voice.active {
                        let ball = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
                        let reach = snowReach(diameters[stacked] * 0.65, accessory: false)
                        if travel >= 180 { MeadowTrail(from: ball, to: targets[stacked]) }
                        MeadowHalo(diameter: diameters[stacked],
                                   linked: travel >= 180 && MeadowGeometry.distance(ball, targets[stacked]) < reach,
                                   symbol: "snowflake").background(.white.opacity(0.50), in: Circle())
                            .allowsHitTesting(false)
                            .position(targets[stacked])
                        Circle().trim(from: 0, to: min(1, travel / 180))
                            .stroke(MeadowStyle.teal, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .frame(width: 52 + min(1, travel / 180) * 48, height: 52 + min(1, travel / 180) * 48)
                            .rotationEffect(.degrees(-90)).position(ball)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    MeadowPainting(name: "game/snowman-ball-clean-v1")
                        .frame(width: 44 + min(1, travel / 180) * 48, height: 44 + min(1, travel / 180) * 48)
                        .rotationEffect(.radians(reduceMotion ? 0 : Double(offset.width / 32)))
                        .contentShape(Circle())
                        .position(x: home.x + offset.width, y: home.y + offset.height)
                        .gesture(DragGesture(minimumDistance: 0).updating($rolling) { _, active, _ in active = true }.onChanged { value in
                            guard scenePhase == .active else { return }
                            power.touch()
                            travel = min(180, travel + hypot(value.translation.width - previous.width, value.translation.height - previous.height) * MeadowHelpPhysics.snowGrowth(powered: power.active))
                            previous = value.translation
                            offset = value.translation
                        }.onEnded { _ in
                            guard scenePhase == .active, stacked < 3 else { return }
                            let end = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
                            if travel >= 180 && MeadowGeometry.distance(end, targets[stacked]) < snowReach(diameters[stacked] * 0.65, accessory: false) { stack() }
                            offset = .zero
                            previous = .zero
                        })
                        .accessibilityLabel("Snowball, \(Int(min(1, travel / 180) * 100)) percent rolled")
                        .accessibilityAction(named: "Roll snowball") { power.touch(); travel = min(180, travel + 60 * MeadowHelpPhysics.snowGrowth(powered: power.active)) }
                        .accessibilityAction(named: "Stack snowball") { if travel >= 180 { stack() } }
                        .accessibilityIdentifier("meadow-snowman-ball")
                }
                if goal > 3 {
                    ForEach(face.union(clothes).subtracting(["arms"]).sorted(), id: \.self) { part in
                        accessory(part, size: geo.size)
                    }
                    if stacked >= 3, stacked < goal {
                        let parts = tray
                        ForEach(Array(parts.enumerated()), id: \.element) { index, part in
                            if !(stacked == 3 ? face : clothes).contains(part) {
                                let home = CGPoint(x: geo.size.width * (CGFloat(index) + 0.5) / CGFloat(parts.count), y: geo.size.height * 0.87)
                                if voice.active && heldPiece == part {
                                    let goal = pieceTarget(part, size: geo.size)
                                    let from = CGPoint(x: home.x + pieceOffset.width, y: home.y + pieceOffset.height)
                                    MeadowTrail(from: from, to: goal)
                                    MeadowHalo(diameter: 56,
                                               linked: MeadowGeometry.distance(from, goal) < snowReach(70, accessory: true),
                                               symbol: "snowflake").position(goal)
                                }
                                MeadowSnowPiece(kind: part).frame(width: 64, height: 70)
                                    .padding(6).background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 15))
                                    .position(x: home.x + (heldPiece == part ? pieceOffset.width : 0), y: home.y + (heldPiece == part ? pieceOffset.height : 0))
                                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                        guard scenePhase == .active, heldPiece == nil || heldPiece == part else { return }
                                        power.touch(); heldPiece = part; pieceOffset = value.translation
                                    }.onEnded { _ in
                                        guard scenePhase == .active, heldPiece == part else { return }
                                        let end = CGPoint(x: home.x + pieceOffset.width, y: home.y + pieceOffset.height)
                                        if MeadowGeometry.distance(end, pieceTarget(part, size: geo.size)) < snowReach(70, accessory: true) { place(part) }
                                        heldPiece = nil; pieceOffset = .zero
                                    })
                                    .accessibilityLabel(MeadowSnowPiece.name(part))
                                    .accessibilityAction(named: "Place on the snowman") { place(part) }
                                    .accessibilityIdentifier("meadow-snowman-\(part)")
                            }
                        }
                    }
                }
            }
        }
        .modifier(MeadowHelpControls(power: power, title: "Snowy help", id: "meadow-snowman-help", enabled: !rolling && heldPiece == nil, waitForTouch: true))
        .accessibilityElement(children: .contain)
        .onChange(of: scenePhase) { _ in heldPiece = nil; pieceOffset = .zero; offset = .zero; previous = .zero }
        .onChange(of: rolling) { if !$0 { offset = .zero; previous = .zero } }
    }

    private func snowReach(_ radius: CGFloat, accessory: Bool) -> CGFloat {
        voice.snowReach(MeadowHelpPhysics.snowMagnet(base: radius, accessory: accessory, powered: power.active))
    }

    private func stack() {
        guard scenePhase == .active, speechGameProgress?.isMoveActive != false, stacked < 3 else { return }
        power.touch()
        stacked += 1
        travel = 0
        offset = .zero
        MeadowStyle.tick()
        onMove()
        if stacked == goal { onComplete() }
    }

    private func accessory(_ part: String, size: CGSize) -> some View {
        let width = pieceWidth(part, size: size)
        return MeadowSnowPiece(kind: part)
            .frame(width: width, height: part == "coal" ? width * 0.825 : width)
            .position(pieceTarget(part, size: size))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // Anchor the painted brim, knot and carrot base to the scaled snowballs.
    private func pieceWidth(_ part: String, size: CGSize) -> CGFloat {
        let diameters = MeadowBoardLayout.snowDiameters(size)
        let r = diameters[2] / 2
        switch part {
        case "arms": return diameters[0] * 2.35
        case "coal": return r * 1.55
        case "nose": return r * 0.95
        case "bow": return r * 1.30
        case "scarf": return r * 2.62
        case "party": return r * 2.025
        case "crown": return r * 1.755
        default: return r * 2.25
        }
    }

    private func pieceTarget(_ part: String, size: CGSize) -> CGPoint {
        let centers = MeadowBoardLayout.snowCenters(size)
        let head = centers[2]
        let r = MeadowBoardLayout.snowDiameters(size)[2] / 2
        let w = pieceWidth(part, size: size)
        switch part {
        case "arms": return CGPoint(x: head.x, y: centers[1].y - w * 0.1285)
        case "nose": return CGPoint(x: head.x + r * 0.432, y: head.y + r * 0.07)
        case "coal": return head
        case "bow": return CGPoint(x: head.x, y: head.y + r * 0.96)
        case "scarf": return CGPoint(x: head.x - w * 0.05, y: head.y + r * 0.82 + w * 0.081)
        default:
            let brim: CGFloat = part == "hat" ? 0.855 : part == "party" ? 0.93 : 0.891
            return CGPoint(x: head.x, y: head.y - r * 0.881 - w * (brim - 0.5))
        }
    }

    private func place(_ part: String) {
        guard scenePhase == .active, speechGameProgress?.isMoveActive != false, stacked >= 3, stacked < goal else { return }
        power.touch()
        if stacked == 3 {
            guard ["coal", "nose"].contains(part), !face.contains(part) else { return }
            face.insert(part); MeadowStyle.tick()
            if face.count == 2 { stacked += 1; onMove(); if stacked == goal { onComplete() } }
        } else {
            let allowed = clothes.isEmpty ? ["hat", "party", "crown"] : clothes.count == 1 ? ["scarf", "bow"] : ["arms"]
            guard allowed.contains(part) else { return }
            clothes.insert(part); MeadowStyle.tick()
            if clothes.count == 3 { stacked += 1; onMove(); if stacked == goal { onComplete() } }
        }
    }
}

private struct MeadowSnowPiece: View {
    let kind: String
    static func name(_ kind: String) -> String {
        ["coal": "Coal face", "nose": "Carrot nose", "hat": "Top hat", "party": "Party hat", "crown": "Crown", "scarf": "Scarf", "bow": "Bow tie", "arms": "Twig arms"][kind] ?? kind
    }
    var body: some View {
        Group {
            if kind == "coal" {
                GeometryReader { geo in
                    Path { path in
                        for p in [CGPoint(x: 0.28,y: 0.3),.init(x: 0.72,y: 0.3),.init(x: 0.3,y: 0.67),.init(x: 0.5,y: 0.75),.init(x: 0.7,y: 0.67)] {
                            path.addEllipse(in: CGRect(x: p.x * geo.size.width - 3, y: p.y * geo.size.height - 3, width: 6, height: 6))
                        }
                    }.fill(Color.black.opacity(0.85))
                }
            } else {
                switch kind {
                case "nose": MeadowPainting(name: "game/snowman-carrot-v1")
                case "arms": MeadowPainting(name: "game/snowman-twig-arms-v1")
                case "scarf": MeadowPainting(name: "game/snowman-scarf-v1")
                case "party": MeadowPainting(name: "hat-party")
                case "crown": MeadowPainting(name: "hat-crown")
                case "bow": MeadowPainting(name: "hat-bow")
                default: MeadowPainting(name: "hat-tophat")
                }
            }
        }
    }
}

private struct MeadowTrain: View {
    @Environment(\.meadowVoice) private var voice
    let goal: Int
    let onMove: () -> Void
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var position = 0.08
    @State private var station = 0
    @State private var driving = false
    @State private var misses = 0
    @State private var previousTick: Date?
    @State private var easyStops: TimeInterval = 0
    private var inStation: Bool {
        station < goal && abs(position - stops[station]) < (easyStops > 0 ? 0.14 : misses > 0 ? 0.075 : 0.055)
    }

    private var stops: [Double] {
        if goal == 3 { return [0.30, 0.57, 0.84] }
        return (0..<goal).map { 0.20 + Double($0) * 0.64 / Double(max(1, goal - 1)) }
    }
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    @GestureState private var holdingDrive = false
    @GestureState private var passengerOffset = CGSize.zero
    @State private var boarding = false
    @State private var drops = 0
    @State private var friends = ["bunny","cat","lion","penguin","frog","bee","dino","dragon","octopus","panda","unicorn"].shuffled()

    var body: some View {
        VStack(spacing: 0) {
            MeadowCaption(text: boarding ? "Drag your friend into the door!" : driving && inStation ? "Let go now!" : "\(station) of \(goal) aboard · Hold to drive")
            trainTrack
            if boarding {
                Label("All aboard!", systemImage: "arrow.up.circle.fill")
                    .font(.title3.bold()).padding(12).background(.white, in: Capsule())
                    .frame(height: 136)
            } else { driveControls }
        }
        .onChange(of: holdingDrive) { held in
            if !held { driving = false; previousTick = nil }
        }
        .onReceive(clock) { now in
            guard scenePhase == .active, driving, station < goal, speechGameProgress?.isMoveActive != false
            else { previousTick = nil; return }
            let dt = max(0, min(0.06, now.timeIntervalSince(previousTick ?? now)))
            previousTick = now
            let velocity = easyStops > 0 ? 0.07 : misses > 0 ? 0.10 : 0.14
            easyStops = max(0, easyStops - dt)
            advance(dt * voice.velocity(velocity, distance: abs(position - stops[station])))
        }
        .onChange(of: scenePhase) { _ in driving = false; previousTick = nil }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in driving = false; previousTick = nil }
        .onDisappear { driving = false; previousTick = nil }
    }

    // The engine rides with the camera. The stop and the waiting friend
    // approach together. Releasing at the platform unlocks the coach door.
    private var trainTrack: some View {
        GeometryReader { geo in
            let size = geo.size
            let width = min(size.width * 0.95, size.height * 1.42)
            let trainY = size.height * 0.36
            let door = CGPoint(x: size.width * 0.5 + width * 0.021, y: trainY)
            let distance = station < goal ? stops[station] - position : 0
            let home = CGPoint(x: min(size.width - 37, max(37, door.x + distance * size.width * 2.1)), y: size.height * 0.81)
            ZStack {
                Path { path in
                    let y = trainY + width * 0.15
                    path.move(to: CGPoint(x: -20, y: y))
                    path.addLine(to: CGPoint(x: size.width + 20, y: y))
                }
                .stroke(.brown, style: StrokeStyle(lineWidth: 14, dash: [7, 8], dashPhase: position * size.width * 4))
                Capsule().fill(MeadowStyle.ink)
                    .frame(height: 4).position(x: size.width / 2, y: trainY + width * 0.14)
                RoundedRectangle(cornerRadius: 14).fill(Color.brown.opacity(0.8))
                    .frame(width: size.width * 0.56, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.6), lineWidth: 2))
                    .position(x: home.x, y: home.y + 28)
                Color(red: 0.71, green: 0.88, blue: 0.87)
                    .frame(width: width * 0.296, height: width * 0.086)
                    .position(x: size.width / 2 - width * 0.255, y: trainY - width * 0.019)
                ForEach(0..<station, id: \.self) { i in
                    rider(i, side: width * 0.069)
                        .position(x: size.width / 2 - width * 0.373 + Double(i) * width * 0.058, y: trainY - width * 0.012)
                }
                Image("meadow-train").resizable().scaledToFit()
                    .frame(width: width, height: width * 0.4)
                    .position(x: size.width / 2, y: trainY)
                if station < goal {
                    if boarding {
                        let radius = doorRadius(width)
                        Circle().stroke(.yellow, lineWidth: 4).shadow(color: .yellow, radius: 5)
                            .frame(width: radius * 2, height: radius * 2).position(door)
                        MeadowTrail(from: home, to: door, tint: .white)
                    } else {
                        Image(systemName: inStation ? "checkmark.circle.fill" : "arrowtriangle.down.fill")
                            .font(.title).foregroundStyle(inStation ? Color.green : .yellow)
                            .shadow(color: .black.opacity(0.4), radius: 2)
                            .position(x: home.x, y: home.y - min(47, size.height * 0.2))
                    }
                    rider(station, side: min(94, size.height * 0.36))
                        .frame(minWidth: 64, minHeight: 64).contentShape(Rectangle())
                        .shadow(color: .black.opacity(0.28), radius: 4, y: 5)
                        .position(home)
                        .offset(passengerOffset)
                        .gesture(DragGesture(minimumDistance: 2)
                            .updating($passengerOffset) { touch, offset, _ in
                                if boarding { offset = touch.translation }
                            }
                            .onEnded { touch in
                                guard boarding, scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
                                let p = CGPoint(x: home.x + touch.translation.width, y: home.y + touch.translation.height)
                                if MeadowGeometry.distance(p, door) <= doorRadius(width) ||
                                    (drops >= 2 && p.y < home.y - 20 && abs(p.x - door.x) < width * 0.45) {
                                    boardPassenger()
                                } else { drops += 1 }
                            })
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Waiting \(friends[station]). Drag into the coach door.")
                        .accessibilityAction(named: "Board passenger", boardPassenger)
                        .accessibilityIdentifier("meadow-train-passenger")
                }
            }
        }
    }

    private func rider(_ index: Int, side: CGFloat) -> some View {
        Group {
            if let sprite = NativeSetupArtworkLoader.image(path: "/assets/crafted/buddy-\(friends[index])-sit.webp") {
                Image(uiImage: sprite).resizable().scaledToFit()
            } else { Image("buddy-\(friends[index])").resizable().scaledToFit() }
        }
        .frame(width: side, height: side)
    }

    private func doorRadius(_ width: CGFloat) -> CGFloat {
        max(24, width * 0.075) * (easyStops > 0 || drops >= 2 ? 2.25 : drops > 0 ? 1.5 : 1)
    }

    private func brake() {
        driving = false
        previousTick = nil
        guard scenePhase == .active, station < goal, speechGameProgress?.isMoveActive != false else { return }
        guard inStation else { misses += 1; return }
        position = stops[station]
        boarding = true
        MeadowStyle.tick()
    }

    private func boardPassenger() {
        guard boarding, inStation, scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
        boarding = false
        drops = 0
        stop()
    }

    private var driveControls: some View {
        VStack(spacing: 8) {
            Text(voice.active && driving && inStation ? "Let go!" : "Hold to drive").font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 60)
                .background(driving ? MeadowStyle.teal.opacity(0.75) : MeadowStyle.teal, in: RoundedRectangle(cornerRadius: 22))
                .contentShape(RoundedRectangle(cornerRadius: 22))
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($holdingDrive) { _, held, _ in held = true }
                    .onChanged { _ in if speechGameProgress?.isMoveActive != false { driving = true } }
                    .onEnded { _ in brake() })
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Drive train. Stop at station \(min(station + 1, goal)).")
                .accessibilityAction { guard scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }; advance(0.03); if inStation { brake() } }
                .accessibilityIdentifier("meadow-train-drive")
            HStack(spacing: 16) {
                Button("Brake") { brake() }.font(.body.bold()).frame(minHeight: 44)
                    .accessibilityIdentifier("meadow-train-brake")
                if let requestHelp = speechGameProgress?.requestHelp {
                    Button("Easy stops") {
                        _ = requestHelp { earned in
                            if earned { easyStops = 10 }
                        }
                    }
                    .frame(minHeight: 44)
                    .disabled(holdingDrive || driving)
                    .accessibilityIdentifier("meadow-train-help")
                }
            }
            .buttonStyle(.bordered)
            .padding(.horizontal, 12)
            .background(.white.opacity(0.94), in: Capsule())
        }.padding(12)
    }

    private func advance(_ amount: Double) {
        guard station < goal else { return }
        position += amount
        if position > stops[station] + (easyStops > 0 ? 0.14 : 0.08) {
            driving = false
            misses += 1
            position = max(0.08, stops[station] - 0.20)
        }
    }

    private func nudge() {
        guard station < goal else { return }
        advance(0.03)
        if abs(position - stops[station]) < 0.05 { stop() }
    }

    private func stop() {
        driving = false
        previousTick = nil
        guard station < goal, scenePhase == .active, speechGameProgress?.isMoveActive != false,
              abs(position - stops[station]) < (easyStops > 0 ? 0.14 : misses > 0 ? 0.075 : 0.055) else { return }
        position = stops[station]
        station += 1
        misses = 0
        easyStops = 0
        MeadowStyle.tick()
        onMove()
        if station == goal { onComplete() }
    }
}

private struct MeadowStars: View {
    @Environment(\.meadowVoice) private var voice
    let goal: Int
    let guided: Bool
    let onMove: () -> Void
    let onComplete: () -> Void
    @StateObject private var power = MeadowOptionalPower()
    @Environment(\.scenePhase) private var scenePhase
    @GestureState private var tracing = false
    @State private var picture = 0
    @State private var deck = MeadowSkyDeck.draw()
    @Environment(\.speechGameProgress) private var progress
    @State private var slips = 0
    private var pictureID: Int { guided ? deck[picture % deck.count] : picture % previewPictures.count }
    @State private var connected = 0
    @State private var lastTouch: CGPoint?
    private let previewPictures: [[CGPoint]] = [
        [CGPoint(x: 0.18, y: 0.65), CGPoint(x: 0.50, y: 0.25), CGPoint(x: 0.82, y: 0.65), CGPoint(x: 0.18, y: 0.65)],
        [CGPoint(x: 0.20, y: 0.70), CGPoint(x: 0.20, y: 0.42), CGPoint(x: 0.50, y: 0.20), CGPoint(x: 0.80, y: 0.42), CGPoint(x: 0.80, y: 0.70), CGPoint(x: 0.20, y: 0.70)],
        [CGPoint(x: 0.50, y: 0.18), CGPoint(x: 0.82, y: 0.48), CGPoint(x: 0.50, y: 0.80), CGPoint(x: 0.18, y: 0.48), CGPoint(x: 0.50, y: 0.18)]
    ]
    private let previewNames = ["A mountain!", "A little house!", "A bright kite!"]
    // Additional paths are authored public/stars.js pictures, not new prompts.
    private var pictures: [[CGPoint]] {
        if !guided { return previewPictures }
        return [
            [.init(x: 0.2,y: 0.84),.init(x: 0.5,y: 0.16),.init(x: 0.8,y: 0.84),.init(x: 0.2,y: 0.84)],
            [.init(x: 0.28,y: 0.86),.init(x: 0.28,y: 0.14),.init(x: 0.8,y: 0.3),.init(x: 0.28,y: 0.46)],
            [.init(x: 0.5,y: 0.12),.init(x: 0.84,y: 0.46),.init(x: 0.5,y: 0.84),.init(x: 0.16,y: 0.46),.init(x: 0.5,y: 0.12)],
            [.init(x: 0.2,y: 0.84),.init(x: 0.2,y: 0.42),.init(x: 0.5,y: 0.14),.init(x: 0.8,y: 0.42),.init(x: 0.8,y: 0.84),.init(x: 0.2,y: 0.84)],
            [.init(x: 0.5,y: 0.14),.init(x: 0.5,y: 0.66),.init(x: 0.84,y: 0.66),.init(x: 0.7,y: 0.86),.init(x: 0.28,y: 0.86),.init(x: 0.14,y: 0.66)],
            [.init(x: 0.5,y: 0.12),.init(x: 0.7,y: 0.4),.init(x: 0.7,y: 0.8),.init(x: 0.3,y: 0.8),.init(x: 0.3,y: 0.4),.init(x: 0.5,y: 0.12)],
            [.init(x: 0.18,y: 0.82),.init(x: 0.4,y: 0.3),.init(x: 0.56,y: 0.56),.init(x: 0.7,y: 0.4),.init(x: 0.82,y: 0.82),.init(x: 0.18,y: 0.82)],
            [.init(x: 0.5,y: 0.12),.init(x: 0.72,y: 0.82),.init(x: 0.16,y: 0.38),.init(x: 0.84,y: 0.38),.init(x: 0.28,y: 0.82),.init(x: 0.5,y: 0.12)],
            [.init(x: 0.18,y: 0.3),.init(x: 0.36,y: 0.5),.init(x: 0.6,y: 0.26),.init(x: 0.86,y: 0.5),.init(x: 0.6,y: 0.74),.init(x: 0.36,y: 0.5),.init(x: 0.18,y: 0.7)],
            [.init(x: 0.5,y: 0.84),.init(x: 0.16,y: 0.44),.init(x: 0.3,y: 0.2),.init(x: 0.5,y: 0.34),.init(x: 0.7,y: 0.2),.init(x: 0.84,y: 0.44),.init(x: 0.5,y: 0.84)],
            [.init(x: 0.22,y: 0.84),.init(x: 0.22,y: 0.28),.init(x: 0.38,y: 0.44),.init(x: 0.62,y: 0.44),.init(x: 0.78,y: 0.28),.init(x: 0.78,y: 0.84),.init(x: 0.22,y: 0.84)],
            [.init(x: 0.18,y: 0.76),.init(x: 0.18,y: 0.32),.init(x: 0.34,y: 0.52),.init(x: 0.5,y: 0.26),.init(x: 0.66,y: 0.52),.init(x: 0.82,y: 0.32),.init(x: 0.82,y: 0.76),.init(x: 0.18,y: 0.76)]
        ]
    }
    private var names: [String] { guided ? ["A tent!", "A flag!", "A kite!", "A house!", "A boat!", "A rocket!", "A mountain!", "A star!", "A fish!", "A heart!", "A cat!", "A crown!"] : previewNames }

    var body: some View {
        GeometryReader { geo in
            let points = pictures[pictureID].map { MeadowBoardLayout.star($0, size: geo.size) }
            let done = connected == points.count
            ZStack(alignment: .top) {
                Path { path in
                    guard connected > 0 else { return }
                    path.move(to: points[0])
                    for point in points.prefix(connected).dropFirst() { path.addLine(to: point) }
                }.stroke(Color.yellow, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                if !done, connected > 0, let hand = lastTouch {
                    Path { p in p.move(to: points[connected - 1]); p.addLine(to: hand) }
                        .stroke(.yellow.opacity(0.7), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                }
                if points.indices.contains(connected) {
                    let next = points[connected]
                    if connected > 0 {
                        MeadowTrail(from: lastTouch ?? points[connected - 1], to: next,
                                    tint: Color(red: 0.99, green: 0.67, blue: 0.13))
                    }
                    MeadowHalo(diameter: 60, tint: Color(red: 0.43, green: 0.28, blue: 0.78),
                               symbol: "sparkles").position(next)
                }
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    Image(systemName: "star.fill")
                        .font(.system(size: index == connected ? 34 : 22))
                        .shadow(color: .yellow.opacity(index <= connected ? 0.9 : 0), radius: index == connected ? 14 : 7)
                        .foregroundStyle(index <= connected ? Color.yellow : Color.white.opacity(0.55))
                        .padding(9).background(Circle().fill(index == connected ? .white.opacity(0.18) : .clear))
                        .position(point).accessibilityHidden(true)
                }
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).updating($tracing) { _, active, _ in active = true }.onChanged { value in
                        guard connected < points.count, scenePhase == .active, progress?.isMoveActive != false else { return }
                        let previous = lastTouch ?? value.location
                        var next = connected
                        let reach = voice.starReach(MeadowHelpPhysics.starReach(base: slips > 0 ? 44 : 32, powered: power.active))
                        if connected > 0, slips < 2,
                           MeadowGeometry.segmentDistance(value.location, from: points[connected - 1], to: points[connected]) > reach * 1.4 {
                            if lastTouch != nil { slips += 1 }
                            lastTouch = nil
                            return
                        }
                        if connected > 0, lastTouch == nil, slips < 2,
                           MeadowGeometry.distance(value.location, points[connected - 1]) > reach { return }
                        while next < points.count && MeadowGeometry.segmentDistance(points[next], from: previous, to: value.location) < reach { next += 1 }
                        if next != connected { connected = next; slips = 0; MeadowStyle.tick() }
                        lastTouch = value.location
                    }.onEnded { _ in
                        if connected > 0, connected < points.count, let hand = lastTouch,
                           MeadowGeometry.distance(hand, points[connected - 1]) > 20 { slips += 1 }
                        lastTouch = nil
                    })
                    .accessibilityLabel("Trace picture \(picture + 1). \(connected) of \(points.count) stars connected.")
                    .accessibilityAction(named: "Connect next star") { if !done { connected += 1; MeadowStyle.tick() } }
                    .accessibilityIdentifier("meadow-stars-trace")
                MeadowCaption(text: done ? names[pictureID] : "Picture \(picture + 1) of \(goal) · Follow the glowing star")
                if done {
                    VStack { Spacer(); MeadowButton(title: picture == goal - 1 ? "All lit up!" : "Next picture", symbol: "star.fill") {
                        if picture == goal - 1 { onComplete() }
                        else {
                            power.clear(); picture += 1; connected = 0; lastTouch = nil
                            onMove()
                        }
                    }.padding(16) }
                    .accessibilityIdentifier("meadow-stars-next")
                }
            }
            .onChange(of: connected) { value in
                // Give the child time to see the drawing. Start the next
                // word on Next picture, so returning shows a fresh sky.
                if value == points.count && picture == goal - 1 { onMove() }
            }
        }
        .modifier(MeadowHelpControls(power: power, title: "Glowing path", id: "meadow-stars-help", enabled: !tracing && connected < pictures[pictureID].count))
        .onChange(of: tracing) { if !$0 { lastTouch = nil } }
        .onChange(of: scenePhase) { if $0 != .active { lastTouch = nil } }
        .accessibilityElement(children: .contain)
    }
}

private struct MeadowCake: View {
    @Environment(\.meadowVoice) private var voice
    let goal: Int
    let guided: Bool
    let onMove: () -> Void
    let onComplete: () -> Void
    @StateObject private var power = MeadowOptionalPower()
    @GestureState private var stirring = false
    @State private var placingTopping = false
    @State private var stage = 0
    @State private var stirred: CGFloat = 0
    @State private var lastAngle: CGFloat?
    @State private var spoonAngle: CGFloat = 0
    @State private var piping = MeadowPiping(pattern: Int.random(in: 0..<4))
    @State private var candles: Set<Int> = []
    @State private var placedFruit: [Int: Int] = [:]
    @State private var placedCandles: [Int: Int] = [:]

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.53)
            ZStack(alignment: .top) {
                MeadowCaption(text: stage == 0 ? "Stir in big circles" : guided && stage == 1 ? "Hold the jug over the tin to pour." : stage == (guided ? 2 : 1) ? "Hold the icing bag on each ring" : guided && stage == 3 ? "Drag four fruits onto your cake." : guided ? "Drag the candles onto the cake." : "Place three birthday candles")
                if guided && stage == 1 {
                    MeadowCakePour(onComplete: advanceStep)
                } else if guided && stage >= 3 {
                    Image("meadow-cake").resizable().scaledToFit()
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55).position(center)
                        .accessibilityHidden(true)
                    MeadowFrosting(bag: $piping, interactive: false, helped: false, complete: {})
                    MeadowCakeToppings(isCandles: false, power: power, placing: $placingTopping,
                                       placed: $placedFruit, onComplete: advanceStep)
                        .allowsHitTesting(stage == 3)
                        .accessibilityHidden(stage != 3)
                    if stage >= 4 {
                        MeadowCakeToppings(isCandles: true, power: power, placing: $placingTopping,
                                           placed: $placedCandles, onComplete: advanceStep)
                    }
                } else if stage == 0 {
                    Image("meadow-bowl").resizable().scaledToFit()
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55).position(center)
                        .accessibilityHidden(true)
                    if voice.active {
                        let diameter = min(geo.size.width * 0.53, geo.size.height * 0.34)
                        MeadowHalo(diameter: diameter, tint: Color(red: 0.76, green: 0.24, blue: 0.43),
                                   symbol: "arrow.triangle.2.circlepath", badgeBelow: true).position(center)
                        Circle().trim(from: 0, to: min(1, stirred / (4 * .pi)))
                            .stroke(MeadowStyle.teal, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .frame(width: diameter, height: diameter)
                            .rotationEffect(.degrees(-90)).position(center)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    Image("meadow-spoon").resizable().scaledToFit().frame(width: 72, height: 158)
                        .rotationEffect(.radians(Double(spoonAngle) + .pi / 4))
                        .position(x: center.x + cos(spoonAngle) * 50, y: center.y + sin(spoonAngle) * 32)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    Circle().fill(.clear).contentShape(Circle()).frame(width: geo.size.width * 0.94, height: geo.size.width * 0.94)
                        .position(center)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("meadow-cake-board")).updating($stirring) { _, active, _ in active = true }.onChanged { value in
                            let dx = value.location.x - center.x, dy = value.location.y - center.y
                            guard hypot(dx, dy) > 25 else { lastAngle = nil; return }
                            let angle = atan2(dy, dx)
                            if let previous = lastAngle {
                                let delta = MeadowGeometry.angleDifference(angle, previous)
                                if abs(delta) < .pi / 2 { stir(abs(delta) * voice.whisk) }
                            }
                            lastAngle = angle
                            spoonAngle = angle
                        }.onEnded { _ in lastAngle = nil })
                        .accessibilityLabel("Mixing bowl. Stir in circles.")
                        .accessibilityAction(named: "Stir a quarter turn") { stir(.pi / 2 * voice.whisk) }
                        .accessibilityIdentifier("meadow-cake-stir")
                    VStack { Spacer(); ProgressView(value: Double(stirred), total: Double(4 * CGFloat.pi))
                        .tint(MeadowStyle.teal).padding(24).background(.white.opacity(0.9), in: Capsule()).padding(20) }
                } else {
                    Image("meadow-cake").resizable().scaledToFit()
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55).position(center)
                        .accessibilityHidden(true)
                    MeadowFrosting(bag: $piping, interactive: stage == (guided ? 2 : 1),
                                   helped: power.active, complete: advanceStep)
                    if !guided && stage == 2 {
                        ForEach(0..<3) { index in
                            Button {
                                guard !candles.contains(index) else { return }
                                candles.insert(index)
                                MeadowStyle.tick()
                                if candles.count == 3 { advanceStep() }
                            } label: {
                                VStack(spacing: 0) {
                                    Image(systemName: candles.contains(index) ? "flame.fill" : "plus.circle.fill")
                                        .font(.system(size: 23)).foregroundStyle(candles.contains(index) ? .yellow : MeadowStyle.teal)
                                    RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.42, green: 0.37, blue: 0.73))
                                        .frame(width: 11, height: 42)
                                }.frame(width: 48, height: 76)
                            }
                            .buttonStyle(.plain)
                            .position(x: center.x + CGFloat(index - 1) * 48, y: center.y - 65)
                            .accessibilityLabel("Birthday candle \(index + 1)\(candles.contains(index) ? ", placed" : "")")
                            .accessibilityIdentifier("meadow-cake-candle-\(index)")
                        }
                    }
                }
            }
            .coordinateSpace(name: "meadow-cake-board")
        }
        .modifier(MeadowHelpControls(power: power, title: "Cooking help", id: "meadow-cake-help", enabled: !stirring && !placingTopping && (stage == 0 || (guided && stage >= 2)), maximumDelta: 0.045))
        .accessibilityElement(children: .contain)
    }

    private func stir(_ amount: CGFloat) {
        guard stage == 0 else { return }
        stirred += amount * MeadowHelpPhysics.stirGain(powered: power.active)
        if stirred >= 4 * .pi { lastAngle = nil; MeadowStyle.tick(); advanceStep() }
    }

    private func advanceStep() {
        guard stage < goal else { return }
        stage += 1
        onMove()
        if stage == goal { onComplete() }
    }
}

/// The original cake's second authored move is a held pour. Work advances only
/// under the child's finger; elapsed time with no held jug fills nothing.
private struct MeadowCakePour: View {
    @Environment(\.meadowVoice) private var voice
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var fill = 0.0
    @State private var pouring = false
    @State private var previousTick: Date?
    private let clock = Timer.publish(every: 1 / 30, on: .main, in: .common).autoconnect()
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Image("meadow-bowl").resizable().scaledToFit()
                    .frame(width: geo.size.width * 0.55, height: 150)
                    .rotationEffect(.degrees(pouring ? -25 : 0))
                    .position(x: geo.size.width * 0.66, y: geo.size.height * 0.33)
                    .accessibilityHidden(true)
                RoundedRectangle(cornerRadius: 15).fill(Color.gray.opacity(0.5))
                    .frame(width: geo.size.width * 0.64, height: 88)
                    .overlay(RoundedRectangle(cornerRadius: 12).fill(MeadowStyle.cream)
                        .padding(7).opacity(fill))
                    .position(x: geo.size.width * 0.43, y: geo.size.height * 0.59)
                    .accessibilityHidden(true)
                if pouring {
                    RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.92, green: 0.71, blue: 0.47))
                        .frame(width: 15 * voice.whisk, height: geo.size.height * 0.20)
                        .position(x: geo.size.width * 0.49, y: geo.size.height * 0.46)
                        .accessibilityHidden(true)
                }
                VStack {
                    Spacer()
                    HStack(spacing: 6) {
                        if voice.active { Image(systemName: "sparkles").accessibilityHidden(true) }
                        Text("Hold to pour")
                    }.font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 60).background(MeadowStyle.teal, in: Capsule())
                        .contentShape(Capsule())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if fill < 1 { pouring = true } }
                            .onEnded { _ in pouring = false; previousTick = nil })
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { add(0.25) }
                        .accessibilityIdentifier("meadow-cake-pour")
                    ProgressView(value: fill).tint(MeadowStyle.teal).padding(.top, 10)
                }.padding(22)
            }
        }
        .onReceive(clock) { now in
            guard scenePhase == .active, pouring, fill < 1 else { previousTick = nil; return }
            let dt = min(0.06, max(0, now.timeIntervalSince(previousTick ?? now)))
            previousTick = now
            add(dt / 1.6)
        }
        .onChange(of: scenePhase) { _ in pouring = false; previousTick = nil }
        .onDisappear { pouring = false; previousTick = nil }
    }
    private func add(_ amount: Double) {
        guard fill < 1 else { return }
        fill = min(1, fill + amount * Double(voice.whisk))
        if fill >= 1 { pouring = false; MeadowStyle.tick(); onComplete() }
    }
}

/// Cake's fourth/fifth authored groups: four actual fruit placements, then
/// actual candle placements. Each whole group reports one move, never a rep.
private struct MeadowCakeToppings: View {
    @Environment(\.meadowVoice) private var voice
    let isCandles: Bool
    @ObservedObject var power: MeadowOptionalPower
    @Binding var placing: Bool
    @Binding var placed: [Int: Int]
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var owner: Int?
    @State private var offset = CGSize.zero
    private let fruits = ["strawberry", "kiwi", "orange", "apple"]
    private var count: Int { isCandles ? 3 : 4 }
    private func target(_ slot: Int, size: CGSize) -> CGPoint {
        let x = isCandles ? CGFloat(slot - 1) * 48 : (slot % 2 == 0 ? -1 : 1) * size.width * 0.18
        let y = isCandles ? -65 : -30 + CGFloat(slot / 2) * 45
        return CGPoint(x: size.width * 0.5 + x, y: size.height * 0.53 + y)
    }
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<count, id: \.self) { index in
                    let spot = target(placed[index] ?? index, size: geo.size)
                    let home = CGPoint(x: geo.size.width * (CGFloat(index) + 0.5) / CGFloat(count), y: geo.size.height * 0.87)
                    if !placed.values.contains(index) {
                        if voice.active {
                            MeadowHalo(diameter: 44, tint: MeadowStyle.teal, symbol: "plus")
                                .position(target(index, size: geo.size))
                        } else {
                            Circle().stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [5,4]))
                                .frame(width: 44, height: 44).position(target(index, size: geo.size)).accessibilityHidden(true)
                                .allowsHitTesting(false)
                        }
                    }
                    topping(index)
                        .frame(width: 58, height: isCandles ? 76 : 58)
                        .background(placed[index] != nil ? .clear : .white.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
                        .position(x: placed[index] != nil ? spot.x : home.x + (owner == index ? offset.width : 0),
                                  y: placed[index] != nil ? spot.y : home.y + (owner == index ? offset.height : 0))
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            guard scenePhase == .active, placed[index] == nil, owner == nil || owner == index else { return }
                            placing = true; owner = index; offset = value.translation
                        }.onEnded { _ in
                            guard scenePhase == .active, owner == index, placed[index] == nil else { return }
                            let end = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
                            if let slot = nearestSlot(to: end, size: geo.size, base: voice.toppingReach(65)) { place(index, in: slot) }
                            placing = false; owner = nil; offset = .zero
                        })
                        .accessibilityLabel(isCandles ? "Birthday candle \(index + 1)" : fruits[index])
                        .accessibilityAction(named: "Place on the cake") {
                            if let slot = (0..<count).first(where: { !placed.values.contains($0) }) { place(index, in: slot) }
                        }
                        .allowsHitTesting(placed[index] == nil)
                        .accessibilityHidden(placed[index] != nil)
                        .accessibilityIdentifier("meadow-cake-\(isCandles ? "guided-candle" : "fruit")-\(index)")
                }
            }
        }
        .onChange(of: scenePhase) { _ in placing = false; owner = nil; offset = .zero }
    }
    @ViewBuilder private func topping(_ index: Int) -> some View {
        if isCandles {
            VStack(spacing: 0) {
                Image(systemName: "flame.fill").font(.system(size: 22)).foregroundStyle(.yellow)
                RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.42, green: 0.37, blue: 0.73))
                    .frame(width: 11, height: 42)
            }
        } else { Image("fruit-\(fruits[index])").resizable().scaledToFit().padding(5) }
    }
    private func nearestSlot(to point: CGPoint, size: CGSize, base: CGFloat = 65) -> Int? {
        // The outlines are identical. Accept any available one, preserving what the child made.
        let reach = MeadowHelpPhysics.cakeCatch(base: base, width: size.width, candles: isCandles, powered: power.active)
        let available = (0..<count).filter { !placed.values.contains($0) }
        let distance = { (slot: Int) in MeadowGeometry.distance(point, self.target(slot, size: size)) }
        guard let slot = available.min(by: { distance($0) < distance($1) }), distance(slot) < reach else { return nil }
        return slot
    }
    private func place(_ index: Int, in slot: Int) {
        guard placed[index] == nil, !placed.values.contains(slot) else { return }
        placed[index] = slot
        MeadowStyle.tick()
        if placed.count == count { onComplete() }
    }
}

private enum MeadowGeometry {
    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    static func segmentDistance(_ point: CGPoint, from a: CGPoint, to b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return distance(point, a) }
        let t = min(1, max(0, ((point.x - a.x) * dx + (point.y - a.y) * dy) / lengthSquared))
        return distance(point, CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }

    static func angleDifference(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        var difference = a - b
        while difference > .pi { difference -= 2 * .pi }
        while difference < -.pi { difference += 2 * .pi }
        return difference
    }
}

// BEGIN MEADOW_MOTORS
private enum MeadowSkyDeck {
    static func draw() -> [Int] {
        Array((0..<3).shuffled().prefix(2)) + Array((3..<8).shuffled().prefix(2)) + [Int.random(in: 8..<12)]
    }
}

/// Four layouts on the top of the cake, in the local coordinates from cake.js.
/// A press pipes icing only at the tip. A finished rosette keeps its colour.
private struct MeadowPiping {
    let pattern: Int
    let palette = Array((0..<5).shuffled().prefix(3))
    var progress = Array(repeating: 0.0, count: 6)
    var colors = Array(repeating: 0, count: 6)
    var finished: Int { progress.filter { $0 >= 1 }.count }
    static let layouts: [[(Double, Double)]] = [
        [(-0.63,-0.23),(-0.12,-0.57),(0.48,-0.37),(0.63,0.23),(0.08,0.57),(-0.48,0.37)],
        [(-0.5,-0.32),(0,-0.32),(0.5,-0.32),(-0.5,0.3),(0,0.3),(0.5,0.3)],
        [(-0.65,0),(-0.39,-0.45),(-0.13,0.3),(0.13,-0.3),(0.39,0.45),(0.65,0)],
        [(0,0),(0,-0.6),(0.57,-0.19),(0.35,0.48),(-0.35,0.48),(-0.57,-0.19)]
    ]
    func points(in size: CGSize) -> [CGPoint] {
        let width = min(size.width * 0.9, size.height * 0.55 * 1.45)
        return Self.layouts[pattern].map { pair in
            CGPoint(x: size.width / 2 + pair.0 * width * 0.46,
                    y: size.height * 0.53 - width * 0.16 + pair.1 * width * 0.18)
        }
    }
    mutating func pipe(at tip: CGPoint, in size: CGSize, dt: Double, color: Int, helped: Bool) {
        guard dt > 0, dt.isFinite else { return }
        let spots = points(in: size)
        let distances = spots.map { hypot($0.x - tip.x, $0.y - tip.y) }
        guard let next = spots.indices.filter({ progress[$0] < 1 }).min(by: { distances[$0] < distances[$1] }),
              distances[next] < max(20, size.width * (helped ? 0.11 : 0.06)) else { return }
        colors[next] = color
        progress[next] = min(1, progress[next] + min(0.05, dt) * (helped ? 2.8 : 1.8))
    }
}
// END MEADOW_MOTORS

private struct MeadowFrosting: View {
    @Binding var bag: MeadowPiping
    let interactive: Bool
    let helped: Bool
    let complete: () -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.speechGameProgress) private var speech
    @State private var selected = 0
    @State private var previous: Date?
    @GestureState private var tip: CGPoint?
    private let clock = Timer.publish(every: 1 / 30.0, on: .main, in: .common).autoconnect()
    private let pots = ["Pink", "Blue", "Mint", "Lavender", "Vanilla"]
    private let shades = [0xf7bcd2, 0xbddff3, 0xc3ead6, 0xdccdf2, 0xfff7e6].map { NativeSetupArtworkStyle.color(UInt32($0)) }
    private var playing: Bool { interactive && phase == .active && speech?.isMoveActive != false }

    var body: some View {
        GeometryReader { geo in
            let spots = bag.points(in: geo.size)
            let scale = min(geo.size.width * 0.105, geo.size.height * 0.08)
            ZStack {
                ForEach(spots.indices, id: \.self) { index in
                    let amount = bag.progress[index]
                    ZStack {
                        if amount < 1 {
                            Ellipse().strokeBorder(MeadowStyle.teal, style: StrokeStyle(lineWidth: 2, dash: [3,4]))
                                .background(.white.opacity(0.65), in: Ellipse())
                        }
                        if amount > 0 {
                            ForEach(0..<3) { layer in
                                let fraction = min(1, max(0, amount * 3 - Double(layer)))
                                Ellipse().fill(shades[bag.colors[index]])
                                    .overlay(Ellipse().stroke(.white.opacity(0.85), lineWidth: 1.5))
                                    .shadow(color: .brown.opacity(0.35), radius: 2, y: 3)
                                    .frame(width: scale * (1 - Double(layer) * 0.25), height: scale * 0.48)
                                    .scaleEffect(fraction)
                                    .offset(y: -Double(layer) * scale * 0.18)
                            }
                        }
                    }
                    .frame(width: scale, height: scale * 0.7)
                    .position(spots[index])
                }
                if interactive {
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).updating($tip) { value, tip, _ in tip = value.location })
                        .accessibilityLabel("Icing. \(bag.finished) of six swirls piped.")
                        .accessibilityAction(named: "Pipe the next swirl") {
                            guard playing, let i = bag.progress.firstIndex(where: { $0 < 1 }) else { return }
                            bag.progress[i] = 1
                            bag.colors[i] = selected
                        }
                        .accessibilityIdentifier("meadow-cake-piping")
                    if let art = NativeSetupArtworkLoader.image(path: "/assets/crafted/game/cake-piping-v1.webp") {
                        let p = tip ?? CGPoint(x: geo.size.width * 0.63, y: geo.size.height * 0.34)
                        Image(uiImage: art).resizable().scaledToFit()
                            .frame(width: scale * 2.8, height: scale * 3.1)
                            .position(x: p.x + scale * 1.3, y: p.y - scale * 1.42)
                            .allowsHitTesting(false)
                    }
                    VStack {
                        Spacer()
                        HStack(spacing: 14) {
                            ForEach(bag.palette, id: \.self) { color in
                                Button { selected = color } label: {
                                    Circle().fill(shades[color]).frame(width: 44, height: 44)
                                        .overlay(Circle().strokeBorder(.white, lineWidth: 4))
                                        .overlay(Circle().stroke(selected == color ? MeadowStyle.teal : .clear, lineWidth: 3))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(pots[color]) icing")
                                .accessibilityAddTraits(selected == color ? .isSelected : [])
                            }
                        }
                        .padding(8).background(.brown.opacity(0.24), in: Capsule()).padding(.bottom, 12)
                    }
                }
            }
            .onAppear { selected = bag.palette[0] }
            .onReceive(clock) { time in
                guard playing, let tip else { previous = nil; return }
                bag.pipe(at: tip, in: geo.size, dt: time.timeIntervalSince(previous ?? time), color: selected, helped: helped)
                previous = time
            }
            .onChange(of: bag.finished) { count in
                guard playing else { return }
                MeadowStyle.tick()
                if count == 6 { complete() }
            }
        }
        .allowsHitTesting(interactive)
        .accessibilityHidden(!interactive)
    }
}
