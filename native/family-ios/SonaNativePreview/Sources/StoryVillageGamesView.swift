import SwiftUI
import UIKit
import Combine

enum StoryVillageGame: String, CaseIterable {
    case waterwheel, postboat, bakery, frontdoor, lantern

    fileprivate var title: String {
        switch self {
        case .waterwheel: return "The Thirsty Waterwheel Garden"
        case .postboat: return "The Little Island Postboat"
        case .bakery: return "Breakfast at the Moonberry Bakery"
        case .frontdoor: return "Tortoise’s New Front Door"
        case .lantern: return "The Glowworm Lantern Walk"
        }
    }

    fileprivate var instruction: String {
        switch self {
        case .waterwheel: return "Connect the troughs. Open the water gate."
        case .postboat: return "Steer beside each dock, then carry its parcel home."
        case .bakery: return "Pour, mix, shape and bake breakfast."
        case .frontdoor: return "Lift, turn and lower the bridge pieces."
        case .lantern: return "Join both cords, then close each switch."
        }
    }

    fileprivate var finish: String {
        switch self {
        case .waterwheel: return "The waterwheel turns!"
        case .postboat: return "Every parcel is home!"
        case .bakery: return "Breakfast is ready!"
        case .frontdoor: return "Welcome home, Tortoise!"
        case .lantern: return "The lantern walk is glowing!"
        }
    }
}

/// The parent round owns speaking turns and rewards.
struct StoryVillageGamesView: View {
    let game: StoryVillageGame
    let onRoundFinished: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.guidedReplay) private var guidedReplay
    @State private var finished = false
    @State private var roundID = UUID()

    init(game: StoryVillageGame, onRoundFinished: @escaping () -> Void = {}) {
        self.game = game
        self.onRoundFinished = onRoundFinished
    }

    var body: some View {
        GeometryReader { geo in
            Group {
                if geo.size.height < 510 || typeSize.isAccessibilitySize {
                    ScrollView { content(height: max(424, geo.size.height - 90)) }
                } else {
                    content(height: max(420, geo.size.height - 90))
                }
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(VillageStyle.paper.ignoresSafeArea())
        .foregroundStyle(VillageStyle.ink)
        .preferredColorScheme(.light)
        .overlay { if finished { finishCard } }
    }

    private func content(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.bold())
                        .frame(width: 46, height: 46).background(.white, in: Circle())
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 2)
                }
                .accessibilityLabel("Back to adventures")
                .accessibilityIdentifier("nativeVillageClose")
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.title).font(.system(.headline, design: .rounded).weight(.heavy))
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.84)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("nativeVillage-\(game.rawValue)")
                    Text(game.instruction).font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundStyle(VillageStyle.teal)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14).frame(minHeight: 84)
            board.id(roundID).frame(height: height)
                .background(VillageArt(game.backdrop).background(VillageStyle.sky))
                .clipped()
                .disabled(finished).accessibilityHidden(finished)
        }
    }

    @ViewBuilder private var board: some View {
        switch game {
        case .waterwheel: VillageWaterwheel(onComplete: complete)
        case .postboat: VillagePostboat(onComplete: complete)
        case .bakery: VillageBakery(onComplete: complete)
        case .frontdoor: VillageBridge(onComplete: complete)
        case .lantern: VillageLantern(onComplete: complete)
        }
    }

    private var finishCard: some View {
        ZStack {
            Color.black.opacity(0.26).ignoresSafeArea().accessibilityHidden(true)
            VStack(spacing: 18) {
                VillageArt(game.ending).aspectRatio(1.5, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 19))
                    .shadow(color: .black.opacity(0.16), radius: 3, y: 3)
                    .accessibilityHidden(true)
                Text(game.finish).font(.system(.title, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("nativeVillageFinish")
                if speechGameProgress == nil || guidedReplay != nil {
                    VillageButton(title: "Play again", symbol: "arrow.clockwise") {
                        if let guidedReplay { guidedReplay() }
                        else { finished = false; roundID = UUID() }
                    }.accessibilityIdentifier("nativeVillageReplay")
                }
                Button("Back to adventures") { dismiss() }.font(.body.bold()).frame(minHeight: 44)
                    .accessibilityIdentifier("nativeVillageHome")
            }
            .padding(16).frame(maxWidth: 460)
            .background(VillageStyle.paper, in: RoundedRectangle(cornerRadius: 28))
            .padding(14).accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
        }
    }

    private func complete() {
        guard !finished else { return }
        finished = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onRoundFinished()
    }
}

private extension StoryVillageGame {
    var backdrop: String {
        switch self {
        case .waterwheel: return "day04-waterwheel-garden"
        case .postboat: return "day05-postboat-harbour"
        case .bakery: return "day06-moonberry-bakery"
        case .frontdoor: return "day07-tortoise-bridge"
        case .lantern: return "day08-glowworm-lanterns"
        }
    }

    var ending: String {
        switch self {
        case .waterwheel: return "day04-waterwheel-ending"
        case .postboat: return "day05-postboat-ending"
        case .bakery: return "day06-bakery-ending"
        case .frontdoor: return "day07-bridge-ending"
        case .lantern: return "day08-lantern-ending"
        }
    }
}

/// The games use painted, board-sized scenes with live objects over them.
/// The same normalized coordinates drive the picture and its touch targets.
private struct VillageArt: View {
    let name: String
    let folder: String

    init(_ name: String, folder: String = "daily/") {
        self.name = name
        self.folder = folder
    }

    var body: some View {
        let suffix = folder.isEmpty ? "" : "-v1"
        if let picture = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(folder)\(name)\(suffix).webp") {
            Image(uiImage: picture).resizable().accessibilityHidden(true)
        } else {
            Color.clear
        }
    }
}

private struct VillageTimber: View {
    var trough = false
    var wet = false

    var body: some View {
        ZStack {
            VillageArt("painted-wood-ivory", folder: "")
                .background(VillageStyle.wood)
                .colorMultiply(Color(red: 0.95, green: 0.68, blue: 0.40))
            if trough {
                RoundedRectangle(cornerRadius: 3)
                    .fill(wet ? Color.cyan : Color(red: 0.46, green: 0.27, blue: 0.13))
                    .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.5)).frame(height: 1) }
                    .padding(.vertical, 6)
            } else {
                HStack {
                    ForEach(0..<2) { side in
                        if side == 1 { Spacer() }
                        Circle().fill(VillageStyle.wood).frame(width: 5, height: 5)
                            .shadow(color: .white.opacity(0.65), radius: 0, y: 1)
                    }
                }.padding(.horizontal, 6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.brown, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.3), radius: 1, y: 3)
    }
}

private struct VillageMill: View {
    let wet: Bool
    let diameter: CGFloat
    let angle: Double

    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.29, green: 0.18, blue: 0.13).opacity(0.58))
            ForEach(0..<8) { index in
                VStack(spacing: 0) {
                    VillageTimber().frame(width: diameter * 0.32, height: diameter * 0.14)
                    Rectangle().fill(VillageStyle.wood).frame(width: diameter * 0.08, height: diameter * 0.35)
                    Spacer(minLength: 0)
                }
                .rotationEffect(.degrees(Double(index) * 45))
            }
            Circle().strokeBorder(Color(red: 0.98, green: 0.73, blue: 0.42), lineWidth: 4).padding(4)
            Circle().fill(VillageStyle.wood).frame(width: diameter * 0.32, height: diameter * 0.32)
            Circle().fill(.yellow).frame(width: diameter * 0.14, height: diameter * 0.14)
        }
        .frame(width: diameter, height: diameter)
        .rotationEffect(.radians(angle))
        .shadow(color: .black.opacity(0.38), radius: 3, y: 4)
        .background {
            Ellipse().fill(wet ? Color.cyan : .brown.opacity(0.48))
                .overlay(Ellipse().stroke(.white.opacity(0.65), lineWidth: 2))
                .frame(width: diameter * 1.14, height: diameter * 0.42)
                .offset(y: diameter * 0.39)
        }
    }
}

private struct VillageLaunch: View {
    let heading: Double
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scene

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still || scene != .active)) { frame in
                Canvas { ctx, size in
                    for index in 0..<3 {
                        let shift = still ? 0 : frame.date.timeIntervalSinceReferenceDate * (moving ? 1.2 : 0.45)
                        let f = (shift + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                        let width = 35 + 40 * f
                        let y = moving ? 47 + 22 * f : 11 - 8 * f
                        let ripple = CGRect(x: (size.width - width) / 2, y: y, width: width, height: moving ? 22 : 58 + f * 16)
                        ctx.stroke(Path(ellipseIn: ripple), with: .color(.white.opacity((1 - f) * 0.75)), lineWidth: 2)
                    }
                }
            }
            VillageArt("day05-postboat").frame(width: 33, height: 78)
                .shadow(color: .black.opacity(0.35), radius: 3, x: 2, y: 4)
        }
        .frame(width: 80, height: 80)
        .rotationEffect(.radians(still ? 0 : heading))
    }
}

private struct VillagePier: View {
    let index: Int
    let delivered: Int
    let guided: Bool

    var body: some View {
        let active = index == delivered % 3
        let complete = index < delivered % 3
        ZStack {
            VStack(spacing: 1) {
                ForEach(0..<3) { _ in VillageTimber().frame(width: 56, height: 8) }
            }.offset(y: 15)
            Circle().fill(active ? VillageStyle.teal : VillageStyle.paper)
                .overlay(Circle().strokeBorder(active ? .yellow : .brown, lineWidth: 3))
                .overlay {
                    if complete { Image(systemName: "checkmark").foregroundStyle(VillageStyle.teal) }
                    else { Text("\(index + 1)").foregroundStyle(active ? .white : VillageStyle.ink) }
                }
                .font(.system(size: 19, weight: .black, design: .rounded))
                .frame(width: 38, height: 38).offset(y: -8)
            if active && guided {
                Circle().stroke(.yellow, style: StrokeStyle(lineWidth: 3, dash: [6, 4])).frame(width: 66, height: 66)
            }
        }
        .shadow(color: .black.opacity(0.26), radius: 2, y: 2)
    }
}

private struct VillageReeds: View {
    var body: some View {
        Canvas { ctx, size in
            let bed = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.width / 2)
            ctx.fill(bed, with: .color(.teal.opacity(0.76)))
            ctx.stroke(bed, with: .color(.white.opacity(0.7)), lineWidth: 1.5)
            for i in 0..<25 {
                let x = size.width * (0.16 + CGFloat(i * 7 % 11) / 15)
                let y = size.height * (0.14 + CGFloat(i) / 30)
                var blade = Path()
                blade.move(to: CGPoint(x: x, y: y))
                let tip = CGPoint(x: x + (i.isMultiple(of: 2) ? 7 : -7), y: y - 15)
                blade.addQuadCurve(to: tip, control: CGPoint(x: x, y: y - 13))
                blade.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: tip.x, y: y - 2))
                ctx.fill(blade, with: .color(i.isMultiple(of: 3) ? .yellow : .green))
                ctx.stroke(blade, with: .color(.black.opacity(0.3)), lineWidth: 1)
            }
        }
    }
}

private struct VillageBun: View {
    let index: Int
    var body: some View {
        VillageArt(["day06-bun-round", "day06-bun-berry", "day06-bun-curl"][index % 3])
            .aspectRatio(1, contentMode: .fit)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 3)
    }
}

private struct VillageLamp: View {
    let large, lit: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.yellow.opacity(0.95), .orange.opacity(0.38), .clear],
                                         center: .center, startRadius: 5, endRadius: 58))
                .frame(width: 120, height: 120).opacity(lit ? 1 : 0)
            VillageArt(large ? "day08-great-lantern-unlit" : "day08-mushroom-lamp-unlit")
                .frame(width: large ? 50 : 62, height: 67)
                .shadow(color: lit ? .orange : .black.opacity(0.3), radius: lit ? 12 : 2, y: 3)
            Ellipse().fill(RadialGradient(colors: [.white, .yellow, .orange.opacity(0.10)],
                                          center: .center, startRadius: 0, endRadius: large ? 17 : 22))
                .frame(width: large ? 24 : 43, height: large ? 24 : 14)
                .offset(y: large ? 2 : -6).opacity(lit ? 1 : 0)
        }
        .frame(width: 70, height: 65)
        .scaleEffect(lit ? 1.06 : 1)
        .animation(still ? nil : .spring(response: 0.32, dampingFraction: 0.58), value: lit)
    }
}

private struct VillageFireflies: View {
    let lamps: Int
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scene

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still || scene != .active)) { frame in
            let t = still ? 0 : frame.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for i in 0..<(12 + lamps * 10) {
                    let x = CGFloat(i * 87 % 101) / 100 * size.width
                    let y = CGFloat(i * 131 % 97) / 100 * size.height
                    let phase = t * 1.3 + Double(i)
                    let dot = CGRect(x: x + sin(phase) * 12, y: y + cos(phase) * 18, width: 4, height: 4)
                    context.fill(Path(ellipseIn: dot.insetBy(dx: -4, dy: -4)), with: .color(.yellow.opacity(0.12)))
                    context.fill(Path(ellipseIn: dot), with: .color(.yellow.opacity(0.7 + sin(phase) * 0.3)))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private enum VillageStyle {
    static let paper = Color(red: 1, green: 0.98, blue: 0.94)
    static let ink = Color(red: 0.20, green: 0.19, blue: 0.24)
    static let teal = Color(red: 0.04, green: 0.46, blue: 0.49)
    static let sky = Color(red: 0.90, green: 0.95, blue: 0.95)
    static let wood = Color(red: 0.57, green: 0.38, blue: 0.23)
    static func tick() { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
}

private struct VillageButton: View {
    let title: String
    var symbol: String = "hand.tap.fill"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50).padding(.horizontal, 12)
                .foregroundStyle(.white)
                .background(VillageStyle.teal, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
    }
}

private struct VillageCaption: View {
    let text: String
    var body: some View {
        Text(text).font(.system(.subheadline, design: .rounded).weight(.bold))
            .multilineTextAlignment(.center).padding(11)
            .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 13))
            .shadow(color: .black.opacity(0.14), radius: 2, y: 2)
            .padding(10).allowsHitTesting(false)
    }
}

private struct VillageWaterwheel: View {
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    // Identical straight pieces may occupy any free, aligned outline.
    // The tray index and the slot on the hill are independent.
    @State private var placement: [Int: Int] = [:]
    private var placed: Set<Int> { Set(placement.keys) }
    @State private var turns = [Int](repeating: 0, count: 7)
    @State private var offsets = [CGSize](repeating: .zero, count: 7)
    @State private var selected = 0
    @State private var gate = false
    @StateObject private var power = StoryMovePower()
    private var troughs: Int { (speechGameProgress?.count ?? 4) - 1 }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let compact = geo.size.height < 360
                let nodes = (0...troughs).map { index in
                    let fraction = CGFloat(index) / CGFloat(troughs)
                    let top = max(70, geo.size.height * 0.24)
                    let bottom = max(top + 35, geo.size.height * 0.45)
                    return CGPoint(x: geo.size.width * (0.14 + fraction * 0.69), y: top + fraction * (bottom - top))
                }
                // Use the empty fourth spot in the bottom row on short boards
                // so the wheel never hides the fourth draggable trough.
                let wheel = compact && troughs > 4
                    ? VillageGeometry.trayCenter(7, count: troughs, size: geo.size,
                                                 length: VillageGeometry.distance(nodes[0], nodes[1]))
                    : CGPoint(x: geo.size.width * 0.87, y: geo.size.height * 0.55)
                ZStack(alignment: .top) {
                    Circle().fill(Color.cyan).overlay(Circle().strokeBorder(.brown, lineWidth: 5))
                        .overlay(Image(systemName: "drop.fill").foregroundStyle(.white))
                        .frame(width: 38, height: 38).position(nodes[0]).accessibilityHidden(true)
                    VillageCaption(text: gate ? "The garden has water!" : "\(placed.count) of \(troughs) troughs · Turn, then drag")
                    if speechGameProgress?.hasVoicePower == true {
                        waterGuide(nodes: nodes, size: geo.size)
                    }
                    ForEach(0..<troughs, id: \.self) { index in
                        let a = nodes[index], b = nodes[index + 1]
                        let target = midpoint(index, nodes)
                        let occupied = placement.values.contains(index)
                        let length = VillageGeometry.distance(a, b)
                        let tray = VillageGeometry.trayCenter(index, count: troughs, size: geo.size, length: length)
                        let angle = atan2(b.y - a.y, b.x - a.x)
                        RoundedRectangle(cornerRadius: 6).strokeBorder(
                            power.active && !occupied ? VillageStyle.teal : VillageStyle.wood,
                            style: StrokeStyle(lineWidth: 3, dash: [5, 4]))
                            .background(VillageStyle.paper.opacity(0.76), in: RoundedRectangle(cornerRadius: 6))
                            .frame(width: length, height: power.active && !occupied ? 52 : 26)
                            .rotationEffect(.radians(Double(angle)))
                            .position(target).accessibilityHidden(true)
                        VillageTimber(trough: true, wet: gate)
                            .frame(width: length, height: 26)
                            .rotationEffect(.radians(Double(angle + (placed.contains(index) ? 0 : CGFloat(turns[index] - 1) * .pi / 2))))
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: turns[index])
                            .overlay {
                                if selected == index && !placed.contains(index) {
                                    Circle().strokeBorder(VillageStyle.teal, lineWidth: 3).frame(width: 46, height: 46)
                                }
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                            .position(placement[index].map { midpoint($0, nodes) }
                                      ?? CGPoint(x: tray.x + offsets[index].width, y: tray.y + offsets[index].height))
                            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                guard speechGameProgress?.isMoveActive != false, !placed.contains(index) else { return }
                                selected = index
                                offsets[index] = value.translation
                            }.onEnded { value in
                                guard !placed.contains(index) else { return }
                                let end = CGPoint(x: tray.x + value.translation.width, y: tray.y + value.translation.height)
                                defer { offsets[index] = .zero }
                                drop(index, at: end, nodes: nodes)
                            })
                            .accessibilityLabel("Wooden trough \(index + 1)\(placed.contains(index) ? ", placed" : "")")
                            .accessibilityAction(named: "Turn trough") {
                                guard !placed.contains(index) else { return }
                                selected = index
                                turn()
                            }
                            .accessibilityAction(named: "Place on matching outline") {
                                if let slot = (0..<troughs).first(where: { !placement.values.contains($0) }) {
                                    place(index, in: slot)
                                }
                            }
                            .accessibilityIdentifier("village-water-trough-\(index)")
                    }
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !gate || reduceMotion || scenePhase != .active)) { timeline in
                        VillageMill(wet: gate, diameter: compact ? 44 : min(72, geo.size.width * 0.20),
                                    angle: gate && !reduceMotion ? timeline.date.timeIntervalSinceReferenceDate * 1.8 : 0)
                    }.position(wheel).allowsHitTesting(false).accessibilityHidden(true)
                    HStack(spacing: compact ? 8 : 14) {
                        ForEach(0..<3) { i in
                            ZStack {
                                Image(systemName: "leaf.fill").foregroundStyle(.green)
                                    .rotationEffect(.degrees(i == 1 ? -15 : 10))
                                if gate {
                                    Image(systemName: "camera.macro").foregroundStyle(.pink)
                                        .offset(y: -12)
                                }
                            }
                            .font(.system(size: compact ? 20 : 29))
                            .shadow(color: .black.opacity(0.22), radius: 1, y: 2)
                        }
                    }.position(x: geo.size.width * 0.36, y: geo.size.height * 0.53)
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            Group {
                if gate {
                    VillageButton(title: "The garden is watered", symbol: "checkmark") { onComplete() }
                } else if placed.count == troughs {
                    VillageButton(title: "Open the water gate", symbol: "drop.fill") {
                        guard speechGameProgress?.isMoveActive != false, !gate, placed.count == troughs else { return }
                        gate = true
                        VillageStyle.tick()
                        if let speechGameProgress { speechGameProgress.advance(); onComplete() }
                    }
                        .accessibilityIdentifier("village-water-gate")
                } else {
                    VillageButton(title: "Turn trough \(selected + 1)", symbol: "rotate.right") { turn() }
                        .accessibilityIdentifier("village-water-turn")
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        }
        .modifier(StoryMovePowerControls(power: power, title: "Wider leaves", id: "village-water-help",
                                        enabled: placed.count < troughs && !offsets.contains { $0 != .zero }))
    }

    @ViewBuilder private func waterGuide(nodes: [CGPoint], size: CGSize) -> some View {
        if let slot = (0..<troughs).first(where: { !placement.values.contains($0) }) {
            let tray = VillageGeometry.trayCenter(selected, count: troughs, size: size,
                                                   length: VillageGeometry.distance(nodes[0], nodes[1]))
            let piece = CGPoint(x: tray.x + offsets[selected].width, y: tray.y + offsets[selected].height)
            let ready = !turns[selected].isMultiple(of: 2)
            let destination = midpoint(slot, nodes)
            if ready {
                StoryVoiceTrail(points: [piece, destination], color: .blue)
            } else {
                Image(systemName: "rotate.right").font(.headline.bold())
                    .foregroundStyle(.white).frame(width: 28, height: 28).background(VillageStyle.teal, in: Circle())
                    .position(x: piece.x + 23, y: piece.y).allowsHitTesting(false).accessibilityHidden(true)
            }
            Image(systemName: "drop.fill").foregroundStyle(.blue)
                .position(destination).allowsHitTesting(false).accessibilityHidden(true)
        } else if !gate {
            StoryVoiceTrail(points: nodes, color: .blue)
        }
    }

    private func midpoint(_ index: Int, _ nodes: [CGPoint]) -> CGPoint {
        CGPoint(x: (nodes[index].x + nodes[index + 1].x) / 2, y: (nodes[index].y + nodes[index + 1].y) / 2)
    }

    private func turn() {
        guard speechGameProgress?.isMoveActive != false, !placed.contains(selected) else { return }
        turns[selected] = (turns[selected] + 1) % 4
        VillageStyle.tick()
    }

    private func drop(_ index: Int, at end: CGPoint, nodes: [CGPoint]) {
        guard nodes.count == troughs + 1 else { return }
        let available = (0..<troughs).filter { !placement.values.contains($0) }
        guard let slot = available.min(by: {
            VillageGeometry.distance(end, midpoint($0, nodes)) < VillageGeometry.distance(end, midpoint($1, nodes))
        }), VillageGeometry.distance(end, midpoint(slot, nodes)) < VillagePowerGeometry.troughCatch(powered: power.active)
        else { return }
        place(index, in: slot)
    }

    private func place(_ index: Int, in target: Int) {
        guard speechGameProgress?.isMoveActive != false, !placed.contains(index), !placement.values.contains(target),
              (0..<troughs).contains(index), (0..<troughs).contains(target), turns[index] % 2 == 1 else { return }
        placement[index] = target
        selected = (0..<troughs).first { !placed.contains($0) } ?? index
        VillageStyle.tick()
        speechGameProgress?.advance()
    }
}

private struct VillagePostboat: View {
    let onComplete: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var boat = CGPoint(x: 0.57, y: 0.84)
    @State private var previousDrag: CGSize?
    @State private var heading = 0.0
    @State private var delivered = 0
    @State private var parcelOffset = CGSize.zero
    @StateObject private var power = StoryMovePower()
    private let docks = [CGPoint(x: 0.23, y: 0.24), CGPoint(x: 0.78, y: 0.48), CGPoint(x: 0.24, y: 0.68)]
    private var goal: Int { speechGameProgress?.count ?? docks.count }

    var body: some View {
        GeometryReader { geo in
            let dock = docks[delivered % docks.count]
            let atDock = VillageGeometry.distance(boat, dock) < 0.20
            let reeds = CGRect(x: geo.size.width * 0.44, y: geo.size.height * 0.34, width: geo.size.width * 0.11, height: geo.size.height * 0.26)
            let boatPoint = pixel(boat, geo.size)
            let parcel = VillageGeometry.parcelCenter(boat: boatPoint, size: geo.size)
            ZStack(alignment: .top) {
                VillageCaption(text: "\(delivered) of \(goal) deliveries · \(atDock ? "Carry the parcel to its number" : "Steer around the reeds")")
                if speechGameProgress?.hasVoicePower == true {
                    let flag = pixel(dock, geo.size)
                    let from = CGPoint(x: parcel.x + parcelOffset.width, y: parcel.y + parcelOffset.height)
                    StoryVoiceTrail(points: atDock ? [from, flag] :
                        VillageGeometry.pilotRoute(from: boatPoint, to: flag, reeds: reeds))
                }
                VillageReeds().frame(width: reeds.width, height: reeds.height)
                    .position(x: reeds.midX, y: reeds.midY).accessibilityHidden(true)
                ForEach(0..<3) { index in
                    VillagePier(index: index, delivered: delivered, guided: speechGameProgress?.hasVoicePower == true)
                        .frame(width: 64, height: 64)
                        .position(pixel(docks[index], geo.size)).accessibilityHidden(true)
                }
                VillageLaunch(heading: heading, moving: previousDrag != nil)
                    .contentShape(Rectangle()).position(boatPoint)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        steer(value.translation, in: geo.size, reeds: reeds)
                    }.onEnded { _ in previousDrag = nil })
                    .accessibilityLabel("Postboat. Drag around the reeds to dock \(delivered % docks.count + 1).")
                    .accessibilityAction(named: "Steer beside the next dock") { boat = CGPoint(x: dock.x + (dock.x < 0.5 ? 0.15 : -0.15), y: dock.y) }
                    .accessibilityIdentifier("village-postboat-steer")
                if atDock && delivered < goal {
                    VillageTimber()
                        .overlay { Rectangle().fill(.red).frame(height: 5) }
                        .overlay { Rectangle().fill(.red).frame(width: 5) }
                        .overlay { Image(systemName: "envelope.fill").foregroundStyle(.white).shadow(radius: 2) }
                        .frame(width: 44, height: 38)
                        .frame(width: 58, height: 58).contentShape(Rectangle())
                        .position(x: parcel.x + parcelOffset.width, y: parcel.y + parcelOffset.height)
                        .gesture(DragGesture(minimumDistance: 0).onChanged { parcelOffset = $0.translation }.onEnded { value in
                            let end = CGPoint(x: parcel.x + value.translation.width, y: parcel.y + value.translation.height)
                            if VillageGeometry.distance(end, pixel(dock, geo.size)) < 52 { deliver() }
                            parcelOffset = .zero
                        })
                        .accessibilityLabel("Parcel for dock \(delivered % docks.count + 1)")
                        .accessibilityAction(named: "Carry parcel to dock") { deliver() }
                        .accessibilityIdentifier("village-postboat-parcel")
                }
                if boatPoint.y + 40 < geo.size.height - 60 {
                    VStack {
                        Spacer()
                        VillageCaption(text: power.active ? "Calm water · steer, stop, dock" : "Drag the boat. The reeds block its path.")
                    }
                }
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: "Calm water", id: "village-postboat-help",
                                        enabled: previousDrag == nil && parcelOffset == .zero))
        .onChange(of: speechGameProgress?.isMoveActive) { _ in previousDrag = nil; parcelOffset = .zero }
    }

    private func pixel(_ point: CGPoint, _ size: CGSize) -> CGPoint { CGPoint(x: point.x * size.width, y: point.y * size.height) }
    private func steer(_ translation: CGSize, in size: CGSize, reeds: CGRect) {
        guard speechGameProgress?.isMoveActive != false, size.width > 0, size.height > 0 else { return }
        defer { previousDrag = translation }
        let last = previousDrag ?? .zero
        let dx = (translation.width - last.width) / size.width
        let dy = (translation.height - last.height) / size.height
        // The current acts only as the child steers. Reduced drift never moves
        // the boat by itself or steers through the reed bed.
        let drift = VillagePowerGeometry.currentScale(powered: power.active) * hypot(dx, dy)
        let next = CGPoint(x: max(0.10, min(0.90, boat.x + dx + drift * 0.22)),
                           y: max(0.17, min(0.87, boat.y + dy - drift * 0.10)))
        if !VillageGeometry.crosses(pixel(boat, size), pixel(next, size), rect: reeds.insetBy(dx: -18, dy: -18)) {
            if hypot(dx, dy) > 0.002 { heading = atan2(dx, -dy) }
            boat = next
        }
    }

    private func deliver() {
        guard speechGameProgress?.isMoveActive != false, delivered < goal else { return }
        delivered += 1
        VillageStyle.tick()
        speechGameProgress?.advance()
        if delivered == goal { onComplete() }
    }
}

private struct VillageBakery: View {
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var stage = 0
    @State private var jug = CGSize.zero
    @State private var stirred: CGFloat = 0
    @State private var previousAngle: CGFloat?
    @State private var shaped: Set<Int> = []
    @State private var dough = CGSize.zero
    @State private var heat = 0.20
    @State private var holding = false
    @State private var baked = 0.0
    @State private var previousTick: Date?
    @StateObject private var power = StoryMovePower()
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    private var buns: Int { (speechGameProgress?.count ?? 6) - 3 }
    private var heatBand: ClosedRange<Double> {
        VillagePowerGeometry.heatBand(young: speechGameProgress?.count == 5, powered: power.active)
    }

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.46)
            let tray = CGPoint(x: geo.size.width * 0.24, y: geo.size.height * 0.76)
            ZStack(alignment: .top) {
                VillageCaption(text: ["Drag the jug over the bowl", "Stir the dough in circles", "Shape the buns on the tray", "Keep the oven in the warm band"][stage])
                if stage < 2 {
                    let diameter = min(geo.size.width * 0.54, geo.size.height * 0.36)
                    VillageArt("cake-bowl", folder: "game/").frame(width: diameter, height: diameter)
                        .shadow(color: .black.opacity(0.23), radius: 4, y: 5)
                        .position(center).accessibilityHidden(true)
                    if stage == 1 {
                        Circle().fill(Color(red: 0.97, green: 0.84, blue: 0.62))
                            .frame(width: diameter * 0.68, height: diameter * 0.68)
                            .position(center).allowsHitTesting(false)
                        VillageArt("cake-spoon", folder: "game/").frame(width: diameter * 0.25, height: diameter * 0.74)
                            .offset(y: -diameter * 0.33)
                            .rotationEffect(.radians(Double(previousAngle ?? stirred) + .pi / 2))
                            .position(center).allowsHitTesting(false)
                    }
                    if speechGameProgress?.hasVoicePower == true {
                        if stage == 0 {
                            StoryVoiceTrail(points: [CGPoint(x: tray.x + jug.width, y: tray.y + jug.height), center],
                                            color: .orange)
                        } else {
                            let radius = min(56, geo.size.width * 0.17)
                            Circle().trim(from: 0, to: min(1, stirred / (3 * .pi)))
                                .stroke(SonaPalette.yellow, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                .frame(width: radius * 2, height: radius * 2)
                                .rotationEffect(.degrees(-90)).position(center)
                                .allowsHitTesting(false).accessibilityHidden(true)
                            Image(systemName: "arrow.clockwise").font(.title.bold())
                                .foregroundStyle(VillageStyle.ink).position(center)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    if stage == 0 {
                        VillageArt("cake-jug", folder: "game/")
                            .frame(width: 90, height: 90).shadow(color: .black.opacity(0.25), radius: 4, y: 4)
                            .rotationEffect(.degrees(jug == .zero ? 0 : 30))
                            .position(x: tray.x + jug.width, y: tray.y + jug.height)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { jug = $0.translation }.onEnded { value in
                                let end = CGPoint(x: tray.x + value.translation.width, y: tray.y + value.translation.height)
                                if VillageGeometry.distance(end, center) < VillagePowerGeometry.pourCatch(powered: power.active) { pour() }
                                jug = .zero
                            })
                            .accessibilityLabel("Jug of ingredients")
                            .accessibilityAction(named: "Pour into bowl", pour)
                            .accessibilityIdentifier("village-bakery-pour")
                    } else {
                        Circle().fill(.clear).contentShape(Circle()).frame(width: geo.size.width * 0.9, height: geo.size.width * 0.9)
                            .position(center)
                            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("village-bakery")).onChanged { value in
                                let dx = value.location.x - center.x, dy = value.location.y - center.y
                                guard hypot(dx, dy) > VillagePowerGeometry.stirInner(powered: power.active) else {
                                    previousAngle = nil
                                    return
                                }
                                let angle = atan2(dy, dx)
                                if let previous = previousAngle {
                                    let delta = VillageGeometry.angleDifference(angle, previous)
                                    if abs(delta) < .pi / 2 { stir(abs(delta)) }
                                }
                                previousAngle = angle
                            }.onEnded { _ in previousAngle = nil })
                            .accessibilityLabel("Mixing bowl. Stir in circles.")
                            .accessibilityAction(named: "Stir a quarter turn") { stir(.pi / 2) }
                            .accessibilityIdentifier("village-bakery-stir")
                        ProgressView(value: Double(stirred), total: Double(3 * CGFloat.pi)).tint(VillageStyle.teal)
                            .frame(width: geo.size.width * 0.65).position(x: center.x, y: geo.size.height * 0.75)
                    }
                } else if stage == 2 {
                    RoundedRectangle(cornerRadius: 19).fill(VillageStyle.ink.opacity(0.75))
                        .frame(width: geo.size.width * 0.92, height: 138).position(center)
                    ForEach(0..<buns, id: \.self) { index in
                        Ellipse().fill(Color.white.opacity(0.16))
                            .overlay(Ellipse().strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [4, 4])))
                            .overlay { if shaped.contains(index) { VillageBun(index: index) } }
                            .frame(width: min(66, geo.size.width * 0.83 / CGFloat(buns)), height: 90)
                            .position(bunPlace(index, size: geo.size))
                    }.accessibilityHidden(true)
                    if speechGameProgress?.hasVoicePower == true,
                       let next = (0..<buns).first(where: { !shaped.contains($0) }) {
                        let source = CGPoint(x: tray.x + dough.width, y: tray.y + dough.height)
                        StoryVoiceTrail(points: [source, bunPlace(next, size: geo.size)], color: .orange)
                    }
                    Circle().fill(RadialGradient(colors: [.white, Color(red: 0.97, green: 0.82, blue: 0.59), .brown],
                                                   center: .topLeading, startRadius: 8, endRadius: 84))
                        .frame(width: 68, height: 68).shadow(color: .black.opacity(0.22), radius: 3, y: 4)
                        .position(x: tray.x + dough.width, y: tray.y + dough.height)
                        .gesture(DragGesture(minimumDistance: 0).onChanged { dough = $0.translation }.onEnded { value in
                            let end = CGPoint(x: tray.x + value.translation.width, y: tray.y + value.translation.height)
                            let candidate = (0..<buns).filter { !shaped.contains($0) }.min {
                                VillageGeometry.distance(end, bunPlace($0, size: geo.size)) <
                                    VillageGeometry.distance(end, bunPlace($1, size: geo.size))
                            }
                            if let candidate, VillageGeometry.distance(end, bunPlace(candidate, size: geo.size)) <
                                VillagePowerGeometry.bunCatch(powered: power.active) { shape(candidate) }
                            dough = .zero
                        })
                        .accessibilityLabel("Soft dough. Drag into a bun outline.")
                        .accessibilityAction(named: "Shape next bun") { if let next = (0..<buns).first(where: { !shaped.contains($0) }) { shape(next) } }
                        .accessibilityIdentifier("village-bakery-shape")
                } else {
                    let compact = geo.size.height < 420
                    VStack(spacing: compact ? 8 : 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 15).fill(VillageStyle.wood)
                            RoundedRectangle(cornerRadius: 8).fill(VillageStyle.ink)
                                .overlay(Color.orange.opacity(heat * 0.6)).padding(12)
                            HStack(spacing: 9) {
                                ForEach(0..<buns, id: \.self) { index in
                                    VillageBun(index: index).frame(width: 23, height: 29)
                                        .scaleEffect(0.72 + baked * 0.42).saturation(0.5 + baked * 0.5)
                                }
                            }
                        }.frame(width: max(130, CGFloat(buns) * 32 + 21), height: compact ? 58 : 100).accessibilityHidden(true)
                        Text(heatBand.contains(heat) ? "A lovely warm oven" : "Move the heat into the middle")
                            .font(.subheadline.bold())
                        GeometryReader { rail in
                            Capsule().fill(VillageStyle.wood.opacity(0.15))
                            Capsule().fill(.yellow.opacity(0.8))
                                .frame(width: rail.size.width * (heatBand.upperBound - heatBand.lowerBound))
                                .offset(x: rail.size.width * heatBand.lowerBound)
                            if speechGameProgress?.hasVoicePower == true {
                                let center = (heatBand.lowerBound + heatBand.upperBound) / 2
                                Image(systemName: "flame.fill").font(.caption).foregroundStyle(VillageStyle.wood)
                                    .position(x: rail.size.width * center, y: 3)
                            }
                        }.frame(height: 6).accessibilityHidden(true)
                        Slider(value: $heat, in: 0...1).tint(VillageStyle.teal)
                            .accessibilityLabel("Oven heat. Warm band \(Int((heatBand.lowerBound * 100).rounded())) to \(Int((heatBand.upperBound * 100).rounded())) percent.")
                            .accessibilityIdentifier("village-bakery-heat")
                        ProgressView(value: baked).tint(VillageStyle.teal).accessibilityLabel("Baking progress")
                        Text("Hold to bake").font(.body.bold()).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .background(VillageStyle.teal, in: RoundedRectangle(cornerRadius: 17))
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in holding = true }.onEnded { _ in holding = false; previousTick = nil })
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { bake(0.25) }
                            .accessibilityIdentifier("village-bakery-bake")
                    }.padding(12)
                        .background(VillageStyle.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: 20))
                        .padding(.horizontal, 12).padding(.top, 48).padding(.bottom, 8).frame(maxHeight: .infinity)
                }
            }.coordinateSpace(name: "village-bakery")
        }
        .modifier(StoryMovePowerControls(power: power, title: "Steady hands", id: "village-bakery-help",
                                        enabled: jug == .zero && dough == .zero && previousAngle == nil && !holding))
        .onReceive(clock) { now in
            guard scenePhase == .active, speechGameProgress?.isMoveActive != false, holding, stage == 3 else {
                previousTick = nil
                return
            }
            let dt = max(0, min(0.05, now.timeIntervalSince(previousTick ?? now)))
            previousTick = now
            bake(dt / 2.3)
        }
        .onChange(of: scenePhase) { _ in holding = false; previousTick = nil; previousAngle = nil }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in holding = false; previousTick = nil; previousAngle = nil }
        .onDisappear { holding = false; previousTick = nil }
    }

    private func bunPlace(_ index: Int, size: CGSize) -> CGPoint {
        CGPoint(x: size.width * (0.1 + 0.8 * (CGFloat(index) + 0.5) / CGFloat(buns)), y: size.height * 0.46)
    }

    private func pour() {
        guard speechGameProgress?.isMoveActive != false, stage == 0 else { return }
        stage = 1
        VillageStyle.tick()
        speechGameProgress?.advance()
    }
    private func stir(_ amount: CGFloat) {
        guard speechGameProgress?.isMoveActive != false, stage == 1 else { return }
        stirred = min(3 * .pi, stirred + amount)
        if stirred >= 3 * .pi { stage = 2; VillageStyle.tick(); speechGameProgress?.advance() }
    }
    private func shape(_ index: Int) {
        guard speechGameProgress?.isMoveActive != false, stage == 2, shaped.insert(index).inserted else { return }
        VillageStyle.tick()
        speechGameProgress?.advance()
        if shaped.count == buns { stage = 3 }
    }
    private func bake(_ amount: Double) {
        guard speechGameProgress?.isMoveActive != false, stage == 3, heatBand.contains(heat), baked < 1 else { return }
        baked = min(1, baked + amount)
        if baked == 1 { holding = false; speechGameProgress?.advance(); onComplete() }
    }
}

private struct VillageBridge: View {
    let onComplete: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var placed = 0
    @State private var turned = false
    @State private var lifted = false
    @State private var sway = 0.0
    @State private var offset = CGSize.zero
    @State private var cart = CGSize.zero
    @StateObject private var power = StoryMovePower()
    private var pieces: Int { (speechGameProgress?.count ?? 4) - 1 }

    var body: some View {
        GeometryReader { geo in
            let target = support(min(placed, pieces - 1), in: geo.size)
            // The load starts upright. Leave room below the sockets and above
            // the 50-point turn button, including its 14-point bottom inset.
            let room = max(38, geo.size.height - target.y - 19 - 72 - 5)
            let pieceWidth = min(geo.size.width * 0.8 / CGFloat(pieces), room)
            let lowerLimit = geo.size.height - 72 - max(19, pieceWidth / 2)
            let source = CGPoint(x: geo.size.width * 0.20, y: min(geo.size.height * 0.78, lowerLimit))
            let load = CGPoint(x: source.x + offset.width, y: source.y + offset.height)
            ZStack(alignment: .top) {
                if placed < pieces {
                    let railY = max(72, geo.size.height * 0.16)
                    VillageTimber().frame(width: geo.size.width * 0.93, height: 12)
                        .position(x: geo.size.width / 2, y: railY)
                    VillageTimber().frame(width: 40, height: 24).position(x: load.x, y: railY)
                }
                VillageCaption(text: placed < pieces ? "\(placed) of \(pieces) pieces · Lift, turn, then lower" : "Guide Tortoise’s cart across the bridge")
                    .zIndex(1)
                ForEach(0..<pieces, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 5)
                        .fill(.white.opacity(0.65))
                        .overlay { if index < placed { VillageTimber() } }
                        .overlay(RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(power.active && index == placed ? VillageStyle.teal : VillageStyle.wood,
                                          style: StrokeStyle(lineWidth: 2, dash: index < placed ? [] : [5, 4])))
                        .frame(width: pieceWidth, height: 38)
                        .position(support(index, in: geo.size))
                }.accessibilityHidden(true)
                if speechGameProgress?.hasVoicePower == true {
                    if placed < pieces {
                        let over = CGPoint(x: target.x, y: target.y - 55)
                        StoryVoiceTrail(points: [load, lifted ? target : over])
                        if !turned {
                            Image(systemName: "rotate.right").font(.headline.bold())
                                .foregroundStyle(.white).frame(width: 27, height: 27)
                                .background(VillageStyle.teal, in: Circle())
                                .position(over).allowsHitTesting(false).accessibilityHidden(true)
                        } else {
                            Image(systemName: lifted ? "arrow.down" : "arrow.up").font(.headline.bold())
                                .foregroundStyle(.white).frame(width: 27, height: 27)
                                .background(VillageStyle.teal, in: Circle())
                                .position(over).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    } else {
                        let y = geo.size.height * 0.43
                        StoryVoiceTrail(points: [CGPoint(x: geo.size.width * 0.12 + cart.width, y: y),
                                                 CGPoint(x: geo.size.width * 0.90, y: y)])
                    }
                }
                if placed < pieces {
                    if power.active {
                        Circle().strokeBorder(VillageStyle.teal.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                            .frame(width: VillagePowerGeometry.craneCatch(powered: true) * 2,
                                   height: VillagePowerGeometry.craneCatch(powered: true) * 2)
                            .position(target).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    Path { path in path.move(to: CGPoint(x: load.x, y: max(72, geo.size.height * 0.16))); path.addLine(to: load) }
                        .stroke(VillageStyle.ink, style: StrokeStyle(lineWidth: 3, dash: [4, 3])).allowsHitTesting(false)
                    VillageTimber()
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white, lineWidth: 2))
                        .frame(width: pieceWidth, height: 38)
                        .rotationEffect(.degrees((turned ? 0 : 90) + sway)).position(load)
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            let step = value.translation.width - offset.width
                            sway = VillagePowerGeometry.sway(previous: sway, travel: step, powered: power.active)
                            offset = value.translation
                            if source.y + offset.height < target.y - 30 { lifted = true }
                        }.onEnded { value in
                            let end = CGPoint(x: source.x + value.translation.width, y: source.y + value.translation.height)
                            let radius = VillagePowerGeometry.craneCatch(powered: power.active)
                            let angle = VillagePowerGeometry.craneAngle(young: speechGameProgress?.count == 5, powered: power.active)
                            if lifted && turned && abs(sway) <= angle && VillageGeometry.distance(end, target) < radius {
                                place()
                            }
                            offset = .zero
                            sway = 0
                        })
                        .accessibilityLabel("Crane load. Lift above the supports, turn and lower.")
                        .accessibilityAction(named: "Lift above supports") { lifted = true }
                        .accessibilityAction(named: "Turn load") { turned.toggle() }
                        .accessibilityAction(named: "Lower onto supports") { if lifted && turned { place() } }
                        .accessibilityIdentifier("village-bridge-load")
                    VStack { Spacer(); VillageButton(title: turned ? "Load is level" : "Turn load", symbol: "rotate.right") { turned.toggle(); VillageStyle.tick() } }.padding(14)
                } else {
                    VillageArt("day07-moving-cart")
                        .frame(width: min(80, geo.size.width * 0.22), height: min(54, geo.size.width * 0.15))
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 3)
                        .rotationEffect(.degrees(sin(cart.width * 0.18) * 2))
                    .frame(width: 92, height: 70).contentShape(Rectangle())
                    .position(x: geo.size.width * 0.12 + cart.width, y: geo.size.height * 0.43 + cart.height)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        guard abs(value.translation.height) < VillagePowerGeometry.cartClearance(powered: power.active) else { return }
                        cart = CGSize(width: max(0, min(geo.size.width * 0.78, value.translation.width)), height: 0)
                    }.onEnded { value in
                        let clearance = VillagePowerGeometry.cartClearance(powered: power.active)
                        if value.translation.width > geo.size.width * 0.68 && abs(value.translation.height) < clearance { finishCart() }
                        else { cart = .zero }
                    })
                    .accessibilityLabel("Tortoise’s moving cart")
                    .accessibilityAction(named: "Guide cart across the finished bridge", finishCart)
                    .accessibilityIdentifier("village-bridge-cart")
                }
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: placed < pieces ? "Steady crane" : "Steady cart",
                                        id: "village-bridge-help", enabled: offset == .zero && cart == .zero))
    }

    private func support(_ index: Int, in size: CGSize) -> CGPoint {
        CGPoint(x: size.width * (0.1 + (CGFloat(index) + 0.5) * 0.8 / CGFloat(pieces)), y: size.height * 0.46)
    }
    private func place() {
        guard speechGameProgress?.isMoveActive != false, placed < pieces else { return }
        placed += 1
        offset = .zero; turned = false; lifted = false; sway = 0
        VillageStyle.tick()
        speechGameProgress?.advance()
    }
    private func finishCart() {
        guard speechGameProgress?.isMoveActive != false, placed == pieces else { return }
        speechGameProgress?.advance()
        onComplete()
    }
}

private struct VillageLantern: View {
    let onComplete: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var supply = [false, false, false]
    @State private var returns = [false, false, false]
    @State private var switches = [false, false, false]
    @State private var master = true
    @State private var offsets = [CGSize.zero, CGSize.zero]
    @State private var closedFirstSwitch = false
    @StateObject private var power = StoryMovePower()
    private let lamps = [CGPoint(x: 0.23, y: 0.25), CGPoint(x: 0.77, y: 0.25), CGPoint(x: 0.51, y: 0.57)]
    private var lampCount: Int { speechGameProgress?.count == 5 ? 2 : lamps.count }
    private var lit: [Bool] { (0..<lampCount).map { master && supply[$0] && returns[$0] && switches[$0] } }
    private var current: Int { (0..<lampCount).first { !supply[$0] || !returns[$0] } ?? lampCount - 1 }
    private var wired: Bool { (0..<lampCount).allSatisfy { supply[$0] && returns[$0] } }

    private func center(_ lamp: Int, in size: CGSize) -> CGPoint {
        CGPoint(x: lamps[lamp].x * size.width, y: max(105, lamps[lamp].y * size.height))
    }

    var body: some View {
        GeometryReader { geo in
            let source = CGPoint(x: geo.size.width * 0.18, y: geo.size.height * 0.85)
            let index = current
            ZStack(alignment: .top) {
                Color.indigo.opacity(0.25)
                VillageFireflies(lamps: lit.filter { $0 }.count)
                VillageCaption(text: "\(lit.filter { $0 }.count) of \(lampCount) lights · Each lamp needs a full loop")
                ForEach(0..<lampCount, id: \.self) { lamp in
                    let point = center(lamp, in: geo.size)
                    ForEach(0..<2) { role in
                        let pin = CGPoint(x: point.x + (role == 0 ? -23 : 23), y: point.y + 37)
                        let origin = CGPoint(x: source.x + CGFloat(role) * 24, y: source.y)
                        let control = CGPoint(x: pin.x, y: source.y - 30)
                        let reachesPin = master && (role == 0 ? supply[lamp] : lit[lamp])
                        if role == 0 ? supply[lamp] : returns[lamp] {
                            Path { path in
                                path.move(to: origin)
                                path.addQuadCurve(to: pin, control: control)
                            }.stroke(role == 0 ? Color.pink : .cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .allowsHitTesting(false)
                        }
                        if power.active && reachesPin {
                            let age = power.duration - power.remaining
                            let fraction = (age * 0.85 + Double(lamp) * 0.13).truncatingRemainder(dividingBy: 1)
                            let pulse = reduceMotion ? pin : VillageGeometry.point(onCurveFrom: origin, through: control, to: pin,
                                                                                  fraction: role == 0 ? fraction : 1 - fraction)
                            Circle().fill(.yellow).shadow(color: .yellow, radius: 8)
                                .frame(width: 9, height: 9).position(pulse)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                        if power.active && lamp == index && !(role == 0 ? supply[lamp] : returns[lamp]) {
                            Circle().strokeBorder(.yellow.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                                .frame(width: 35, height: 35).position(pin)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                        Circle().fill(role == 0 ? .pink : .cyan).frame(width: 17, height: 17)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .shadow(color: .black.opacity(0.4), radius: 2, y: 2)
                            .position(pin).accessibilityHidden(true)
                    }
                    Button {
                        guard speechGameProgress?.isMoveActive != false, speechGameProgress == nil || wired else { return }
                        switches[lamp].toggle()
                        VillageStyle.tick()
                        if speechGameProgress?.count == 8, !closedFirstSwitch, wired, switches[lamp] {
                            closedFirstSwitch = true
                            speechGameProgress?.advance()
                        }
                    } label: {
                        VStack(spacing: 6) {
                            VillageLamp(large: lamp == lampCount - 1, lit: lit[lamp])
                            Image(systemName: switches[lamp] ? "checkmark.circle.fill" : "circle").font(.caption)
                                .foregroundStyle(switches[lamp] ? .yellow : .white)
                                .background(VillageStyle.ink, in: Circle())
                        }.frame(width: 76, height: 89)
                    }
                    .buttonStyle(.plain).position(point)
                    .disabled(speechGameProgress != nil && !wired)
                    .accessibilityLabel("Lamp \(lamp + 1), \(lit[lamp] ? "glowing" : "dark"), switch \(switches[lamp] ? "closed" : "open")")
                    .accessibilityHint("Both cords and the power box must be connected for light.")
                    .accessibilityIdentifier("village-lantern-switch-\(lamp)")
                }
                if speechGameProgress?.hasVoicePower == true && wired {
                    ForEach(0..<lampCount, id: \.self) { lamp in
                        if !switches[lamp] {
                            Circle().stroke(.yellow, style: StrokeStyle(lineWidth: 3, dash: [4, 5]))
                                .frame(width: 72, height: 72).position(center(lamp, in: geo.size))
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    if !master {
                        Circle().stroke(.yellow, lineWidth: 3).frame(width: 80, height: 80)
                            .position(source).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                Button { master.toggle(); VillageStyle.tick() } label: {
                    Image(systemName: master ? "power.circle.fill" : "power.circle")
                        .font(.system(size: 52)).foregroundStyle(master ? .yellow : .white)
                        .frame(width: 70, height: 70).background(VillageStyle.ink, in: RoundedRectangle(cornerRadius: 16))
                }.position(source).buttonStyle(.plain)
                    .accessibilityLabel("Power box, \(master ? "on" : "off")")
                    .accessibilityIdentifier("village-lantern-power")
                if !supply[index] || !returns[index] {
                    ForEach(0..<2) { role in
                        if !(role == 0 ? supply[index] : returns[index]) {
                            let tray = CGPoint(x: geo.size.width * (role == 0 ? 0.67 : 0.84), y: geo.size.height * 0.82)
                            let point = center(index, in: geo.size)
                            let target = CGPoint(x: point.x + (role == 0 ? -23 : 23), y: point.y + 37)
                            if speechGameProgress?.hasVoicePower == true {
                                let start = CGPoint(x: tray.x + offsets[role].width, y: tray.y + offsets[role].height)
                                StoryVoiceTrail(points: [start, target], color: role == 0 ? .pink : .cyan)
                            }
                            Circle().fill(role == 0 ? .pink : .cyan).frame(width: 44, height: 44)
                                .overlay(Image(systemName: "powerplug.fill").font(.body.bold()).foregroundStyle(.white))
                                .position(x: tray.x + offsets[role].width, y: tray.y + offsets[role].height)
                                .gesture(DragGesture(minimumDistance: 0).onChanged { offsets[role] = $0.translation }.onEnded { value in
                                    let end = CGPoint(x: tray.x + value.translation.width, y: tray.y + value.translation.height)
                                    let radius = VillagePowerGeometry.socketCatch(powered: power.active)
                                    if VillageGeometry.socketMatches(end, target: target, role: role, radius: radius) {
                                        connect(role, lamp: index)
                                    }
                                    offsets[role] = .zero
                                })
                                .accessibilityLabel("\(role == 0 ? "Pink supply" : "Blue return") cord for lamp \(index + 1)")
                                .accessibilityAction(named: "Connect to matching socket") { connect(role, lamp: index) }
                                .accessibilityIdentifier("village-lantern-cord-\(role)")
                        }
                    }
                }
                if lit.allSatisfy({ $0 }) {
                    VStack {
                        Spacer()
                        VillageButton(title: "The woodland is glowing", symbol: "sparkles") {
                            guard speechGameProgress?.isMoveActive != false, lit.allSatisfy({ $0 }) else { return }
                            speechGameProgress?.advance()
                            onComplete()
                        }
                    }.padding(14)
                }
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: "Light pulse", id: "village-lantern-help",
                                        enabled: !offsets.contains { $0 != .zero }))
    }

    private func connect(_ role: Int, lamp: Int) {
        guard speechGameProgress?.isMoveActive != false,
              role == 0 ? !supply[lamp] : !returns[lamp] else { return }
        if role == 0 { supply[lamp] = true } else { returns[lamp] = true }
        VillageStyle.tick()
        speechGameProgress?.advance()
    }
}

// BEGIN VILLAGE_POWER_GEOMETRY
private enum VillagePowerGeometry {
    static func troughCatch(powered: Bool) -> CGFloat { 43 * (powered ? 2.1 : 1) }
    static func currentScale(powered: Bool) -> CGFloat { powered ? 0.18 : 1 }
    static func pourCatch(powered: Bool) -> CGFloat { 75 * (powered ? 1.25 : 1) }
    static func stirInner(powered: Bool) -> CGFloat { 24 / (powered ? 1.45 : 1) }
    static func bunCatch(powered: Bool) -> CGFloat { 46 * (powered ? 1.30 : 1) }
    static func craneCatch(powered: Bool) -> CGFloat { 42 * (powered ? 1.6 : 1) }
    static func craneAngle(young: Bool, powered: Bool) -> Double {
        (young ? 18 : 11) + (powered ? 10 : 0)
    }
    static func sway(previous: Double, travel: CGFloat, powered: Bool) -> Double {
        let motion = previous * (powered ? 0.27 : 0.65) + Double(travel) * (powered ? 0.13 : 0.31)
        return min(22, max(-22, motion))
    }
    static func cartClearance(powered: Bool) -> CGFloat { 46 * (powered ? 1.22 : 1) }
    static func socketCatch(powered: Bool) -> CGFloat { 34 * (powered ? 1.4 : 1) }
    static func heatBand(young: Bool, powered: Bool) -> ClosedRange<Double> {
        let half = (young ? 0.105 : 0.065) + (powered ? 0.08 : 0)
        return (0.56 - half)...(0.56 + half)
    }
}
// END VILLAGE_POWER_GEOMETRY

private enum VillageGeometry {
    static func trayCenter(_ index: Int, count: Int, size: CGSize, length: CGFloat) -> CGPoint {
        let rowGap = min(size.height * 0.23, max(48, length + 10))
        let bottom = min(size.height * 0.90, size.height - max(24, length * 0.55 + 5))
        let y = count <= 4 ? size.height * 0.76 : bottom - (index < 4 ? rowGap : 0)
        return CGPoint(x: size.width * (0.16 + CGFloat(index % 4) * 0.225), y: y)
    }

    static func parcelCenter(boat: CGPoint, size: CGSize) -> CGPoint {
        // Keep the entire 58-point parcel within the rounded board even at
        // the outside dock. Dragging and scoring use this same origin.
        CGPoint(x: min(size.width - 32, max(32, boat.x + 25)),
                y: min(size.height - 32, max(32, boat.y - 38)))
    }

    static func socketMatches(_ end: CGPoint, target: CGPoint, role: Int, radius: CGFloat) -> Bool {
        let other = CGPoint(x: target.x + (role == 0 ? 46 : -46), y: target.y)
        return distance(end, target) < min(radius, distance(end, other))
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
    static func point(onCurveFrom a: CGPoint, through b: CGPoint, to c: CGPoint, fraction: CGFloat) -> CGPoint {
        let rest = 1 - fraction
        return CGPoint(x: rest * rest * a.x + 2 * rest * fraction * b.x + fraction * fraction * c.x,
                       y: rest * rest * a.y + 2 * rest * fraction * b.y + fraction * fraction * c.y)
    }
    static func angleDifference(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        var difference = a - b
        while difference > .pi { difference -= 2 * .pi }
        while difference < -.pi { difference += 2 * .pi }
        return difference
    }

    /// The route and the boat share the same clearance around the reeds. A
    /// rectangular obstacle needs at most two corners. Pick the shortest
    /// reachable path and recalculate when the child changes direction.
    static func pilotRoute(from start: CGPoint, to goal: CGPoint, reeds: CGRect) -> [CGPoint] {
        let obstacle = reeds.insetBy(dx: -18, dy: -18)
        guard crosses(start, goal, rect: obstacle) else { return [start, goal] }
        let box = obstacle.insetBy(dx: -5, dy: -5)
        let corners = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                       CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)]
        var shortest: [CGPoint] = []
        var best = CGFloat.infinity
        for a in corners where !crosses(start, a, rect: obstacle) {
            for b in corners where !crosses(b, goal, rect: obstacle) && !crosses(a, b, rect: obstacle) {
                let length = distance(start, a) + distance(a, b) + distance(b, goal)
                if length < best {
                    shortest = a == b ? [start, a, goal] : [start, a, b, goal]
                    best = length
                }
            }
        }
        return shortest
    }

    /// Clip the finger movement against the reed rectangle, including fast drags
    /// that cross the obstacle between two delivered touch positions.
    static func crosses(_ a: CGPoint, _ b: CGPoint, rect: CGRect) -> Bool {
        var lower: CGFloat = 0, upper: CGFloat = 1
        let dx = b.x - a.x, dy = b.y - a.y
        for (p, q) in [(-dx, a.x - rect.minX), (dx, rect.maxX - a.x), (-dy, a.y - rect.minY), (dy, rect.maxY - a.y)] {
            if p == 0 { if q < 0 { return false }; continue }
            let ratio = q / p
            if p < 0 { lower = max(lower, ratio) } else { upper = min(upper, ratio) }
            if lower > upper { return false }
        }
        return true
    }
}
