import Combine
import SwiftUI
import UIKit

enum MakerGame {
    case robot, castle, pizza

    fileprivate var title: String {
        switch self {
        case .robot: return "Robot Builder"
        case .castle: return "Castle Builder"
        case .pizza: return "Pizza Chef"
        }
    }

    fileprivate var hint: String {
        switch self {
        case .robot: return "Turn the tiles. Bring your robot to life."
        case .castle: return "Move the crane. Build a little castle."
        case .pizza: return "Roll, spread, sprinkle… delicious!"
        }
    }

    fileprivate var id: String {
        switch self {
        case .robot: return "robot"
        case .castle: return "castle"
        case .pizza: return "pizza"
        }
    }

    fileprivate var pictures: [String] {
        let pieces: [String]
        switch self {
        case .robot: pieces = NativeRobotCircuit.parts + ["workshop"]
        case .castle: pieces = ["beach", "wall-left", "wall-right", "tower-left", "tower-right", "gate", "keep", "roof"]
        case .pizza: pieces = ["kitchen", "base", "rollingpin", "spoon", "cheese", "pepperoni", "mushroom", "pepper", "oven", "cutter"]
        }
        return pieces.map { "\(id)-\($0)-v1" }
    }
}

private struct MakerPictures: EnvironmentKey {
    static let defaultValue: [String: UIImage] = [:]
}

private extension EnvironmentValues {
    var makerPictures: [String: UIImage] {
        get { self[MakerPictures.self] }
        set { self[MakerPictures.self] = newValue }
    }
}

/// The maker boards report completed moves to the parent round.
struct MakerGamesView: View {
    let game: MakerGame
    let onRoundFinished: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.guidedReplay) private var guidedReplay
    @State private var roundID = UUID()
    @State private var finished = false
    @State private var circuits = 0
    @State private var previousRobotRoute: [Int] = []
    @State private var sillyWord: String?
    @State private var robotCoat = RobotCoat.blue
    @State private var makerArt: [String: UIImage] = [:]

    var body: some View {
        GeometryReader { geometry in
            Group {
                if typeSize.isAccessibilitySize || geometry.size.height < 500 || (typeSize > .large && geometry.size.height < 645) {
                    ScrollView { content(height: max(430, geometry.size.height - 170)) }
                } else if geometry.size.height < 650 {
                    content(height: nil, compact: true)
                } else {
                    // Let the board take the space left by the title and the robot's paint row.
                    content(height: nil)
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background {
            MakerPalette.paper.overlay {
                let name = game == .robot ? "robot-workshop-v1" : game == .castle ? "castle-beach-v1" : "pizza-kitchen-v1"
                if let backdrop = makerArt[name] {
                    Image(uiImage: backdrop).resizable().scaledToFill()
                        .blur(radius: game == .robot ? 1 : 7).opacity(game == .robot ? 1 : 0.78)
                }
            }.clipped().ignoresSafeArea()
        }
        .foregroundStyle(MakerPalette.ink)
        .preferredColorScheme(.light)
        .overlay { if finished { finishCard } }
        .environment(\.makerPictures, makerArt)
        .task(id: game.id) {
            // Keep the parts loaded across circuits, steps and replays.
            var pictures: [String: UIImage] = [:]
            for name in game.pictures {
                guard !Task.isCancelled else { return }
                pictures[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(name).webp")
            }
            if !Task.isCancelled { makerArt = pictures }
        }
    }

    private var closeControl: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.body.weight(.bold))
                .frame(width: 46, height: 46)
                .background(.white, in: Circle())
        }
        .accessibilityLabel("Back to games")
        .accessibilityIdentifier("maker-close")
    }

    private func heading(compact: Bool) -> some View {
        VStack(spacing: 4) {
            Text(game.title)
                .font(.system(compact ? .title2 : .largeTitle, design: .rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("maker-\(game.id)")
            Text(game.hint)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MakerPalette.muted)
                .multilineTextAlignment(.center)
        }
    }

    private func content(height: CGFloat?, compact: Bool = false) -> some View {
        VStack(spacing: compact ? 5 : 9) {
            HStack(spacing: 7) {
                closeControl
                heading(compact: true)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7).padding(.horizontal, 6)
                    .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 19))
            }
            if game == .robot && circuits == 0 {
                HStack(spacing: 10) {
                    ForEach(RobotCoat.allCases) { coat in
                        Button { robotCoat = coat } label: {
                            Circle().fill(coat.color)
                                .overlay(Circle().strokeBorder(MakerPalette.ink.opacity(robotCoat == coat ? 1 : 0.18), lineWidth: 3))
                                .frame(width: 33, height: 33)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(coat.title + " paint")
                        .accessibilityAddTraits(robotCoat == coat ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 8).background(.white.opacity(0.94), in: Capsule())
                .accessibilityLabel("Paint your robot")
            }
            Group {
                switch game {
                case .robot:
                    RobotCircuitRound(part: min(circuits, 7), count: speechGameProgress?.count ?? 8,
                                      little: speechGameProgress?.isSimple == true, previousRoute: previousRobotRoute,
                                      coat: $robotCoat, onComplete: finishCircuit)
                        .id(circuits)
                case .castle: CastleCraneRound(onComplete: complete)
                case .pizza: PizzaKitchenRound(sillyWord: $sillyWord, onComplete: complete)
                }
            }
            .id(roundID)
            .frame(height: height)
            .disabled(finished)
            .accessibilityHidden(finished)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var finishCard: some View {
        ZStack {
            Color.black.opacity(0.24).ignoresSafeArea().accessibilityHidden(true)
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
                if game == .robot {
                    RobotAssembly(assembled: 8, coat: robotCoat).frame(width: 127, height: 160)
                } else if game == .pizza, let sillyWord {
                    DiscoveryWordPicture(word: sillyWord, emoji: "", size: 112)
                } else {
                    Image(systemName: game == .pizza ? "flame.fill" : "star.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(MakerPalette.orange)
                        .accessibilityHidden(true)
                }
                Text(sillyWord.map { "aeiou".contains($0.prefix(1)) ? "An \($0) pizza!" : "A \($0) pizza!" }
                    ?? (game == .pizza ? "Pizza’s ready!" : "Look what you made!"))
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                Text("\(game.title) round finished.")
                    .foregroundStyle(MakerPalette.muted)
                    .multilineTextAlignment(.center)
                MakerAction("Make another", icon: "arrow.clockwise") {
                    if let guidedReplay { guidedReplay() }
                    else { roundID = UUID(); circuits = 0; finished = false; sillyWord = nil }
                }
                .accessibilityIdentifier("maker-replay")
                Button("Back to games") { dismiss() }
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("maker-finish-close")
            }
            .padding(28)
            .frame(maxWidth: 370)
            .background(.white, in: RoundedRectangle(cornerRadius: 30))
            .padding(24)
            .accessibilityAddTraits(.isModal)
    }

    private func complete() {
        guard !finished else { return }
        finished = true
        onRoundFinished()
    }

    private func finishCircuit(_ route: [Int]) {
        guard !finished, speechGameProgress?.isMoveActive != false else { return }
        previousRobotRoute = route
        circuits += 1
        speechGameProgress?.advance()
        if circuits == (speechGameProgress?.count ?? 8) { complete() }
    }
}

private enum RobotCoat: String, CaseIterable, Identifiable {
    case blue, purple, pink, green
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var hue: Double {
        switch self { case .blue: return 0; case .purple: return 60; case .pink: return 140; case .green: return 300 }
    }
    var color: Color {
        switch self { case .blue: return .cyan; case .purple: return .purple; case .pink: return .pink; case .green: return .green }
    }
}

// These are small assists for the already-earned move. The larger timed
// powers still require the separate optional help turn.
private extension EnvironmentValues {
    var makerVoice: MakerVoice {
        MakerVoice(active: scenePhase == .active && speechGameProgress?.hasVoicePower == true)
    }
}

private struct MakerVoice {
    let active: Bool

    func nextWire(_ puzzle: NativeRobotCircuit) -> Int? {
        guard active, !puzzle.connected, !puzzle.solved else { return nil }
        return puzzle.route.first { puzzle.tiles[$0].mask != puzzle.tiles[$0].correctMask }
    }

    func dropTolerance(_ tolerance: Double) -> Double { tolerance + (active ? 0.02 : 0) }
    var rolling: CGFloat { active ? 1.25 : 1 }
    var brushSquared: CGFloat { active ? 1.21 : 1 }
    func bakeTick(_ base: UInt64) -> UInt64 { active ? base * 4 / 5 : base }
    func cutAlignment(_ base: Double) -> Double { active ? max(0, base - 0.012) : base }
}

private struct RobotCircuitRound: View {
    @Environment(\.makerVoice) private var voice
    let part: Int
    @Binding var coat: RobotCoat
    let onComplete: ([Int]) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.scenePhase) private var scenePhase
    @State private var circuit: NativeRobotCircuit
    @State private var lastTick: TimeInterval?
    @State private var chime = NativeMotorChime()
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    init(part: Int, count: Int, little: Bool, previousRoute: [Int], coat: Binding<RobotCoat>,
         onComplete: @escaping ([Int]) -> Void) {
        self.part = part; self._coat = coat; self.onComplete = onComplete
        _circuit = State(initialValue: .init(part: part, count: count, little: little, previousRoute: previousRoute))
    }

    private var inPlay: Bool { scenePhase == .active && speechGameProgress?.isMoveActive != false }

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Power the \(NativeRobotCircuit.partNames[part])").font(.headline)
                    Text(circuit.message)
                        .font(.subheadline.weight(.medium)).foregroundStyle(MakerPalette.muted)
                        .accessibilityIdentifier("robot-banner")
                }
                Spacer()
                RobotAssembly(assembled: part + (circuit.solved ? 1 : 0), coat: coat)
                    .frame(width: 108, height: 118)
            }
            .padding(.leading, 14).background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 20))
            GeometryReader { geometry in
                let edge = min(geometry.size.width - 52, geometry.size.height)
                let side = max(65, edge)
                let cell = (side - 12) / 3
                ZStack {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 6), count: 3), spacing: 6) {
                        ForEach(circuit.tiles.indices, id: \.self) { index in tile(index, size: cell) }
                    }
                    .frame(width: side, height: side)
                    .background(MakerPalette.ink.opacity(0.90), in: RoundedRectangle(cornerRadius: 15))
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 3)
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                    Image(systemName: "battery.100")
                        .foregroundStyle(MakerPalette.teal)
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 26, height: 28).background(.white, in: Capsule())
                        .position(x: (geometry.size.width - side) / 2 - 13,
                                  y: (geometry.size.height - side) / 2 + CGFloat(circuit.sourceRow) * (cell + 6) + cell / 2)
                        .accessibilityLabel("Battery, row \(circuit.sourceRow + 1)")
                    Image(systemName: circuit.connected ? "lightbulb.fill" : "lightbulb")
                        .foregroundStyle(circuit.connected ? Color.yellow : MakerPalette.ink)
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 26, height: 28).background(.white, in: Capsule())
                        .position(x: (geometry.size.width + side) / 2 + 13,
                                  y: (geometry.size.height - side) / 2 + CGFloat(circuit.socketRow) * (cell + 6) + cell / 2)
                        .accessibilityLabel("Bulb, row \(circuit.socketRow + 1)")
                }
            }
            HStack(spacing: 8) {
                Button("Test power") {
                    if inPlay && circuit.testPower(part: part) {
                        chime.playCorrect(volume: speechGameProgress?.effectsVolume)
                    }
                }
                .buttonStyle(.borderedProminent).tint(MakerPalette.teal)
                .frame(minHeight: 48)
                .disabled(!inPlay || circuit.solved)
                .accessibilityIdentifier("robot-test")
                if let requestHelp = speechGameProgress?.requestHelp {
                    Button("Blueprint") {
                        _ = requestHelp { earned in if earned { circuit.showBlueprint() } }
                    }
                    .frame(minHeight: 48)
                    .disabled(!inPlay || circuit.solved)
                    .padding(.horizontal, 12).background(.white, in: Capsule())
                    .accessibilityIdentifier("robot-help")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .onReceive(timer) { _ in
            let now = ProcessInfo.processInfo.systemUptime
            let elapsed = lastTick.map { now - $0 } ?? 0
            lastTick = inPlay ? now : nil
            if circuit.step(seconds: elapsed, active: inPlay) { onComplete(circuit.route) }
        }
        .onChange(of: inPlay) { if !$0 { lastTick = nil; chime.stop() } }
        .onDisappear { chime.stop() }
    }

    private func tile(_ index: Int, size: CGFloat) -> some View {
        let tile = circuit.tiles[index]
        let hasPower = circuit.powered.contains(index)
        let spark = voice.nextWire(circuit) == index
        return Button {
            if inPlay { circuit.turn(index) }
        } label: {
            ZStack {
                if circuit.showsGuide && tile.inRoute {
                    CircuitPipe(mask: tile.correctMask)
                        .stroke(MakerPalette.teal.opacity(0.28), style: StrokeStyle(lineWidth: 15, lineCap: .round, dash: [4, 4]))
                }
                ZStack {
                    CircuitPipe(mask: tile.wire)
                        .stroke(MakerPalette.ink, style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
                    CircuitPipe(mask: tile.wire)
                        .stroke(hasPower ? Color.mint : Color.orange,
                                style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                    if tile.wire != 0 {
                        Circle().fill(hasPower ? .white : .yellow)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(MakerPalette.ink, lineWidth: 2))
                    }
                }
                    .rotationEffect(.degrees(Double(tile.rotation) * 90))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: tile.rotation)
            }
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [.white, hasPower ? MakerPalette.mint : Color(red: 0.74, green: 0.85, blue: 0.89)],
                                       startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(
                spark || circuit.hint == index ? Color.yellow : MakerPalette.teal.opacity(0.18),
                lineWidth: spark || circuit.hint == index ? 4 : 1.5))
            .overlay(alignment: .topTrailing) {
                if spark {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: min(16, size * 0.24), weight: .bold))
                        .foregroundStyle(MakerPalette.ink)
                        .frame(width: min(26, size * 0.4), height: min(26, size * 0.4))
                        .background(.yellow, in: Circle())
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!inPlay || circuit.solved)
        .accessibilityLabel("Circuit tile \(index + 1), row \(index / 3 + 1), column \(index % 3 + 1)")
        .accessibilityValue(armDescription(tile.mask) + (hasPower ? ". Power is here." : ""))
        .accessibilityHint(spark ? "Turn this wire next. Tap to turn clockwise." : "Tap to turn clockwise")
        .accessibilityIdentifier("robot-tile-\(index)")
    }

    private func armDescription(_ value: Int) -> String {
        [(1, "top"), (2, "right"), (4, "bottom"), (8, "left")]
            .filter { value & $0.0 != 0 }.map(\.1).joined(separator: " and ")
    }
}

private struct RobotAssembly: View {
    let assembled: Int
    let coat: RobotCoat
    @Environment(\.makerPictures) private var pictures
    private let centers: [(x: CGFloat, y: CGFloat, scale: CGFloat)] = [
        (0.37, 0.82, 0.24), (0.63, 0.82, 0.24), (0.50, 0.57, 0.53),
        (0.18, 0.59, 0.28), (0.82, 0.59, 0.28), (0.50, 0.31, 0.59),
        (0.50, 0.11, 0.14), (0.50, 0.62, 0.17)
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Circle().fill(coat.color.opacity(0.15))
                if pictures["robot-head-v1"] == nil {
                    Image(systemName: "cpu.fill").font(.title).foregroundStyle(coat.color)
                }
                // Preview the entire toy. The active part gets a gold halo,
                // and each earned part keeps its paint for the rest of the build.
                ForEach(NativeRobotCircuit.parts.indices, id: \.self) { index in
                    let center = centers[index]
                    let part = NativeRobotCircuit.parts[index]
                    if let picture = pictures["robot-\(part)-v1"] {
                        Image(uiImage: picture).resizable().scaledToFit()
                            .hueRotation(.degrees(coat.hue))
                            .saturation(index > assembled ? 0.67 : 1)
                            .opacity(index > assembled ? 0.80 : 1)
                            .frame(width: center.scale * geo.size.width)
                            .shadow(color: index == assembled ? .yellow : .clear, radius: 4)
                            .position(x: center.x * geo.size.width, y: center.y * geo.size.height)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(assembled == 8 ? "Your complete \(coat.title.lowercased()) toy robot" : "Robot with \(assembled) parts assembled")
    }
}

private struct CircuitPipe: Shape {
    let mask: Int
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let ends = [(1, CGPoint(x: rect.midX, y: rect.minY)), (2, CGPoint(x: rect.maxX, y: rect.midY)),
                    (4, CGPoint(x: rect.midX, y: rect.maxY)), (8, CGPoint(x: rect.minX, y: rect.midY))]
        for (arm, end) in ends where mask & arm != 0 { path.move(to: center); path.addLine(to: end) }
        return path
    }
}

private struct CastleCraneRound: View {
    @Environment(\.makerVoice) private var voice
    let onComplete: () -> Void
    @Environment(\.makerPictures) private var pictures
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var craneX = 0.5
    @GestureState private var craneDragging = false
    @State private var craneSliding = false
    @State private var pieceY = 0.21
    @State private var placed = 0
    @State private var dropping = false
    @State private var steadySeconds = 0.0
    private var steadyTicking: Bool { steadySeconds > 0 && scenePhase == .active && speechGameProgress?.isHelpActive != true }
    @State private var lands = false
    @State private var misses = 0
    @State private var message = "Move the block over the outline."
    private var slots: [CGPoint] {
        let preview: [CGPoint] = [.init(x: 0.24, y: 0.80), .init(x: 0.50, y: 0.80), .init(x: 0.76, y: 0.80),
                                  .init(x: 0.24, y: 0.63), .init(x: 0.76, y: 0.63), .init(x: 0.50, y: 0.46)]
        guard let speechGameProgress else { return preview }
        // The eight-piece castle needs a central support and two separate towers.
        var slots = preview
        if speechGameProgress.count == 8 {
            slots[5].y = 0.63
            slots += [.init(x: 0.24, y: 0.46), .init(x: 0.76, y: 0.46)]
        }
        return Array(slots.prefix(speechGameProgress.count))
    }
    private let colors = [Color(red: 0.89, green: 0.60, blue: 0.46), Color(red: 0.94, green: 0.75, blue: 0.48),
                          Color(red: 0.78, green: 0.66, blue: 0.86)]

    var body: some View {
        VStack(spacing: 7) {
            MakerProgress(value: placed, total: slots.count, label: "castle pieces")
                .accessibilityIdentifier("castle-progress")
            GeometryReader { geometry in
                ZStack {
                    if let beach = pictures["castle-beach-v1"] {
                        Image(uiImage: beach).resizable()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .allowsHitTesting(false)
                    } else {
                        LinearGradient(colors: [.cyan.opacity(0.2), MakerPalette.cheese], startPoint: .top, endPoint: .bottom)
                    }
                    crane(in: geometry.size)
                    if voice.active && !dropping && placed < slots.count {
                        landingBeam(in: geometry.size, target: slots[placed])
                    }
                    ForEach(0..<min(placed, slots.count), id: \.self) { index in
                        castleBlock(index)
                            .frame(width: geometry.size.width * blockWidth(index), height: geometry.size.height * 0.16)
                            // Let the transparent edges lap the brickwork below.
                            .scaleEffect(x: 1.14, y: 1.22, anchor: .top)
                            .position(x: slots[index].x * geometry.size.width, y: slots[index].y * geometry.size.height)
                    }
                    if placed < slots.count {
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(MakerPalette.teal.opacity(0.7), style: StrokeStyle(lineWidth: 2.5, dash: [6, 5]))
                            .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 9))
                            .frame(width: geometry.size.width * blockWidth(placed), height: geometry.size.height * 0.16)
                            .position(x: slots[placed].x * geometry.size.width, y: slots[placed].y * geometry.size.height)
                        castleBlock(placed)
                            .frame(width: geometry.size.width * blockWidth(placed), height: geometry.size.height * 0.16)
                            .position(x: craneX * geometry.size.width, y: pieceY * geometry.size.height)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 25))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).updating($craneDragging) { _, active, _ in active = true }.onChanged { value in
                    guard !dropping else { return }
                    craneX = min(0.86, max(0.14, value.location.x / geometry.size.width))
                })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Castle building site")
                .accessibilityHint("Move the crane with the slider, then drop the block")
                .accessibilityIdentifier("castle-site")
            }
            Text(!dropping && aligned ? "Lined up! Drop the block." : message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MakerPalette.muted)
                .multilineTextAlignment(.center)
                .frame(minHeight: 35).padding(.horizontal, 12)
                .background(.white.opacity(0.95), in: Capsule())
            Slider(value: $craneX, in: 0.14...0.86, onEditingChanged: { craneSliding = $0 })
                .tint(MakerPalette.teal)
                .disabled(dropping)
                .padding(.horizontal, 12).padding(.vertical, 3).background(.white.opacity(0.94), in: Capsule())
                .accessibilityLabel("Crane position")
                .accessibilityValue(craneDescription)
                .accessibilityIdentifier("castle-crane")
            MakerAction("Drop the block", icon: "arrow.down") { drop() }
                .disabled(dropping || placed >= slots.count)
                .opacity(dropping ? 0.6 : 1)
                .accessibilityIdentifier("castle-drop")
            if let request = speechGameProgress?.requestHelp {
                Button("Steady rope") {
                    guard !dropping, !craneDragging, !craneSliding else { return }
                    _ = request { earned in
                        if earned { steadySeconds = 10; message = "Steady rope. Line up the block." }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .disabled(dropping || craneDragging || craneSliding || placed >= slots.count)
                .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 17))
                .accessibilityLabel("Extra help: say your word for a steady rope")
                .accessibilityIdentifier("castle-help")
            }
        }
        .accessibilityElement(children: .contain)
        .task(id: steadyTicking) {
            guard steadyTicking else { return }
            while steadySeconds > 0 {
                do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return }
                guard !Task.isCancelled, steadyTicking else { return }
                steadySeconds = max(0, steadySeconds - 0.1)
            }
        }
        .task(id: dropping) {
            guard dropping else { return }
            do { try await Task.sleep(nanoseconds: 620_000_000) } catch { return }
            guard !Task.isCancelled, scenePhase == .active else { return }
            if lands {
                placed += 1
                misses = 0
                steadySeconds = 0
                message = "Nice fit! Here comes another."
                speechGameProgress?.advance()
            } else {
                misses += 1
                message = craneX < slots[placed].x ? "A little to the right." : "A little to the left."
            }
            pieceY = 0.21
            dropping = false
            if placed == slots.count { onComplete() }
        }
        .onChange(of: scenePhase) { state in
            if state != .active && dropping { dropping = false; pieceY = 0.21 }
        }
    }

    private var tolerance: Double {
        let guidance = misses >= 2 ? 2.8 : misses == 1 ? 1.6 : 1
        return voice.dropTolerance(0.095 * max(guidance, steadySeconds > 0 ? 2.2 : 1))
    }

    private var aligned: Bool {
        placed < slots.count && abs(craneX - slots[placed].x) <= tolerance
    }

    private func landingBeam(in size: CGSize, target: CGPoint) -> some View {
        let sourceX = craneX * size.width
        let endX = aligned ? target.x * size.width : sourceX
        let start = pieceY * size.height
        let end = target.y * size.height
        let tint = aligned ? MakerPalette.teal : MakerPalette.ink
        let line = Path { p in
            p.move(to: CGPoint(x: sourceX, y: start))
            p.addLine(to: CGPoint(x: endX, y: end))
        }
        return ZStack {
            line.stroke(.white.opacity(0.8), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            line.stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: aligned ? [] : [4, 6]))
            Image(systemName: aligned ? "checkmark" : craneX < target.x ? "arrow.right" : "arrow.left")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(.white).frame(width: 28, height: 28)
                .background(tint, in: Circle()).overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .position(x: (sourceX + endX) / 2, y: (start + end) / 2)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private var craneDescription: String {
        guard placed < slots.count else { return "Castle complete" }
        if voice.active && aligned { return "Lined up for the drop" }
        return "\(Int((craneX * 100).rounded())) percent from the left. Aim for \(Int((slots[placed].x * 100).rounded())) percent."
    }

    private func drop() {
        guard !dropping, placed < slots.count, scenePhase == .active,
              speechGameProgress?.isMoveActive != false else { return }
        lands = aligned
        if lands { craneX = slots[placed].x }
        dropping = true
        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.55)) {
            pieceY = lands ? slots[placed].y : 1.15
        }
    }

    private func crane(in size: CGSize) -> some View {
        let x = craneX * size.width
        let rail = Path { path in
            path.move(to: CGPoint(x: 14, y: size.height))
            path.addLine(to: CGPoint(x: 14, y: 15))
            path.addLine(to: CGPoint(x: size.width - 16, y: 15))
        }
        return ZStack {
            rail.stroke(MakerPalette.ink, style: StrokeStyle(lineWidth: 16, lineCap: .round, lineJoin: .round))
            rail.stroke(Color.orange, style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
            rail.stroke(Color.yellow, style: StrokeStyle(lineWidth: 9, dash: [8, 6]))
            Path { rope in
                rope.move(to: CGPoint(x: x, y: 15))
                rope.addLine(to: CGPoint(x: x, y: max(15, pieceY * size.height)))
            }.stroke(MakerPalette.ink, lineWidth: 4)
            Capsule().fill(MakerPalette.ink)
                .frame(width: 44, height: 25)
                .overlay {
                    HStack(spacing: 7) {
                        ForEach(0..<2, id: \.self) { _ in
                            Circle().fill(.yellow).frame(width: 14, height: 14)
                                .overlay(Circle().fill(MakerPalette.ink).frame(width: 6, height: 6))
                        }
                    }
                }.position(x: x, y: 15)
        }.allowsHitTesting(false)
    }

    @ViewBuilder private func castleBlock(_ index: Int) -> some View {
        let pieces = ["wall-left", "gate", "wall-right", "wall-left", "wall-right",
                      slots.count == 6 ? "roof" : "keep", "tower-left", "tower-right"]
        if let picture = pictures["castle-\(pieces[index])-v1"] {
            if index >= 6 {
                Image(uiImage: picture).resizable().scaledToFit()
                    .scaleEffect(x: 1.45, y: 1)
                    .shadow(color: .black.opacity(0.16), radius: 2, y: 2)
            } else {
                Image(uiImage: picture).resizable()
                    .shadow(color: .black.opacity(0.16), radius: 2, y: 2)
            }
        } else {
            fallbackBlock(index)
        }
    }

    private func fallbackBlock(_ index: Int) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(colors[index % colors.count].tileGradient)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.6), lineWidth: 2))
            .overlay {
                if index >= 3 {
                    if index == 5 {
                        Image(systemName: "flag.fill").font(.title3).foregroundStyle(MakerPalette.ink.opacity(0.6))
                    } else {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(MakerPalette.ink.opacity(0.6))
                            .frame(width: 17, height: 25)
                    }
                } else {
                    Rectangle().fill(.white.opacity(0.35)).frame(height: 2)
                }
            }
    }

    private func blockWidth(_ index: Int) -> CGFloat {
        index == 5 && slots.count == 6 ? 0.55 : 0.235
    }
}

// The web kitchen's nine spots, normalized to a square. Each batch
// rotates and mirrors them together, so ingredients never overlap.
enum PizzaTray {
    static func spots(rotation: Double, flip: Double) -> [CGPoint] {
        let points: [(Double, Double)] = [
            (-0.42,-0.30), (0.4,-0.29), (0,0.43), (-0.42,0.29), (0.44,0.25),
            (0,-0.48), (-0.5,-0.02), (0.48,0.01), (0,-0.03)
        ]
        let c = cos(rotation), s = sin(rotation)
        return points.map { dx, y in
            let x = dx * flip
            return CGPoint(x: 0.5 + 0.5 * (x*c - y*s), y: 0.5 + 0.5 * (x*s + y*c))
        }
    }

    static func nearest(_ location: CGPoint, side: CGFloat, group: Int, spots: [CGPoint],
                        used: Set<Int>, misses: Int, powered: Bool = false) -> Int? {
        guard side > 0 else { return nil }
        let x = location.x / side, y = location.y / side
        let reach: CGFloat = max(powered ? 0.14 : 0.08, [0.08, 0.12, 0.18, 0.18][min(misses, 3)])
        let assist = misses >= 3 && hypot(x - 0.5, y - 0.5) <= 0.75
        var found: Int?
        var nearest = CGFloat.infinity
        for i in spots.indices where i / 3 == group && !used.contains(i) {
            let distance = hypot(spots[i].x - x, spots[i].y - y)
            if distance < nearest && (assist || distance <= reach) { nearest = distance; found = i }
        }
        return found
    }
}

private struct PizzaKitchenRound: View {
    @Binding var sillyWord: String?
    @Environment(\.discoveryTarget) private var target
    @GestureState private var ingredient: (index: Int, point: CGPoint)?
    @State private var toppingMisses = 0
    @Namespace private var workspace

    @Environment(\.makerVoice) private var voice
    @Environment(\.makerPictures) private var pictures
    private enum Step: Int {
        case roll, sauce, cheese, topFirst, topSecond, topThird, bake, cut

        var toppingGroup: Int? {
            switch self {
            case .topFirst: return 0
            case .topSecond: return 1
            case .topThird: return 2
            default: return nil
            }
        }

        var instruction: String {
            switch self {
            case .roll: return "Roll the dough"
            case .sauce: return "Spread the sauce"
            case .cheese: return "Sprinkle the cheese"
            case .topFirst, .topSecond, .topThird: return "Add toppings"
            case .bake: return "Watch the oven"
            case .cut: return "Slice your pizza"
            }
        }
    }

    private enum Topping: String, CaseIterable {
        case pepperoni = "Pepperoni", pepper = "Pepper rings", mushroom = "Mushrooms"

        var picture: String {
            switch self {
            case .pepperoni: return "pizza-pepperoni-v1"
            case .pepper: return "pizza-pepper-v1"
            case .mushroom: return "pizza-mushroom-v1"
            }
        }
    }

    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var step: Step = .roll
    @State private var rolled: CGFloat = 0
    @State private var previousPoint: CGPoint?
    @State private var sauce: Set<Int> = []
    @State private var cheese: Set<Int> = []
    @State private var toppings: [Int: Topping] = [:]
    @State private var emptyWells: Set<Int> = []
    @State private var order = Topping.allCases.shuffled()
    @State private var spots = PizzaTray.spots(rotation: .random(in: 0..<(2 * .pi)), flip: Bool.random() ? 1 : -1).shuffled()
    @State private var heat = 0
    @GestureState private var heating = false
    @GestureState private var draggingPizza = false
    @State private var chefSeconds = 0.0
    private var chefPowered: Bool { chefSeconds > 0 }
    private var chefTicking: Bool { chefPowered && scenePhase == .active && speechGameProgress?.isHelpActive != true }
    @State private var cuts: Set<Int> = []
    @State private var cutMisses = 0
    private let cells = 19

    private var pizzaCells: [Int] { (0..<(cells * cells)).filter(insidePizza) }
    private var brushGoal: Int { Int(Double(pizzaCells.count) * 0.68) }
    private var warming: Bool {
        step == .bake && heating && scenePhase == .active && speechGameProgress?.isMoveActive != false
    }

    private var tool: String {
        if let group = step.toppingGroup { return order[group].picture }
        switch step {
        case .roll: return "pizza-rollingpin-v1"
        case .sauce: return "pizza-spoon-v1"
        case .cheese: return "pizza-cheese-v1"
        case .bake: return "pizza-oven-v1"
        default: return "pizza-cutter-v1"
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Step \(step.rawValue + 1) of 8 · \(step.instruction)")
                .font(.subheadline.bold())
                .padding(.vertical, 6).padding(.horizontal, 11)
                .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityIdentifier("pizza-step")
            GeometryReader { geometry in
                let tray: CGFloat = step.toppingGroup == nil ? 0 : 66
                let height = max(1, geometry.size.height - tray)
                let edge = min(geometry.size.width, height) * 0.92
                let origin = CGPoint(x: (geometry.size.width - edge) / 2, y: (height - edge) / 2)
                ZStack {
                    RoundedRectangle(cornerRadius: 26)
                        .fill(step == .bake ? Color(red: 0.29, green: 0.24, blue: 0.23) : Color(red: 0.91, green: 0.81, blue: 0.64))
                        .overlay {
                            if let kitchen = pictures["pizza-kitchen-v1"], step != .bake {
                                Image(uiImage: kitchen).resizable().scaledToFill()
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 26))
                        .allowsHitTesting(false)
                    pizza(edge: edge)
                        .scaleEffect(step == .roll ? 0.43 + min(1, rolled / 1000) * 0.57 : (step == .bake ? 0.84 : 1))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
                        .offset(y: -tray / 2)
                    if let group = step.toppingGroup {
                        toppingTray(group, width: geometry.size.width, y: height + tray/2, origin: origin, edge: edge)
                    } else if let picture = pictures[tool] {
                        let rolling = step == .roll && rolled < 1000
                        Image(uiImage: picture).resizable().scaledToFit()
                            .frame(width: rolling ? edge * 0.66 : edge * 0.19)
                            .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
                            .overlay(alignment: .topTrailing) {
                                if voice.active {
                                    Image(systemName: "sparkles").font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(MakerPalette.ink)
                                        .frame(width: 28, height: 28)
                                        .background(.yellow, in: Circle())
                                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                                }
                            }
                            .position(rolling ? (previousPoint ?? CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2))
                                      : CGPoint(x: geometry.size.width - edge * 0.12, y: edge * 0.12))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 26))
                .coordinateSpace(name: workspace)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($draggingPizza) { _, held, _ in held = true }
                    .onChanged { drag in
                        let point = CGPoint(x: (drag.location.x - origin.x) / edge, y: (drag.location.y - origin.y) / edge)
                        brush(point, physical: drag.location, rollingGain: voice.rolling, spread: voice.brushSquared)
                    }
                    .onEnded { drag in
                        previousPoint = nil
                        if step == .cut { slice(drag, edge: edge, origin: origin) }
                    }, including: step.toppingGroup == nil ? .all : .subviews)
                .accessibilityElement(children: step.toppingGroup == nil ? .ignore : .contain)
                .accessibilityLabel(step.instruction)
                .accessibilityIdentifier("pizza-board")
            }
            controls
            if let request = speechGameProgress?.requestHelp {
                Button("Chef power") {
                    guard !draggingPizza, !heating, ingredient == nil else { return }
                    _ = request { earned in if earned { chefSeconds = 10 } }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .disabled(draggingPizza || heating || ingredient != nil)
                .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 17))
                .accessibilityLabel("Extra help: say your word for chef power")
                .accessibilityIdentifier("pizza-help")
                if chefPowered {
                    Text("Chef power").font(.subheadline.bold()).foregroundStyle(MakerPalette.teal)
                        .padding(6).background(.white, in: Capsule())
                        .accessibilityIdentifier("pizza-power")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .task(id: chefTicking) {
            guard chefTicking else { return }
            while chefSeconds > 0 {
                do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return }
                guard !Task.isCancelled, chefTicking else { return }
                chefSeconds = max(0, chefSeconds - 0.1)
            }
        }
        .task(id: warming) {
            guard warming else { return }
            while heat < 6 {
                do { try await Task.sleep(nanoseconds: voice.bakeTick(NativeChefPower.ovenTickNanoseconds(powered: chefPowered))) } catch { return }
                guard !Task.isCancelled, warming else { return }
                heat += 1
            }
        }
        .onChange(of: draggingPizza) { held in if !held { previousPoint = nil } }
        .onChange(of: scenePhase) { if $0 != .active { previousPoint = nil } }
        .onChange(of: speechGameProgress?.isMoveActive) { active in
            if active != true { previousPoint = nil }
            else if step == .topThird, let word = target?.word, DiscoveryWordPicture.hasIllustration(word) {
                sillyWord = word.lowercased()
            }
        }
        .onChange(of: step) { _ in
            toppingMisses = 0
            emptyWells.removeAll()
        }
    }

    private func toppingTray(_ group: Int, width: CGFloat, y: CGFloat, origin: CGPoint, edge: CGFloat) -> some View {
        let kind = order[group]
        let diameter = min(57, width * 0.22)
        return ZStack {
            Capsule().fill(Color.brown.opacity(0.4)).frame(width: width * 0.8, height: 62)
                .position(x: width * 0.5, y: y).allowsHitTesting(false)
            ForEach(0..<3, id: \.self) { index in
                let home = CGPoint(x: width * CGFloat(index + 1) / 4, y: y)
                let dragging = ingredient?.index == index
                Circle().fill(.white.opacity(emptyWells.contains(index) ? 0.20 : 0.90))
                    .frame(width: diameter, height: diameter)
                    .position(home).allowsHitTesting(false)
                if !emptyWells.contains(index) {
                    topping(kind)
                        .frame(width: diameter * 0.85, height: diameter * 0.85)
                        .scaleEffect(dragging ? 1.2 : 1)
                        .frame(width: diameter, height: diameter)
                        .contentShape(Circle())
                        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(workspace))
                            .updating($ingredient) { drag, state, _ in state = (index, drag.location) }
                            .onEnded { drag in
                                guard scenePhase == .active, speechGameProgress?.isMoveActive != false,
                                      step.toppingGroup == group else { return }
                                let at = CGPoint(x: drag.location.x - origin.x, y: drag.location.y - origin.y)
                                if let slot = PizzaTray.nearest(at, side: edge, group: group, spots: spots,
                                        used: Set(toppings.keys), misses: toppingMisses, powered: chefPowered || voice.active) {
                                    addIngredient(at: slot, group: group, from: index)
                                } else if hypot(drag.translation.width, drag.translation.height) > diameter / 2 {
                                    toppingMisses += 1
                                }
                            })
                        .position(dragging ? ingredient?.point ?? home : home)
                        .zIndex(dragging ? 2 : 1)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func pizza(edge: CGFloat) -> some View {
        ZStack {
            if let base = pictures["pizza-base-v1"] {
                Image(uiImage: base).resizable()
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                    .allowsHitTesting(false).accessibilityHidden(true)
            } else {
                Circle().fill(Color(red: 0.92, green: 0.67, blue: 0.35).tileGradient)
                Circle().fill(Color(red: 1, green: 0.89, blue: 0.63)).padding(edge * 0.055)
            }
            Canvas { context, size in
                let unit = size.width / CGFloat(cells)
                for cell in sauce {
                    let rect = CGRect(x: CGFloat(cell % cells) * unit - unit * 0.35, y: CGFloat(cell / cells) * unit - unit * 0.35,
                                      width: unit * 1.9, height: unit * 1.9)
                    context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.80, green: 0.24, blue: 0.16)))
                }
                let shreds = pictures["pizza-cheese-v1"].map { context.resolve(Image(uiImage: $0)) }
                for cell in cheese {
                    let x = CGFloat(cell % cells) * unit, y = CGFloat(cell / cells) * unit
                    if let shreds {
                        context.draw(shreds, in: CGRect(x: x - unit * 0.24, y: y - unit * 0.12,
                                                        width: unit * 1.48, height: unit * 1.24))
                    } else {
                        let rect = CGRect(x: x, y: y, width: unit * 0.75, height: unit * 0.22)
                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(MakerPalette.cheese))
                    }
                }
            }
            .clipShape(Circle().inset(by: edge * 0.08))
            .allowsHitTesting(false)

            ForEach(spots.indices, id: \.self) { index in
                let point = CGPoint(x: spots[index].x * edge, y: spots[index].y * edge)
                if let kind = toppings[index] {
                    topping(kind).frame(width: edge * 0.14, height: edge * 0.14)
                        .position(point).allowsHitTesting(false).accessibilityHidden(true)
                } else if let group = step.toppingGroup, index / 3 == group {
                    Button { addIngredient(at: index, group: group) } label: {
                        Circle().strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                            .background(MakerPalette.ink.opacity(0.32), in: Circle())
                            .shadow(color: .yellow.opacity(0.8), radius: 5)
                            .frame(width: max(44, edge * 0.14), height: max(44, edge * 0.14))
                            .overlay {
                                if voice.active || toppingMisses >= 2 {
                                    topping(order[group])
                                        .frame(width: edge * 0.11, height: edge * 0.11)
                                        .opacity(0.74).allowsHitTesting(false).accessibilityHidden(true)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(group == 2 ? sillyWord ?? order[group].rawValue.lowercased() : order[group].rawValue.lowercased()) at spot \(index % 3 + 1)")
                    .accessibilityIdentifier("pizza-top-\(index)")
                    .position(point)
                }
            }

            if step == .cut {
                ForEach(0..<4) { index in
                    let angle = Double(index) * .pi / 4
                    Path { path in
                        let x = cos(angle) * edge * 0.40, y = sin(angle) * edge * 0.40
                        path.move(to: CGPoint(x: edge / 2 - x, y: edge / 2 - y))
                        path.addLine(to: CGPoint(x: edge / 2 + x, y: edge / 2 + y))
                    }
                    .stroke(cuts.contains(index) ? MakerPalette.ink.opacity(0.8) : .white,
                            style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: cuts.contains(index) ? [] : [7, 6]))
                    .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(width: edge, height: edge)
    }

    @ViewBuilder private var controls: some View {
        switch step {
        case .roll:
            MakerProgress(value: Int(rolled / 10), total: 100, label: "dough rolled")
            MakerAction(rolled >= 1000 ? "Add the sauce" : "Roll a little more", icon: "hand.draw") {
                if rolled >= 1000 { advance(to: .sauce) }
                else { rolled = min(1000, rolled + 200 * voice.rolling * NativeChefPower.rollingGain(powered: chefPowered)) }
            }.accessibilityIdentifier("pizza-next")
        case .sauce:
            brushControls(covered: sauce.count, display: "sauce spread", label: "Move on to cheese", next: .cheese)
        case .cheese:
            brushControls(covered: cheese.count, display: "cheese sprinkled", label: "Start toppings", next: .topFirst)
        case .topFirst, .topSecond, .topThird:
            if let group = step.toppingGroup {
                let name = group == 2 ? sillyWord ?? order[group].rawValue.lowercased() : order[group].rawValue.lowercased()
                Text("Drag the \(name) to the glowing spots, or tap each spot.")
                    .font(.subheadline.bold()).multilineTextAlignment(.center)
                    .padding(.vertical, 6).padding(.horizontal, 12)
                    .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
            }
        case .bake:
            MakerProgress(value: heat, total: 6, label: "oven heat")
            if heat == 6 {
                MakerAction("Take out the pizza", icon: "checkmark") { advance(to: .cut) }
            } else {
                Text("Hold to bake")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                    .background(Color.yellow, in: RoundedRectangle(cornerRadius: 16))
                    .gesture(DragGesture(minimumDistance: 0).updating($heating) { _, held, _ in held = true })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { heat = min(6, heat + 1) }
                    .accessibilityIdentifier("pizza-bake")
            }
        case .cut:
            MakerProgress(value: cuts.count, total: 4, label: "lines cut")
            MakerAction("Cut next line", icon: "scissors") {
                if let line = (0..<4).first(where: { !cuts.contains($0) }) { cut(line) }
            }
        }
    }

    private func brushControls(covered: Int, display: String, label: String, next: Step) -> some View {
        VStack(spacing: 8) {
            MakerProgress(value: min(covered, brushGoal), total: brushGoal, label: display)
            MakerAction(covered >= brushGoal ? label : step.instruction, icon: "hand.draw") {
                if covered >= brushGoal { advance(to: next) }
                else if let nextCell = pizzaCells.first(where: { !(step == .sauce ? sauce : cheese).contains($0) }) {
                    brush(CGPoint(x: (CGFloat(nextCell % cells) + 0.5) / CGFloat(cells),
                                  y: (CGFloat(nextCell / cells) + 0.5) / CGFloat(cells)), physical: .zero, spread: voice.brushSquared)
                }
            }.accessibilityIdentifier("pizza-next")
        }
    }

    @ViewBuilder private func topping(_ kind: Topping) -> some View {
        if let sillyWord, kind == order[2] {
            GeometryReader { geometry in
                DiscoveryWordPicture(word: sillyWord, emoji: "", size: min(geometry.size.width, geometry.size.height))
            }
        } else if let picture = pictures[kind.picture] {
            Image(uiImage: picture).resizable().scaledToFit()
                .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
        } else {
            fallbackTopping(kind)
        }
    }

    @ViewBuilder private func fallbackTopping(_ kind: Topping) -> some View {
        switch kind {
        case .pepperoni:
            Circle().fill(Color(red: 0.83, green: 0.25, blue: 0.23))
                .overlay(Circle().strokeBorder(.orange.opacity(0.7), lineWidth: 3))
        case .pepper:
            Ellipse().strokeBorder(.green, lineWidth: 5).rotationEffect(.degrees(-35))
        case .mushroom:
            VStack(spacing: 0) {
                Capsule().fill(Color(red: 0.55, green: 0.36, blue: 0.20)).frame(height: 17)
                RoundedRectangle(cornerRadius: 3).fill(MakerPalette.cheese).frame(width: 11, height: 13)
            }
        }
    }

    private func insidePizza(_ cell: Int) -> Bool {
        let x = (CGFloat(cell % cells) + 0.5) / CGFloat(cells) - 0.5
        let y = (CGFloat(cell / cells) + 0.5) / CGFloat(cells) - 0.5
        return x * x + y * y < 0.16
    }

    private func brush(_ point: CGPoint, physical: CGPoint, rollingGain: CGFloat = 1, spread: CGFloat = 1) {
        if step == .roll {
            guard hypot(point.x - 0.5, point.y - 0.5) <= 0.47 else { previousPoint = nil; return }
            if let previousPoint {
                rolled = min(1000, rolled + min(45, hypot(physical.x - previousPoint.x, physical.y - previousPoint.y)) * rollingGain * NativeChefPower.rollingGain(powered: chefPowered))
            }
            previousPoint = physical
        } else if step == .sauce || step == .cheese {
            for cell in pizzaCells {
                let x = (CGFloat(cell % cells) + 0.5) / CGFloat(cells) - point.x
                let y = (CGFloat(cell / cells) + 0.5) / CGFloat(cells) - point.y
                guard x * x + y * y < spread * NativeChefPower.brushRadiusSquared(powered: chefPowered) else { continue }
                if step == .sauce { sauce.insert(cell) }
                else { cheese.insert(cell) }
            }
        }
    }

    private func addIngredient(at index: Int, group: Int, from source: Int? = nil) {
        guard let well = source ?? (0..<3).first(where: { !emptyWells.contains($0) }),
              !emptyWells.contains(well), toppings[index] == nil, step.toppingGroup == group,
              speechGameProgress?.isMoveActive != false else { return }
        emptyWells.insert(well)
        placeTopping(at: index, group: group)
    }

    private func placeTopping(at index: Int, group: Int) {
        guard speechGameProgress?.isMoveActive != false, step.toppingGroup == group, toppings[index] == nil else { return }
        toppings[index] = order[group]
        if ((group * 3)..<(group * 3 + 3)).allSatisfy({ toppings[$0] != nil }),
           let next = Step(rawValue: step.rawValue + 1) {
            advance(to: next)
        }
    }

    private func advance(to next: Step) {
        guard speechGameProgress?.isMoveActive != false, next.rawValue == step.rawValue + 1 else { return }
        chefSeconds = 0
        step = next
        speechGameProgress?.advance()
    }

    private func slice(_ drag: DragGesture.Value, edge: CGFloat, origin: CGPoint) {
        let dx = drag.translation.width, dy = drag.translation.height
        guard hypot(dx, dy) > edge * 0.26 else { return }
        let center = CGPoint(x: origin.x + edge / 2, y: origin.y + edge / 2)
        let middle = CGPoint(x: (drag.startLocation.x + drag.location.x) / 2, y: (drag.startLocation.y + drag.location.y) / 2)
        guard hypot(middle.x - center.x, middle.y - center.y) < edge * 0.43 else { return }
        let angle = atan2(dy, dx)
        let candidates = (0..<4).filter { !cuts.contains($0) }.map { (index: $0, alignment: abs(cos(angle - Double($0) * .pi / 4))) }
        guard let matched = candidates.max(by: { $0.alignment < $1.alignment }) else { return }
        let threshold = NativeChefPower.minimumCutAlignment(base: [0.98, 0.93, 0.84, 0][min(cutMisses, 3)], powered: chefPowered)
        if matched.alignment > voice.cutAlignment(threshold) { cut(matched.index) }
        else { cutMisses += 1 }
    }

    private func cut(_ index: Int) {
        guard step == .cut, cuts.insert(index).inserted else { return }
        if cuts.count == 4 {
            chefSeconds = 0
            speechGameProgress?.advance()
            onComplete()
        }
    }
}

private struct MakerProgress: View {
    let value: Int
    let total: Int
    let label: String
    var body: some View {
        HStack(spacing: 12) {
            Text("\(value) / \(total)").font(.system(.subheadline, design: .rounded).weight(.bold)).monospacedDigit()
            ProgressView(value: Double(value), total: Double(total)).tint(MakerPalette.teal)
        }
        .padding(.horizontal, 15).padding(.vertical, 11)
        .background(.white, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) of \(total) \(label)")
    }
}

private struct MakerAction: View {
    let title: String
    let icon: String
    let action: () -> Void
    init(_ title: String, icon: String, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(.body, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 10)
                .foregroundStyle(.white)
                .background(MakerPalette.teal, in: RoundedRectangle(cornerRadius: 17))
                .shadow(color: MakerPalette.ink.opacity(0.24), radius: 2, y: 3)
        }
        .buttonStyle(.plain)
    }
}

private enum MakerPalette {
    static let paper = Color(red: 1, green: 0.96, blue: 0.90)
    static let ink = Color(red: 0.153, green: 0.137, blue: 0.216)
    static let muted = Color(red: 0.40, green: 0.36, blue: 0.46)
    static let teal = Color(red: 0.067, green: 0.498, blue: 0.518)
    static let mint = Color(red: 0.85, green: 0.94, blue: 0.87)
    static let orange = Color(red: 0.95, green: 0.54, blue: 0.24)
    static let cheese = Color(red: 1, green: 0.88, blue: 0.52)
}
