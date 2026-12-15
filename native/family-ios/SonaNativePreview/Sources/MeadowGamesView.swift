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

    fileprivate var instruction: String {
        switch self {
        case .balloon: return "Pump it up. Pull it into the ring."
        case .flower: return "Hold the watering can over the glowing soil."
        case .rocket: return "Pull the rocket back. Let it fly!"
        case .snowman: return "Roll a snowball. Lift it onto the snowman."
        case .train: return "Hold to drive. Let go at each station."
        case .stars: return "Follow the glowing star with your finger."
        case .cake: return "Stir the bowl, then decorate your cake."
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
        case .cake: return ""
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
        GeometryReader { geometry in
            Group {
                if geometry.size.height < 490 || typeSize.isAccessibilitySize {
                    ScrollView { content(height: max(390, geometry.size.height - 150)) }
                } else {
                    content(height: max(290, geometry.size.height - 155))
                }
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(MeadowStyle.ink)
        .background(MeadowStyle.cream.ignoresSafeArea())
        .preferredColorScheme(.light)
        .overlay { if finished { finishCard } }
    }

    private func content(height: CGFloat) -> some View {
        VStack(spacing: 12) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.bold))
                        .frame(width: 46, height: 46)
                        .background(.white, in: Circle())
                }
                .accessibilityLabel("Back to games")
                .accessibilityIdentifier("nativeMeadowClose")
                Spacer()
            }
            VStack(spacing: 4) {
                Text(game.title)
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("nativeMeadow-\(game.rawValue)")
                Text(game.instruction)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
            }
            board.id(roundID)
                .disabled(finished)
                .accessibilityHidden(finished)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background {
                    if !game.background.isEmpty {
                        Image(game.background)
                            .resizable().scaledToFill()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    } else {
                        Color(red: 0.98, green: 0.90, blue: 0.93)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .overlay {
                    RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.8), lineWidth: 3)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 12)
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
                .padding(.horizontal, 12).background(.white.opacity(0.94))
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
    @State private var offset = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            let home = CGPoint(x: geo.size.width * 0.24, y: geo.size.height * 0.48)
            let ring = CGPoint(x: geo.size.width * 0.69, y: max(121, geo.size.height * 0.25))
            let center = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
            let reach = voice.balloonReach(70 * MeadowHelpPhysics.balloonRingScale(powered: power.active))
            let linked = pumps == 6 && MeadowGeometry.distance(center, ring) < reach
            ZStack(alignment: .top) {
                if voice.active && pumps == 6 {
                    MeadowTrail(from: center, to: ring)
                }
                Circle().strokeBorder(.white, lineWidth: 11)
                    .background(Circle().fill(MeadowStyle.teal.opacity(0.22)))
                    .frame(width: 112 * MeadowHelpPhysics.balloonRingScale(powered: power.active), height: 112 * MeadowHelpPhysics.balloonRingScale(powered: power.active)).position(ring)
                    .accessibilityHidden(true)
                if voice.active {
                    MeadowHalo(diameter: min(2 * reach, geo.size.width * 0.58), linked: linked,
                               symbol: "bolt.fill", badgeBelow: true).position(ring)
                }
                Image("meadow-balloon")
                    .resizable().scaledToFit()
                    .frame(width: CGFloat(48 + pumps * 8), height: CGFloat(85 + pumps * 12))
                    .position(center)
                    .gesture(DragGesture(minimumDistance: 0).updating($dragging) { _, active, _ in active = true }.onChanged { value in
                        guard pumps == 6 else { return }
                        offset = value.translation
                    }.onEnded { _ in
                        guard pumps == 6 else { return }
                        let end = CGPoint(x: home.x + offset.width, y: home.y + offset.height)
                        if MeadowGeometry.distance(end, ring) < reach { deliver() }
                        else { withAnimation(reduceMotion ? nil : .spring(response: 0.35)) { offset = .zero } }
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
                MeadowCaption(text: "\(water.grown) of \(water.amounts.count) flowers blooming")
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
                ForEach(water.amounts.indices, id: \.self) { index in
                    let full = water.amounts[index] >= 1
                    let bed = bedPoint(index, size: geo.size)
                    VStack(spacing: 6) {
                        Image(full ? "meadow-bloom" : "meadow-sprout")
                            .resizable().scaledToFit().frame(width: geo.size.width * 0.24, height: 68)
                        ProgressView(value: water.amounts[index]).tint(MeadowStyle.teal).frame(width: 50)
                    }
                    .position(x: bed.x, y: bed.y - 36)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Flower \(index + 1), \(Int(water.amounts[index] * 100)) percent watered")
                    .accessibilityAddTraits(water.current == index ? .isSelected : [])
                    .accessibilityIdentifier("meadow-flower-\(index)")
                }
                if let target, pouring, spout.y < target.y, water.reservoir > 0 {
                    Path { stream in
                        stream.move(to: spout)
                        stream.addLine(to: CGPoint(x: lands ? target.x : spout.x, y: target.y))
                    }
                    .stroke(.cyan, style: StrokeStyle(lineWidth: power.active ? 10 : 5, lineCap: .round, dash: [6, 4]))
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
                Image("meadow-can").resizable().scaledToFit().frame(width: 97, height: 84)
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
        // On compact screens the can would otherwise cover the first sprout.
        let x: CGFloat = size.height < 480 && water.current != 2 ? 0.80 : 0.20
        return CGPoint(x: size.width * x, y: max(72, size.height * 0.25))
    }
    private func bedPoint(_ index: Int, size: CGSize) -> CGPoint {
        let firstRow: CGFloat = water.amounts.count <= 3 ? 0.68 : 0.48
        return CGPoint(x: size.width * (0.18 + CGFloat(index % 3) * 0.32),
                       y: size.height * (firstRow + CGFloat(index / 3) * 0.25))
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
    @State private var misses = 0
    @State private var pull = CGSize.zero
    @State private var flight: CGPoint?
    @State private var flying = false
    @State private var flightTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let start = MeadowBoardLayout.launchPoint(geo.size)
            let target = MeadowBoardLayout.planet(planets, size: geo.size)
            let rocketHeight = min(120, geo.size.height * 0.28)
            let planetSize = min(target.y * 2 - 104, MeadowHelpPhysics.rocketRadius(base: 120, powered: power.active))
            let aim = predicted(start: start, pull: pull, size: geo.size, target: target)
            let destination = voice.destination(aim, target: target, radius: landingRadius)
            let locked = pull.height > 18 && destination == target
            ZStack(alignment: .top) {
                if voice.active {
                    let rim = min(landingRadius + 16, min(target.x, geo.size.width - target.x) - 6)
                    MeadowHalo(diameter: max(0, rim * 2), linked: locked,
                               tint: Color(red: 0.34, green: 0.26, blue: 0.77), symbol: "scope", badgeBelow: true)
                        .position(target)
                }
                Image("meadow-planet").resizable().scaledToFit().frame(width: planetSize, height: planetSize).position(target)
                    .accessibilityHidden(true)
                if pull.height > 10 || misses > 0 || power.active {
                    Path { path in path.move(to: start); path.addLine(to: destination) }
                        .stroke(voice.active && locked ? Color.yellow : .white.opacity(0.8),
                                style: StrokeStyle(lineWidth: locked && voice.active ? 5 : 3, dash: [5, 8]))
                        .allowsHitTesting(false)
                }
                Image("meadow-rocket").resizable().scaledToFit().frame(width: rocketHeight * 0.65, height: rocketHeight)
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
        guard !flying, planets < goal else { return }
        flying = true
        flight = start
        pull = .zero
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.65)) { flight = end }
        let radius = landingRadius
        flightTask = Task { @MainActor in
            do { try await Task.sleep(nanoseconds: reduceMotion ? 120_000_000 : 700_000_000) }
            catch { return }
            guard !Task.isCancelled else { return }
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

    static func planet(_ index: Int, size: CGSize) -> CGPoint {
        CGPoint(x: size.width * [0.5, 0.29, 0.71][index % 3], y: max(100, size.height * 0.22))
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
        let middle = size.height * 0.47
        let x = size.width * 0.58
        return [CGPoint(x: x, y: middle + (diameters[0] + diameters[1]) * 0.45),
                CGPoint(x: x, y: middle),
                CGPoint(x: x, y: middle - (diameters[1] + diameters[2]) * 0.45)]
    }
}

private struct MeadowSnowman: View {
    @Environment(\.meadowVoice) private var voice
    let goal: Int
    let onMove: () -> Void
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var power = MeadowOptionalPower()
    @GestureState private var rolling = false
    @State private var stacked = 0
    @State private var travel: CGFloat = 0
    @State private var offset = CGSize.zero
    @State private var previous = CGSize.zero
    @State private var face: Set<String> = []
    @State private var clothes: Set<String> = []
    @State private var heldPiece: String?
    @State private var pieceOffset = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            let home = CGPoint(x: geo.size.width * 0.23, y: geo.size.height * 0.84)
            let targets = MeadowBoardLayout.snowCenters(geo.size)
            let diameters = MeadowBoardLayout.snowDiameters(geo.size)
            ZStack(alignment: .top) {
                MeadowCaption(text: stacked < 3 ? (travel < 180 ? "Roll your snowball · \(stacked) of 3 stacked" : "Lift it onto the glowing spot") : stacked == 3 ? "Drag the coal face and carrot onto the little snowball." : "Add a hat, a bow tie and twig arms")
                ForEach(0..<3) { index in
                    if index < stacked {
                        Image("meadow-snowball").resizable().scaledToFit()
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
                    Image("meadow-snowball").resizable().scaledToFit()
                        .frame(width: 44 + min(1, travel / 180) * 48, height: 44 + min(1, travel / 180) * 48)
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
                    let head = targets[2]
                    ForEach(Array(face), id: \.self) { part in
                        MeadowSnowPiece(kind: part).frame(width: 40, height: 40)
                            .position(x: head.x, y: head.y + (part == "nose" ? 6 : 0))
                            .accessibilityHidden(true)
                    }
                    ForEach(Array(clothes), id: \.self) { part in
                        MeadowSnowPiece(kind: part).frame(width: part == "arms" ? 156 : 78, height: 78)
                            .position(pieceTarget(part, size: geo.size)).accessibilityHidden(true)
                    }
                    if stacked >= 3, stacked < goal {
                        let parts = stacked == 3 ? ["coal", "nose"] : ["hat", "bow", "arms"]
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
        guard stacked < 3 else { return }
        power.touch()
        stacked += 1
        travel = 0
        offset = .zero
        MeadowStyle.tick()
        onMove()
        if stacked == goal { onComplete() }
    }

    private func pieceTarget(_ part: String, size: CGSize) -> CGPoint {
        let centers = MeadowBoardLayout.snowCenters(size)
        let head = centers[2]
        let radius = MeadowBoardLayout.snowDiameters(size)[2] / 2
        let y: CGFloat = part == "hat" ? head.y - radius - 8 :
            part == "bow" ? head.y + radius : part == "arms" ? centers[1].y : head.y
        return CGPoint(x: head.x, y: y)
    }
    private func place(_ part: String) {
        guard stacked >= 3, stacked < goal else { return }
        power.touch()
        if stacked == 3 {
            guard ["coal", "nose"].contains(part), !face.contains(part) else { return }
            face.insert(part); MeadowStyle.tick()
            if face.count == 2 { stacked += 1; onMove(); if stacked == goal { onComplete() } }
        } else {
            guard ["hat", "bow", "arms"].contains(part), !clothes.contains(part) else { return }
            clothes.insert(part); MeadowStyle.tick()
            if clothes.count == 3 { stacked += 1; onMove(); if stacked == goal { onComplete() } }
        }
    }
}

private struct MeadowSnowPiece: View {
    let kind: String
    static func name(_ kind: String) -> String {
        ["coal": "Coal face", "nose": "Carrot nose", "hat": "Top hat", "bow": "Bow tie", "arms": "Twig arms"][kind] ?? kind
    }
    var body: some View {
        Group {
            if kind == "hat" || kind == "bow" {
                Image(kind == "hat" ? "hat-tophat" : "hat-bow").resizable().scaledToFit()
            } else if kind == "nose" {
                Image(systemName: "triangle.fill").resizable().scaledToFit().rotationEffect(.degrees(90))
                    .foregroundStyle(.orange).padding(8)
            } else if kind == "coal" {
                GeometryReader { geo in
                    Path { path in
                        for p in [CGPoint(x: 0.28,y: 0.3),.init(x: 0.72,y: 0.3),.init(x: 0.3,y: 0.67),.init(x: 0.5,y: 0.75),.init(x: 0.7,y: 0.67)] {
                            path.addEllipse(in: CGRect(x: p.x * geo.size.width - 3, y: p.y * geo.size.height - 3, width: 6, height: 6))
                        }
                    }.fill(Color.black.opacity(0.85))
                }
            } else {
                GeometryReader { geo in
                    Path { path in
                        for sign in [CGFloat(-1), CGFloat(1)] {
                            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                            path.move(to: center)
                            path.addLine(to: .init(x: center.x + sign * geo.size.width * 0.45, y: geo.size.height * 0.22))
                            path.move(to: .init(x: center.x + sign * geo.size.width * 0.28, y: geo.size.height * 0.33))
                            path.addLine(to: .init(x: center.x + sign * geo.size.width * 0.28, y: geo.size.height * 0.10))
                        }
                    }.stroke(Color.brown, style: StrokeStyle(lineWidth: 5, lineCap: .round))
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

    var body: some View {
        VStack(spacing: 0) {
            MeadowCaption(text: "\(station) of \(goal) stations · \(easyStops > 0 ? "Wider stops" : driving ? "Let go at the flag" : "Hold to drive")")
            trainTrack
            driveControls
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

    // Keep the whole moving train in a separate region above the controls.
    private var trainTrack: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let trainWidth = min(126, width * 0.39)
            let inset = trainWidth * 0.40
            let trackWidth = max(1, width - 2 * inset)
            let trackY = height * 0.82
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: trackY))
                    path.addLine(to: CGPoint(x: width, y: trackY))
                }.stroke(MeadowStyle.ink.opacity(0.7), style: StrokeStyle(lineWidth: 9, dash: [4, 9]))
                if voice.active && station < goal {
                    let x = inset + trackWidth * stops[station]
                    let width = trackWidth * (easyStops > 0 ? 0.28 : misses > 0 ? 0.15 : 0.11)
                    RoundedRectangle(cornerRadius: 9)
                        .fill(inStation ? MeadowStyle.teal.opacity(0.55) : Color.yellow.opacity(0.52))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white, lineWidth: 2))
                        .frame(width: width, height: height * 0.50)
                        .position(x: x, y: height * 0.58)
                    Image(systemName: inStation ? "checkmark.circle.fill" : "arrowtriangle.down.fill")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(inStation ? MeadowStyle.teal : MeadowStyle.ink)
                        .padding(3).background(.white, in: Circle())
                        .position(x: inset + trackWidth * position, y: trackY + 12)
                }
                ForEach(0..<goal, id: \.self) { index in
                    VStack(spacing: 5) {
                        Image(systemName: index < station ? "checkmark.circle.fill" : "flag.fill")
                            .font(.system(size: goal <= 3 ? 28 : min(23, trackWidth * 0.1), weight: .bold))
                        Text("\(index + 1)").font(.caption.bold())
                    }
                    .foregroundStyle(index <= station ? MeadowStyle.teal : .gray)
                    .padding(goal <= 3 ? 8 : 3)
                    .background(.white.opacity(index == station ? 1 : 0.8), in: RoundedRectangle(cornerRadius: 12))
                    .position(x: inset + trackWidth * stops[index], y: height * 0.26)
                }
                Image("meadow-train").resizable().scaledToFit()
                    .frame(width: trainWidth, height: min(106, height * 0.42))
                    .position(x: inset + trackWidth * position, y: trackY - min(trainWidth * 0.14, height * 0.12))
            }
        }
        .accessibilityHidden(true)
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
                    .onEnded { _ in stop() })
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Drive train. Stop at station \(min(station + 1, goal)).")
                .accessibilityAction { nudge() }
                .accessibilityIdentifier("meadow-train-drive")
            HStack(spacing: 16) {
                Button("Brake") { stop() }.font(.body.bold()).frame(minHeight: 44)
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
            [.init(x: 0.5,y: 0.14),.init(x: 0.5,y: 0.66),.init(x: 0.84,y: 0.66),.init(x: 0.7,y: 0.86),.init(x: 0.28,y: 0.86),.init(x: 0.14,y: 0.66)]
        ]
    }
    private var names: [String] { guided ? ["A tent!", "A flag!", "A bright kite!", "A little house!", "A boat!"] : previewNames }

    var body: some View {
        GeometryReader { geo in
            let points = pictures[picture % pictures.count].map { MeadowBoardLayout.star($0, size: geo.size) }
            let done = connected == points.count
            ZStack(alignment: .top) {
                Path { path in
                    guard connected > 0 else { return }
                    path.move(to: points[0])
                    for point in points.prefix(connected).dropFirst() { path.addLine(to: point) }
                }.stroke(Color.yellow, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                if voice.active, points.indices.contains(connected) {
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
                        .font(.system(size: index == connected ? 32 : 22))
                        .foregroundStyle(index <= connected ? Color.yellow : Color.white.opacity(0.55))
                        .padding(9).background(Circle().fill(index == connected ? .white.opacity(0.18) : .clear))
                        .position(point).accessibilityHidden(true)
                }
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).updating($tracing) { _, active, _ in active = true }.onChanged { value in
                        guard connected < points.count else { return }
                        let previous = lastTouch ?? value.location
                        var next = connected
                        let reach = voice.starReach(MeadowHelpPhysics.starReach(base: 32, powered: power.active))
                        while next < points.count && MeadowGeometry.segmentDistance(points[next], from: previous, to: value.location) < reach { next += 1 }
                        if next != connected { connected = next; MeadowStyle.tick() }
                        lastTouch = value.location
                    }.onEnded { _ in lastTouch = nil })
                    .accessibilityLabel("Trace picture \(picture + 1). \(connected) of \(points.count) stars connected.")
                    .accessibilityAction(named: "Connect next star") { if !done { connected += 1; MeadowStyle.tick() } }
                    .accessibilityIdentifier("meadow-stars-trace")
                MeadowCaption(text: done ? names[picture % names.count] : "Picture \(picture + 1) of \(goal) · Follow the glowing star")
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
        .modifier(MeadowHelpControls(power: power, title: "Glowing path", id: "meadow-stars-help", enabled: !tracing && connected < pictures[picture % pictures.count].count))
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
    @State private var decorations: Set<Int> = []
    @State private var candles: Set<Int> = []
    @State private var placedFruit: [Int: Int] = [:]
    @State private var placedCandles: [Int: Int] = [:]

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.53)
            ZStack(alignment: .top) {
                MeadowCaption(text: stage == 0 ? "Stir in big circles" : guided && stage == 1 ? "Hold the jug over the tin to pour." : stage == (guided ? 2 : 1) ? "Add six stars to the icing" : guided && stage == 3 ? "Drag four fruits onto your cake." : guided ? "Drag the candles onto the cake." : "Place three birthday candles")
                if guided && stage == 1 {
                    MeadowCakePour(onComplete: advanceStep)
                } else if guided && stage >= 3 {
                    Image("meadow-cake").resizable().scaledToFit()
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55).position(center)
                        .accessibilityHidden(true)
                    ForEach(0..<6) { index in
                        let angle = CGFloat(index) * .pi / 3
                        Image(systemName: "star.fill")
                            .font(.system(size: 29))
                            .foregroundStyle(Color(red: 0.75, green: 0.20, blue: 0.42))
                            .position(x: center.x + cos(angle) * geo.size.width * 0.27,
                                      y: center.y - 30 + sin(angle) * geo.size.width * 0.12)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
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
                    ForEach(0..<6) { index in
                        let angle = CGFloat(index) * .pi / 3
                        let point = CGPoint(x: center.x + cos(angle) * geo.size.width * 0.27,
                                            y: center.y - 30 + sin(angle) * geo.size.width * 0.12)
                        Button {
                            guard stage == (guided ? 2 : 1), !decorations.contains(index) else { return }
                            decorations.insert(index)
                            MeadowStyle.tick()
                            if decorations.count == 6 { advanceStep() }
                        } label: {
                            Image(systemName: decorations.contains(index) ? "star.fill" : voice.active ? "star" : "plus.circle.fill")
                                .font(.system(size: decorations.contains(index) ? 29 : 25))
                                .foregroundStyle(decorations.contains(index) ? Color(red: 0.75, green: 0.20, blue: 0.42) : MeadowStyle.teal)
                                .frame(width: 48, height: 48)
                                .background(Circle().fill(.white.opacity(decorations.contains(index) ? 0 : 0.85)))
                                .overlay {
                                    if voice.active && !decorations.contains(index) {
                                        Circle().strokeBorder(MeadowStyle.teal, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                                    }
                                }
                        }
                        .buttonStyle(.plain).position(point)
                        .accessibilityLabel("Icing star \(index + 1)\(decorations.contains(index) ? ", placed" : "")")
                        .accessibilityIdentifier("meadow-cake-star-\(index)")
                    }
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
        .modifier(MeadowHelpControls(power: power, title: "Cooking help", id: "meadow-cake-help", enabled: !stirring && !placingTopping && (stage == 0 || (guided && stage >= 3)), maximumDelta: 0.045))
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
