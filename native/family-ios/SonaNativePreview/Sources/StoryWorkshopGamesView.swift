import AVFoundation
import Combine
import SwiftUI

enum StoryWorkshopGame: String {
    case trainline, kite, nestlift, concert, rooftops, observatory

    var title: String {
        switch self {
        case .trainline: return "Valley Train"
        case .kite: return "Patchwork Kite"
        case .nestlift: return "Nest Lift"
        case .concert: return "Pond Concert"
        case .rooftops: return "Seed Launcher"
        case .observatory: return "Star Machine"
        }
    }
}

private extension StoryWorkshopGame {
    var paintings: (scene: String, ending: String) {
        switch self {
        case .trainline: return ("day09-snowdrop-train-v1", "day09-trainline-ending-v1")
        case .kite: return ("day10-patchwork-kite-v1", "day10-kite-ending-v1")
        case .nestlift: return ("day11-sandstone-nestlift-v1", "day11-nestlift-ending-v1")
        case .concert: return ("day12-lily-pad-concert-v1", "day12-concert-ending-v1")
        case .rooftops: return ("day13-rooftop-seeds-v1", "day13-rooftops-ending-v1")
        case .observatory: return ("day14-moving-star-observatory-v1", "day14-observatory-ending-v1")
        }
    }
}

// Expand the interactive scene on taller phones. The controls keep their
// touch sizes and the board can still scroll if larger text needs space.
private struct WorkshopHeight: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}
private extension EnvironmentValues {
    var workshopExtraHeight: CGFloat {
        get { self[WorkshopHeight.self] }
        set { self[WorkshopHeight.self] = newValue }
    }
}

private struct WorkshopPainting: View {
    let name: String
    var landscape: Bool
    init(_ name: String, landscape: Bool = false) { self.name = name; self.landscape = landscape }
    var body: some View {
        Group {
            if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/daily/\(name).webp") {
                if landscape { Image(uiImage: image).resizable() }
                else { Image(uiImage: image).resizable().scaledToFit() }
            }
        }.accessibilityHidden(true)
    }
}

struct StoryWorkshopGamesView: View {
    let game: StoryWorkshopGame
    let onRoundFinished: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.guidedReplay) private var guidedReplay
    @State private var finished = false
    @State private var round = UUID()

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(game.title).font(.system(.title3, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center).padding(.horizontal, 52)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.body.bold()).frame(width: 46, height: 46)
                            .background(.white, in: Circle())
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 2)
                    }.accessibilityLabel("Back to adventures")
                    Spacer()
                }
            }
            .frame(minHeight: 62).padding(.horizontal, 12)
            .background(SonaPalette.paper)
            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 16) {
                        if finished {
                            WorkshopPainting(game.paintings.ending)
                                .clipShape(RoundedRectangle(cornerRadius: 24))
                                .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white, lineWidth: 4))
                                .shadow(color: .brown.opacity(0.32), radius: 8, y: 5)
                            Text("\(game.title) complete!")
                                .font(.system(.title, design: .rounded).weight(.heavy))
                            Button("Back to story") { dismiss() }.buttonStyle(WorkshopAction())
                            if speechGameProgress == nil || guidedReplay != nil {
                                Button("Play again") {
                                    if let guidedReplay { guidedReplay() }
                                    else { round = UUID(); finished = false }
                                }
                                    .buttonStyle(WorkshopAction(secondary: true))
                            }
                        } else {
                            board.id(round)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .frame(maxWidth: 530)
                    .frame(maxWidth: .infinity, minHeight: area.size.height)
                    .environment(\.workshopExtraHeight, min(140, max(-65, area.size.height - 540)))
                }
                .background {
                    if finished { SonaPalette.paper.ignoresSafeArea() }
                    else { WorkshopPainting(game.paintings.scene, landscape: true).ignoresSafeArea() }
                }
            }
        }
        .foregroundStyle(SonaPalette.ink)
    }

    @ViewBuilder private var board: some View {
        switch game {
        case .trainline: RailwayRound(turns: speechGameProgress?.count, onFinish: finish)
        case .kite: KiteRound(onFinish: finish)
        case .nestlift: NestLiftRound(onFinish: finish)
        case .concert: ConcertRound(onFinish: finish)
        case .rooftops: RooftopRound(onFinish: finish)
        case .observatory: ObservatoryRound(onFinish: finish)
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onRoundFinished()
    }
}

private struct RailwayRound: View {
    @Environment(\.workshopExtraHeight) private var extraHeight
    let onFinish: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.scenePhase) private var scene
    @State private var track: [Int]
    @State private var route = 0
    @State private var station = 0
    @State private var travel = 0.0
    @State private var driving = false
    @State private var boarded = false
    @State private var passengerDrag: CGPoint?
    @State private var trackDrag: (index: Int, distance: CGFloat)?
    @State private var previous: Date?
    @StateObject private var power = StoryMovePower()
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    private let destination = [1, 2, 0]
    private let names = ["Pond", "Sledding Hill", "Cottages"]
    private let passengers = ["Squirrel", "Badger", "Duck family"]
    private let portraits = ["squirrel-v1", "badger-v1", "ducks-v2"]
    private let platform = 0.75
    private var signal: Bool { speechGameProgress?.hasVoicePower == true }
    private var brakes: Bool { signal && route == destination[station] }
    private var atPlatform: Bool {
        abs(travel - platform) <= WorkshopPowerGeometry.trainBerth(young: speechGameProgress?.count == 5, powered: power.active)
    }

    init(turns: Int?, onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        let pattern = turns.map { Array(repeating: 1, count: max(1, $0 - 3)) } ?? [1, 0, 1, 1]
        _track = State(initialValue: pattern)
    }

    private var joined: Bool { !track.contains(1) }

    var body: some View {
        WorkshopCard(instruction) {
            valleySignal
            if !joined {
                HStack(spacing: 7) {
                ForEach(track.indices, id: \.self) { index in
                    Button {
                        turnTrack(index)
                    } label: {
                        RailSection()
                            .padding(7)
                            .rotationEffect(.degrees(railAngle(index)))
                            .frame(maxWidth: .infinity, minHeight: 55)
                            .background(track[index] == 0 ? SonaPalette.mint : SonaPalette.yellow,
                                        in: RoundedRectangle(cornerRadius: 13))
                            .overlay {
                                if signal && track[index] == 1 {
                                    Image(systemName: "rotate.right").font(.caption.bold())
                                        .foregroundStyle(.white).frame(width: 18, height: 18)
                                        .background(SonaPalette.teal, in: Circle())
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                        .padding(3)
                                }
                                if power.active && track[index] == 1 {
                                    RoundedRectangle(cornerRadius: 13).strokeBorder(SonaPalette.teal, lineWidth: 3)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(joined || (speechGameProgress != nil && track[index] == 0))
                    .simultaneousGesture(DragGesture(minimumDistance: 5).onChanged { touch in
                        guard track[index] == 1 else { return }
                        trackDrag = (index, abs(touch.translation.width))
                    }.onEnded { touch in
                        trackDrag = nil
                        let distance = abs(touch.translation.width)
                        let room = WorkshopPowerGeometry.railJoin(young: speechGameProgress?.count == 5, powered: power.active)
                        if distance >= 65 - room { turnTrack(index) }
                    })
                    .accessibilityLabel("Track \(index + 1), \(track[index] == 0 ? "joined" : "turned")")
                }
            }
            }
            if joined {
                Picker("Station signal", selection: $route) {
                    ForEach(names.indices, id: \.self) { Text(names[$0]).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(travel > 0)
                .background(.white.opacity(0.85), in: Capsule())
                Text("Hold to drive")
                    .font(.headline).foregroundStyle(SonaPalette.ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(SonaPalette.lavender, in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if boarded && route == destination[station] { driving = true } }
                        .onEnded { _ in stopDrive() })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { driveBy(0.10) }
                    .accessibilityHint("Drive the train toward the yellow platform.")
                    .accessibilityIdentifier("workshop-train-drive")
                    .disabled(!boarded || route != destination[station])
                Button("Stop at \(names[route])") {
                    unload()
                }
                .buttonStyle(WorkshopAction())
                .disabled(driving || !atPlatform || route != destination[station])
                if travel > platform && !atPlatform {
                    Button("Back up") { travel = max(0, travel - 0.12) }
                        .buttonStyle(.bordered)
                }
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: "Easy stops", id: "workshop-train-help",
                                        enabled: !driving && trackDrag == nil))
        .onReceive(timer) { now in
            guard driving && scene == .active && speechGameProgress?.isMoveActive != false else {
                previous = nil
                return
            }
            let dt = max(0, min(0.05, now.timeIntervalSince(previous ?? now)))
            previous = now
            driveBy(0.30 * dt)
        }
        .onChange(of: scene) { _ in stopDrive(); trackDrag = nil; passengerDrag = nil }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in stopDrive(); trackDrag = nil }
        .onDisappear(perform: stopDrive)
    }

    private var instruction: String {
        if !joined { return "Turn the tracks to join the rails" }
        if !boarded { return "Tap \(passengers[station]) to board the train" }
        if route != destination[station] { return "Set the signal for \(names[destination[station]])" }
        if atPlatform { return "Let go. Move \(passengers[station]) to the sign!" }
        return "Hold to drive to \(names[route])"
    }

    private func unload() {
        guard scene == .active, speechGameProgress?.isMoveActive != false, !driving, atPlatform,
              route == destination[station] else { return }
        speechGameProgress?.advance()
        if station == destination.count - 1 { onFinish() }
        else { station += 1; travel = 0; boarded = false }
    }

    // The platform and rail are sampled from the same route as the engine.
    private func rail(_ value: Double, route: Int, size: CGSize) -> CGPoint {
        let a = max(0, min(value / platform, 1))
        let b = max(0, (value - platform) / (1 - platform))
        let x = [0.79, 0.21, 0.72][route], y = [0.58, 0.32, 0.19][route]
        let path = a < 0.36 ? a / 0.36 : (a - 0.36) / 0.64
        let u = a < 0.36 ? 0.24 + 0.24 * path : 0.48 + (x - 0.48) * sin(path * .pi / 2)
        let v = a < 0.36 ? 0.83 - 0.16 * path * path : 0.67 + (y - 0.67) * path
        return CGPoint(x: size.width * u, y: size.height * (v - 0.10 * b))
    }

    private func passenger(_ i: Int) -> some View {
        WorkshopPainting("day09-passenger-\(portraits[i])")
            .frame(width: 53, height: 58)
            .shadow(color: .brown.opacity(0.3), radius: 3, y: 3)
    }

    private var valleySignal: some View {
        GeometryReader { geo in
            let size = geo.size
            let engine = rail(travel, route: route, size: size)
            let active = rail(platform, route: destination[station], size: size)
            ZStack {
                Canvas { c, _ in
                    for line in 0..<3 {
                        var path = Path()
                        path.addLines((0...80).map { rail(Double($0) / 80, route: line, size: size) })
                        c.stroke(path, with: .color(.brown.opacity(0.7)), style: StrokeStyle(lineWidth: 18, dash: [3, 7]))
                        c.stroke(path, with: .color(.gray), lineWidth: 12)
                        c.stroke(path, with: .color(joined && route == line ? SonaPalette.yellow : Color(red: 0.97, green: 0.91, blue: 0.78)), lineWidth: 8)
                    }
                }
                ForEach(destination.indices, id: \.self) { i in
                    let stop = rail(platform, route: destination[i], size: size)
                    let arrived = i < station
                    Image(systemName: ["snowflake", "house.fill", "drop.fill"][i])
                        .font(.title3.bold()).foregroundStyle(SonaPalette.teal)
                        .frame(width: 51, height: 42)
                        .background(i == station && joined ? SonaPalette.yellow : SonaPalette.paper, in: RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.brown, lineWidth: 3))
                        .position(stop)
                    if arrived { passenger(i).position(x: stop.x, y: stop.y - 33) }
                }
                Image("meadow-train").resizable().scaledToFit()
                    .frame(width: size.width * 0.33)
                    .position(x: engine.x, y: engine.y - 12)
                ForEach(station..<3, id: \.self) { i in
                    let aboard = i == station && boarded
                    let location = aboard ? CGPoint(x: engine.x, y: max(30,engine.y - 64)) :
                        CGPoint(x: size.width * (0.52 + 0.18 * Double(i)), y: size.height * 0.84)
                    Button {
                        guard joined, i == station, speechGameProgress?.isMoveActive != false else { return }
                        if boarded { unload() } else { boarded = true }
                    } label: {
                        passenger(i)
                            .background(Circle().fill(.yellow.opacity(i == station && joined ? 0.5 : 0)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(aboard ? "Unload \(passengers[i])" : "Board \(passengers[i])")
                    .position(i == station ? passengerDrag ?? location : location)
                    .simultaneousGesture(DragGesture(minimumDistance: 8, coordinateSpace: .named("platform"))
                        .onChanged { event in if joined && i == station && !driving { passengerDrag = event.location } }
                        .onEnded { event in
                            passengerDrag = nil
                            guard joined, i == station, !driving, speechGameProgress?.isMoveActive != false else { return }
                            let goal = boarded ? active : engine
                            guard hypot(goal.x-event.location.x, goal.y-event.location.y) < 54 else { return }
                            if boarded { unload() } else { boarded = true }
                        })
                }
            }
            .coordinateSpace(name: "platform")
        }
        .frame(height: (joined ? 275 : 339) + extraHeight * (extraHeight < 0 ? 1 : 0.5))
    }

    private func stopDrive() { driving = false; previous = nil }
    private func turnTrack(_ index: Int) {
        guard speechGameProgress?.isMoveActive != false, speechGameProgress == nil || track[index] == 1 else { return }
        track[index] = 1 - track[index]
        speechGameProgress?.advance()
    }
    private func railAngle(_ index: Int) -> Double {
        guard track[index] == 1 else { return 0 }
        let distance = trackDrag?.index == index ? trackDrag?.distance ?? 0 : 0
        return max(0, 90 - Double(distance) * 90 / 65)
    }
    private func driveBy(_ distance: Double) {
        guard scene == .active, speechGameProgress?.isMoveActive != false else { return }
        let next = travel + distance * WorkshopPowerGeometry.trainSpeed(powered: power.active)
        // The brake only catches a train approaching its selected stop.
        // Letting go and choosing Stop remain the child's actions.
        travel = min(brakes && travel <= platform ? platform : 1, next)
    }
}

private struct KiteRound: View {
    @Environment(\.workshopExtraHeight) private var extraHeight
    let onFinish: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    private var rainbow: Bool { speechGameProgress?.hasVoicePower == true }
    @State private var seam = 0
    @State private var patch = 0
    private let fabrics = ["beetle", "boat", "flower", "moon"]
    @State private var weight = 0
    @StateObject private var power = StoryMovePower()
    private var knots: [CGPoint] {
        if speechGameProgress?.count == 8 {
            return [.init(x: 0.50, y: 0.12), .init(x: 0.66, y: 0.27), .init(x: 0.77, y: 0.40),
                    .init(x: 0.64, y: 0.64), .init(x: 0.50, y: 0.86), .init(x: 0.36, y: 0.64), .init(x: 0.23, y: 0.40)]
        }
        return [.init(x: 0.50, y: 0.12), .init(x: 0.77, y: 0.40), .init(x: 0.50, y: 0.86), .init(x: 0.23, y: 0.40)]
    }

    var body: some View {
        WorkshopCard(seam < knots.count ? "Follow the stitches around the kite" : "Balance the tail before you fly") {
            TimelineView(.animation(minimumInterval: 1.0 / 30,
                                    paused: scene != .active || speechGameProgress?.isMoveActive == false || reduceMotion)) { tick in
                GeometryReader { geometry in
                    let amplitude = WorkshopPowerGeometry.clothFlutter(powered: power.active)
                    let drift = reduceMotion ? 0 : sin(tick.date.timeIntervalSinceReferenceDate * 1.8) * amplitude
                    seamBoard(knots.map { CGPoint(x: $0.x * geometry.size.width + drift, y: $0.y * geometry.size.height) },
                              height: geometry.size.height)
                }
            }
            .frame(height: 200 + max(0, extraHeight))
            HStack(spacing: 10) {
                ForEach(fabrics.indices, id: \.self) { i in
                    Button { patch = i } label: {
                        WorkshopPainting("day10-patch-\(fabrics[i])-v1")
                            .frame(width: 46, height: 46).padding(3)
                            .background(i == patch ? SonaPalette.yellow : SonaPalette.paper, in: Circle())
                            .overlay(Circle().stroke(i == patch ? SonaPalette.teal : .white, lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(fabrics[i]) patch")
                    .accessibilityAddTraits(i == patch ? .isSelected : [])
                }
            }
            if seam == knots.count {
                Slider(value: Binding(get: { Double(weight) }, set: { weight = Int($0) }), in: 0...4, step: 1) {
                    Text("Tail weight")
                }
                Label(weight == 2 ? "Balanced" : "Find the middle", systemImage: "scalemass.fill")
                Button("Fly the kite") {
                    guard speechGameProgress?.isMoveActive != false, seam == knots.count, weight == 2 else { return }
                    speechGameProgress?.advance()
                    onFinish()
                }
                    .buttonStyle(WorkshopAction()).disabled(weight != 2)
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: "Steady cloth", id: "workshop-kite-help",
                                        enabled: seam < knots.count))
    }

    private func seamBoard(_ points: [CGPoint], height: CGFloat) -> some View {
                ZStack {
                    Path { path in
                        path.addLines(points)
                        path.closeSubpath()
                    }
                    .fill(SonaPalette.lavender)
                    Path { path in path.addLines(points) }
                        .stroke(SonaPalette.teal, style: StrokeStyle(lineWidth: power.active ? 3 : 2, dash: [4, 5]))
                    if rainbow {
                        patchwork(points)
                        let progress = Array(points.prefix(seam))
                        if progress.count > 1 {
                            Path { path in
                                path.addLines(progress)
                                if seam == points.count { path.closeSubpath() }
                            }.stroke(LinearGradient(colors: [.pink, .orange, SonaPalette.yellow, .teal, .blue, .purple],
                                                    startPoint: .leading, endPoint: .trailing),
                                     style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                                .allowsHitTesting(false)
                        }
                        if seam > 0 && seam < points.count {
                            StoryVoiceTrail(points: [points[seam - 1], points[seam]])
                        } else if seam == points.count, let top = points.first {
                            let balance = CGFloat(weight - 2) * 10
                            Image(systemName: weight == 2 ? "sparkles" : "arrow.left.and.right")
                                .font(.title.bold()).foregroundStyle(SonaPalette.teal)
                                .position(x: top.x + balance, y: height * 128 / 200)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    if let top = points.first {
                        WorkshopPainting("day10-patch-\(fabrics[patch])-v1")
                            .frame(width: 55, height: 55)
                            .position(x: top.x, y: height * 87 / 200).allowsHitTesting(false)
                        Path { p in
                            p.move(to: CGPoint(x: top.x, y: height * 172 / 200))
                            p.addQuadCurve(to: CGPoint(x: top.x + CGFloat(weight - 2) * 21, y: height * 198 / 200),
                                           control: CGPoint(x: top.x, y: height * 192 / 200))
                        }.stroke(.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .allowsHitTesting(false)
                    }
                    ForEach(points.indices, id: \.self) { index in
                        Button { stitch(index) } label: {
                            Circle()
                                .fill(index < seam ? SonaPalette.teal : index == seam ? SonaPalette.yellow : .white)
                                .overlay {
                                    if rainbow && index == seam {
                                        Image(systemName: "star.fill").font(.caption.bold())
                                            .foregroundStyle(SonaPalette.ink)
                                        Circle().stroke(.white, lineWidth: 2).frame(width: 36, height: 36)
                                    }
                                    if power.active && index == seam {
                                        Circle().strokeBorder(SonaPalette.teal, lineWidth: 3)
                                    }
                                }
                                .shadow(radius: 1).frame(width: 29, height: 29)
                                .frame(width: 48, height: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .position(points[index])
                        .accessibilityLabel("Stitch \(index + 1)")
                    }
                }
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 3).onChanged { event in
                    guard seam < points.count else { return }
                    let target = points[seam]
                    if hypot(target.x - event.location.x, target.y - event.location.y) <= WorkshopPowerGeometry.stitchCatch(powered: power.active) {
                        stitch(seam)
                    }
                })
    }

    private func patchwork(_ points: [CGPoint]) -> some View {
        Canvas { context, size in
            guard let top = points.first else { return }
            let center = CGPoint(x: top.x, y: size.height * 0.475)
            let swatches = [Color.pink, .orange, .yellow, .teal, .cyan, .blue, .purple]
            for i in points.indices {
                var piece = Path()
                piece.addLines([center, points[i], points[(i + 1) % points.count]])
                piece.closeSubpath()
                let color = swatches[i * swatches.count / points.count]
                context.fill(piece, with: .color(color.opacity(i < seam ? 0.85 : 0.32)))
                context.stroke(piece, with: .color(.white), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func stitch(_ index: Int) {
        guard speechGameProgress?.isMoveActive != false, knots.indices.contains(index), index == seam else { return }
        seam += 1
        speechGameProgress?.advance()
    }
}

private struct NestLiftRound: View {
    @Environment(\.workshopExtraHeight) private var extraHeight
    let onFinish: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var magnet: Bool { speechGameProgress?.hasVoicePower == true }
    @State private var delivery = 0
    @State private var weights = 0
    @State private var stones: Set<Int> = []
    @State private var lift = 0.0
    @State private var sway = 0.0
    @State private var previous: Date?
    @State private var previousHeight = 0.0
    @StateObject private var power = StoryMovePower()
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    private let bundleWeights = [2, 1, 3, 4, 5, 6]
    private let levels = [2, 1, 3, 4, 2, 5]
    private let names = ["Blanket", "Rabbit", "Bear", "Snake", "Blankets", "Quilt"]
    private let pictures = ["blanket", "rabbit", "bear", "snake", "blanket", "quilt"]
    private var goal: Int { speechGameProgress?.count ?? 8 }
    @State private var turn = 0
    private var preparing: Bool { goal == 8 && turn == 0 }
    private var sliding: Bool { turn == goal - 1 }
    private var close: Bool { abs(lift - Double(levels[delivery])) <= 0.16 && abs(sway) <= 0.18 }
    private var balanced: Bool { weights == bundleWeights[delivery] }

    var body: some View {
        let young = goal == 5
        let title = sliding ? "Slide the quilt into the nest!" : preparing ? "Balance the blanket with stones" :
            "\(names[delivery]) goes to nest \(levels[delivery])"
        return WorkshopCard(title) {
            liftBoard
            if !sliding {
                VStack(spacing: 7) {
                    HStack {
                        Label("Load \(bundleWeights[delivery])", systemImage: "basket.fill")
                        Spacer()
                        Text(balanced ? "Balanced!" : "Stones \(weights)")
                            .foregroundStyle(balanced ? SonaPalette.teal : SonaPalette.ink)
                    }.font(.system(.headline, design: .rounded).bold())
                    HStack(spacing: 12) {
                        ForEach(1...3, id: \.self) { mass in
                            Button { toggle(mass) } label: {
                                Text("\(mass)").font(.title3.bold())
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(stones.contains(mass) ? SonaPalette.yellow : SonaPalette.lavender, in: Capsule())
                                    .overlay(Capsule().stroke(stones.contains(mass) ? Color.orange : .white, lineWidth: 2))
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Stone weighing \(mass)")
                                .accessibilityValue(stones.contains(mass) ? "On the scale" : "Available")
                        }
                    }
                    if !preparing {
                        Slider(value: Binding(get: { lift }, set: setHeight), in: 0...5) { Text("Lift height") }
                            .disabled(!balanced)
                    }
                    Text(!balanced ? "Tap stones to match the load" :
                        (preparing || close) ? "Ready!" : "Drag the basket to nest \(levels[delivery])")
                        .font(.subheadline.bold())
                }.padding(extraHeight < 0 ? 7 : 12).background(SonaPalette.paper, in: RoundedRectangle(cornerRadius: 18))
            }
            Button(sliding ? "Slide the quilt" : preparing ? "Lock the weights" : "Unload bundle", action: unload)
                .buttonStyle(WorkshopAction()).disabled(!balanced || (!preparing && !close))
        }
        .modifier(StoryMovePowerControls(power: power, title: "Steady lift", id: "workshop-lift-help"))
        .onChange(of: lift) { value in
            if !reduceMotion && balanced && speechGameProgress?.isMoveActive != false {
                sway = max(-0.38, min(0.38, sway + (value - previousHeight) * 0.35))
            }
            previousHeight = value
        }
        .onReceive(timer) { now in
            guard scene == .active, speechGameProgress?.isMoveActive != false, abs(sway) > 0.001 else {
                previous = nil
                return
            }
            let dt = max(0, min(0.05, now.timeIntervalSince(previous ?? now)))
            previous = now
            sway *= exp(-WorkshopPowerGeometry.liftDamping(young: young, powered: power.active) * dt)
        }
        .onChange(of: scene) { _ in previous = nil }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in previous = nil }
        .onDisappear { previous = nil }
    }

    private var liftBoard: some View {
        GeometryReader { geo in
            let span = geo.size.height - 85
            let y = 37 + span * (1 - lift / 5)
            let x = geo.size.width * 0.49 + (reduceMotion ? 0 : sway * 40)
            let panY = 37 + span * lift / 5
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: geo.size.width * 0.14, y: panY))
                    p.addLine(to: CGPoint(x: geo.size.width * 0.14, y: 5))
                    p.addLine(to: CGPoint(x: geo.size.width * 0.49, y: 5))
                    p.addLine(to: CGPoint(x: x, y: y))
                }.stroke(Color.brown, style: StrokeStyle(lineWidth: 5, lineJoin: .round))
                VStack(spacing: 0) {
                    Text("\(weights)").font(.title2.bold()).frame(width: 44, height: 37)
                        .background(SonaPalette.paper, in: Circle())
                    Capsule().fill(.brown).frame(width: 74, height: 9)
                }.position(x: geo.size.width * 0.14, y: panY)
                ForEach(1...5, id: \.self) { level in
                    let match = level == levels[delivery]
                    Text("\(level)").font(.headline.bold())
                        .frame(width: match ? 68 : 47, height: 31)
                        .background(match ? (balanced && close ? SonaPalette.mint : SonaPalette.yellow) : SonaPalette.paper, in: Capsule())
                        .overlay(Capsule().stroke(match ? SonaPalette.teal : .brown, lineWidth: match ? 3 : 1))
                        .position(x: geo.size.width * 0.83, y: 37 + span * (1 - CGFloat(level) / 5))
                }
                if magnet && balanced {
                    StoryVoiceTrail(points: [CGPoint(x: x, y: y),
                        CGPoint(x: geo.size.width * 0.83, y: 37 + span * (1 - CGFloat(levels[delivery]) / 5))])
                }
                WorkshopPainting("day11-load-\(pictures[delivery])-v1")
                    .frame(width: 96, height: 79)
                    .shadow(color: .brown.opacity(0.35), radius: 3, y: 4)
                    .rotationEffect(.radians(reduceMotion ? 0 : sway))
                    .position(x: x, y: y)
            }.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 4)
                    .onChanged { event in
                        if !sliding && !preparing { setHeight(5 * (1 - (event.location.y - 37) / span)) }
                    }
                    .onEnded { event in
                        if sliding && event.translation.width > 42 { unload() }
                    })
        }.frame(height: 276 + extraHeight * 0.5)
    }

    private func toggle(_ mass: Int) {
        guard scene == .active, speechGameProgress?.isMoveActive != false, !sliding, (1...3).contains(mass) else { return }
        if !stones.insert(mass).inserted { stones.remove(mass) }
        weights = stones.reduce(0, +)
    }

    private func setHeight(_ height: Double) {
        guard scene == .active, speechGameProgress?.isMoveActive != false,
              balanced, !sliding else { return }
        let target = Double(levels[delivery])
        lift = magnet && abs(height - target) <= 0.27 ? target : min(5, max(0, height))
    }

    // The short adventure delivers three middle loads in the same earned
    // turn. The longer one includes a separate balancing turn at the start.
    private func unload() {
        guard scene == .active, speechGameProgress?.isMoveActive != false, turn < goal, balanced,
              preparing || close else { return }
        let keepMoving = goal == 5 && (delivery == 2 || delivery == 3)
        if !preparing && delivery < bundleWeights.count - 1 {
            delivery += 1; lift = 0; previousHeight = 0; weights = 0; stones.removeAll(); sway = 0
        }
        guard !keepMoving else { return }
        turn += 1
        speechGameProgress?.advance()
        if turn == goal { onFinish() }
    }
}

/// The original Pond Concert sound recipes. There is no input node, audio
/// session activation or network operation in this player.
private final class PondNotes: ObservableObject {
    private var players: [Int: AVAudioPlayer] = [:]

    func play(_ key: Int, volume: Float) {
        guard volume.isFinite, volume > 0, (0...5).contains(key) else { return }
        if players[key] == nil { players[key] = try? AVAudioPlayer(data: Self.sample(key)) }
        guard let player = players[key] else { return }
        player.volume = min(1, volume)
        player.currentTime = 0
        player.play()
    }

    func stop() { players.values.forEach { $0.stop() } }

    private static func sample(_ key: Int) -> Data {
        let hz = [180, 261.63, 329.63, 392, 523.25, 783.99][key]
        let duration = key == 0 ? 0.19 : key < 4 ? 0.27 : 0.34
        let rate = 24_000
        let frames = Int(duration * Double(rate))
        var data = Data(capacity: 44 + frames * 2)
        func write<T: FixedWidthInteger>(_ number: T) {
            var value = number.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); write(UInt32(36 + 2 * frames))
        data.append(contentsOf: "WAVEfmt ".utf8); write(UInt32(16)); write(UInt16(1)); write(UInt16(1))
        write(UInt32(rate)); write(UInt32(rate * 2)); write(UInt16(2)); write(UInt16(16))
        data.append(contentsOf: "data".utf8); write(UInt32(2 * frames))
        var phase = 0.0
        for n in 0..<frames {
            let t = Double(n) / Double(rate)
            let f = key == 0 ? hz * pow(62 / hz, t / duration) : hz
            phase += 2 * .pi * f / Double(rate)
            func envelope(_ length: Double) -> Double {
                min(1, t / 0.008) * exp(-6 * t / length) * min(1, max(0, (length - t) / 0.01))
            }
            let value: Double
            if key == 0 { value = 0.30 * sin(phase) * envelope(duration) }
            else if key < 4 {
                let reed = 2 / Double.pi * asin(sin(phase))
                value = 0.10 * reed * envelope(duration) + 0.025 * sin(phase * 2) * envelope(0.15)
            } else {
                value = 0.11 * sin(phase) * envelope(duration) + 0.035 * sin(phase * 2.73) * envelope(0.22)
            }
            write(Int16(value * Double(Int16.max)))
        }
        return data
    }
}

private struct ConcertRound: View {
    @Environment(\.workshopExtraHeight) private var extraHeight
    let onFinish: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var verse = 0
    @State private var beat = 0
    @State private var beatPhase = 0.5
    @State private var previous: Date?
    @State private var misses = 0
    @State private var seats: [Int] = []
    @State private var plucking: Int?
    @State private var batonRaised = false
    @StateObject private var power = StoryMovePower()
    @StateObject private var notes = PondNotes()
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    private let names = ["Drum", "Low reed", "Middle reed", "High reed", "Low bell", "High bell"]
    private let pictures = ["frog", "newt", "duck"]
    private var goal: Int { speechGameProgress?.count ?? 8 }
    private var young: Bool { goal == 5 }
    private var arranging: Bool { verse == goal - 2 }
    private var conducting: Bool { verse == goal - 1 }
    private var pattern: [Int] {
        if arranging { return [0, 1, 4] }
        if conducting { return (seats.isEmpty ? [0, 1, 2] : seats).map { [0, 2, 5][$0] } + [5, 4, 5] }
        if young { return [[0, 1, 4], [0, 0, 0, 0], [1, 2, 3, 2, 5, 4, 5]][verse] }
        return [[0, 1, 2, 3], [4, 5], [0, 0, 0], [0, 0, 0, 0, 0], [1, 2, 3, 2, 1], [4, 5, 5, 4]][verse]
    }
    private var target: Int { pattern[beat] }
    private var window: Double {
        min(0.42, WorkshopPowerGeometry.concertWindow(young: young, powered: power.active)
            * (1 + 0.18 * Double(min(2, misses / (young ? 1 : 2)))))
    }
    private var onBeat: Bool { abs(beatPhase - 0.5) <= window }
    private var shield: Bool { speechGameProgress?.hasVoicePower == true }
    private var instruction: String {
        if arranging { return "Choose the band’s playing order" }
        if conducting { return batonRaised ? "Sweep down to conduct" : "Lift your hand to conduct" }
        return (1...3).contains(target) ? "Pluck the glowing reed sideways" : "Tap the glowing instrument"
    }

    var body: some View {
        WorkshopCard(instruction) {
            HStack(spacing: 5) {
                ForEach(pattern.indices, id: \.self) { pos in
                    let placed = arranging && seats.indices.contains(pos)
                    let pitch = placed ? [0, 2, 5][seats[pos]] : pattern[pos]
                    ZStack {
                        Circle().fill(pos < beat ? SonaPalette.mint : pos == beat ? SonaPalette.yellow : SonaPalette.paper)
                        if arranging && !placed { Text("\(pos + 1)").bold() }
                        else { WorkshopPainting("day12-musician-\(pictures[family(pitch)])-v1").padding(3) }
                    }.aspectRatio(1, contentMode: .fit)
                }
            }.frame(height: 48).accessibilityHidden(true)
            HStack(spacing: 1) {
                ForEach(0..<3, id: \.self) { index in
                    Button { select(index) } label: {
                        WorkshopPainting("day12-musician-\(pictures[index])-v1")
                            .frame(maxWidth: .infinity, minHeight: 88)
                            .shadow(color: Color.black.opacity(0.24), radius: 4, y: 5)
                            .offset(y: !reduceMotion && !arranging && family(target) == index ? -12 * (1 - 2 * abs(beatPhase - 0.5)) : 0)
                            .background(alignment: .bottom) {
                                Ellipse().fill(family(target) == index && !arranging ? SonaPalette.yellow : SonaPalette.mint)
                                    .frame(height: 28)
                            }
                    }.buttonStyle(.plain)
                        .accessibilityLabel(pictures[index].capitalized)
                        .disabled(arranging && seats.contains(index))
                        .opacity(arranging && seats.contains(index) ? 0.35 : 1)
                }
            }.frame(height: 120 + extraHeight * (extraHeight < 0 ? 0.25 : 0.7))
            if !arranging {
                if !conducting {
                    GeometryReader { geo in
                        Capsule().fill(SonaPalette.paper).frame(height: 7).position(x: geo.size.width / 2, y: 12)
                        Capsule().fill(SonaPalette.yellow).frame(width: 2 * geo.size.width * window, height: 16)
                            .position(x: geo.size.width / 2, y: 12)
                        if !reduceMotion {
                            Circle().fill(SonaPalette.teal).frame(width: 17, height: 17)
                                .position(x: 9 + (geo.size.width - 18) * beatPhase, y: 12)
                        }
                    }.frame(height: 24).accessibilityHidden(true)
                }
                if conducting {
                    Button { conduct(up: !batonRaised) } label: {
                        Image(systemName: batonRaised ? "hand.point.down.fill" : "hand.point.up.fill")
                            .font(.system(size: 48)).frame(maxWidth: .infinity, minHeight: 90)
                            .background(SonaPalette.yellow, in: RoundedRectangle(cornerRadius: 22))
                    }.buttonStyle(.plain).accessibilityLabel(instruction)
                        .highPriorityGesture(DragGesture(minimumDistance: 12).onEnded { gesture in
                            if abs(gesture.translation.height) >= 25 { conduct(up: gesture.translation.height < 0) }
                        })
                } else {
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(names.indices, id: \.self) { i in instrument(i) }
                    }
                }
                Text(conducting ? "Lead the \(pictures[family(target)])" :
                    (onBeat || reduceMotion || voiceOver ? "Play now · \(names[target])" : "Wait for the gold beat"))
                    .font(.system(.headline, design: .rounded).bold())
                    .frame(maxWidth: .infinity, minHeight: 44).background(SonaPalette.paper, in: Capsule())
            }
        }
        .modifier(StoryMovePowerControls(power: power, title: "Gentle beat", id: "workshop-concert-help"))
        .onReceive(timer) { now in
            guard scene == .active, speechGameProgress?.isMoveActive != false, !arranging else { previous = nil; return }
            let dt = max(0, min(0.05, now.timeIntervalSince(previous ?? now)))
            previous = now
            let period = WorkshopPowerGeometry.concertPeriod(young: young, powered: power.active)
            beatPhase = (beatPhase + dt / period).truncatingRemainder(dividingBy: 1)
        }
        .onChange(of: scene) { _ in notes.stop(); previous = nil; plucking = nil }
        .onChange(of: speechGameProgress?.isMoveActive) { active in
            notes.stop(); previous = nil; plucking = nil
            if active == true { beatPhase = 0.5 }
        }
        .onDisappear { notes.stop(); previous = nil }
    }

    private func instrument(_ i: Int) -> some View {
        let chosen = target == i
        let reed = family(i) == 1
        return Button { play(i) } label: {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 19).fill(chosen ? SonaPalette.yellow : SonaPalette.paper)
                if reed {
                    Capsule().fill(Color.green).frame(width: 11, height: CGFloat(25 + i * 13))
                        .overlay(alignment: .top) { Capsule().fill(Color.brown).frame(width: 16, height: 22) }
                        .rotationEffect(.degrees(plucking == i ? 20 : 0), anchor: .bottom)
                        .padding(.bottom, 13)
                } else if i == 0 {
                    RoundedRectangle(cornerRadius: 6).fill(Color.orange).frame(height: 34)
                        .overlay(alignment: .top) { Ellipse().fill(SonaPalette.paper).overlay(Ellipse().stroke(.brown, lineWidth: 2)).frame(height: 15).offset(y: -7) }
                        .padding(.horizontal, 4).padding(.bottom, 18)
                } else {
                    Image(systemName: "bell.fill").font(.system(size: i == 4 ? 30 : 22))
                        .foregroundStyle(Color.brown).padding(.bottom, 25)
                }
            }.frame(maxWidth: .infinity, minHeight: 90, maxHeight: 90)
                .overlay(RoundedRectangle(cornerRadius: 19).stroke(chosen ? SonaPalette.teal : .clear,
                    lineWidth: shield && onBeat ? 5 : 2))
        }.buttonStyle(.plain).accessibilityLabel(names[i]).accessibilityValue(chosen ? "Next note" : "")
            .highPriorityGesture(DragGesture(minimumDistance: 10)
                .onChanged { _ in if reed { plucking = i } }
                .onEnded { g in
                    plucking = nil
                    if reed && abs(g.translation.width) >= (power.active ? 14 : 18) { play(i) }
                })
    }

    private func family(_ key: Int) -> Int { key == 0 ? 0 : key < 4 ? 1 : 2 }

    private func select(_ musician: Int) {
        guard scene == .active, speechGameProgress?.isMoveActive != false else { return }
        if arranging {
            guard !seats.contains(musician) else { return }
            seats.append(musician)
            advanceNote()
        } else if !conducting && family(target) == musician { play(target) }
    }

    private func conduct(up: Bool) {
        guard scene == .active, speechGameProgress?.isMoveActive != false, conducting, up != batonRaised else { return }
        batonRaised = up
        if !up { play(target, fromBaton: true) }
    }

    private func play(_ index: Int, fromBaton: Bool = false) {
        guard scene == .active, speechGameProgress?.isMoveActive != false,
              !arranging, conducting == fromBaton, names.indices.contains(index) else { return }
        let volume = speechGameProgress == nil ? Float(0.8) : speechGameProgress?.effectsVolume ?? 0
        if volume > 0 { notes.play(index, volume: volume) }
        guard target == index else {
            misses += 1
            if !shield { beat = 0 }
            return
        }
        guard onBeat || conducting || voiceOver || reduceMotion else { misses += 1; return }
        advanceNote()
    }

    private func advanceNote() {
        misses = 0
        if beat == pattern.count - 1 {
            speechGameProgress?.advance()
            if verse == goal - 1 { onFinish() }
            else { verse += 1; beat = 0 }
        } else { beat += 1 }
    }
}

private struct RooftopRound: View {
    @Environment(\.workshopExtraHeight) private var extraHeight
    let onFinish: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    @State private var planting = 0
    @State private var flight: Double?
    @State private var launchWind: Double?
    @State private var previous: Date?
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    @State private var strength = 0.35
    @State private var aim = 45.0
    @State private var missed = false
    @StateObject private var power = StoryMovePower()
    private let targets = [0.46, 0.69, 0.84]
    private let gusts = [-0.045, 0.09, -0.065]

    private var throwDistance: Double { strength * sin(aim * .pi / 90) }
    private var breeze: Double {
        launchWind ?? (gusts[planting % gusts.count] * WorkshopPowerGeometry.windScale(powered: power.active))
    }
    private var landing: Double { horizontalFlight(at: 1) }
    private var target: Double { targets[planting % targets.count] }
    private let planterHalfWidth = 0.07
    private var aimed: Bool { abs(landing - target) < planterHalfWidth }
    private func planterRect(in size: CGSize) -> CGRect {
        // Draw the same range that accepts the shot on every screen width.
        let scale = size.width * 0.86
        return CGRect(x: size.width * 0.07 + scale * (target - planterHalfWidth),
                      y: size.height * 0.83 - 7, width: 2 * scale * planterHalfWidth, height: 24)
    }

    private func horizontalFlight(at flightTime: Double) -> Double {
        let raw = flightTime * throwDistance + breeze * flightTime * flightTime
        // A near miss curves toward the planter in the second half of the
        // flight. Canvas and Launch use this exact same landing.
        let miss = throwDistance + breeze - target
        guard speechGameProgress?.hasVoicePower == true, abs(miss) < planterHalfWidth + 0.035 else { return raw }
        let pull = max(0, 2 * flightTime - 1)
        return raw - miss * pull * pull * 0.55
    }

    var body: some View {
        WorkshopCard("Aim a seed into the rooftop planter") {
            trajectory
            VStack(spacing: 7) {
                Label(power.active ? "Calm breeze" : (breeze > 0 ? "Breeze to the right" : "Breeze to the left"),
                      systemImage: "wind").font(.subheadline)
                Slider(value: $aim, in: 15...75) { Text("Aim angle") }
                Slider(value: $strength, in: 0.1...1) { Text("Spring strength") }
                if missed && !aimed {
                    Text("Drag the dotted line to the planter.")
                        .font(.subheadline).foregroundStyle(SonaPalette.muted)
                }
            }.padding(11).background(SonaPalette.paper, in: RoundedRectangle(cornerRadius: 16))
                .disabled(flight != nil)
            Button("Launch seed") {
                guard scene == .active, speechGameProgress?.isMoveActive != false, flight == nil else { return }
                // The trajectory the child saw at launch stays valid if help expires mid-flight.
                launchWind = breeze
                flight = 0
                previous = nil
                if reduceMotion { landSeed() }
            }
            .buttonStyle(WorkshopAction()).disabled(flight != nil)
        }
        .modifier(StoryMovePowerControls(power: power, title: "Calm breeze", id: "workshop-rooftops-help",
                                        enabled: flight == nil))
        .onReceive(timer) { now in
            guard let t = flight, scene == .active, speechGameProgress?.isMoveActive != false else {
                previous = nil
                return
            }
            let next = t + min(0.06, max(0, now.timeIntervalSince(previous ?? now))) / 0.65
            previous = now
            if next >= 1 { landSeed() } else { flight = next }
        }
        .onChange(of: speechGameProgress?.isMoveActive) { _ in
            flight = nil; launchWind = nil; previous = nil
        }
    }

    private func landSeed() {
        guard flight != nil else { return }
        defer { launchWind = nil }
        flight = nil
        guard aimed else { missed = true; return }
        missed = false
        speechGameProgress?.advance()
        if planting == (speechGameProgress?.count ?? targets.count) - 1 { onFinish() }
        else { planting += 1 }
    }

    private func aimSeed(x: CGFloat, width: CGFloat) {
        guard width > 0, flight == nil, speechGameProgress?.isMoveActive != false else { return }
        let requested = Double((x / width - 0.07) / 0.86) - breeze
        if requested > sin(aim * .pi / 90) { aim = 45 }
        strength = min(1, max(0.1, requested / sin(aim * .pi / 90)))
    }

    private var trajectory: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let x = { (unit: Double) in size.width * (0.07 + unit * 0.86) }
                let baseline = size.height * 0.83
                var arc = Path()
                for n in 0...24 {
                    let t = Double(n) / 24
                    let height = 4 * t * (1 - t) * (aim / 80) * strength
                    let point = CGPoint(x: x(horizontalFlight(at: t)), y: baseline - (baseline - 4) * height)
                    if n == 0 { arc.move(to: point) } else { arc.addLine(to: point) }
                }
                context.stroke(arc, with: .color(SonaPalette.teal), style: StrokeStyle(lineWidth: 3, dash: [4, 6]))
                let planter = planterRect(in: size)
                context.fill(Path(roundedRect: planter, cornerRadius: 5), with: .color(.orange))
                let soil = CGRect(x: planter.minX, y: planter.minY, width: planter.width, height: 10)
                context.fill(Path(roundedRect: soil, cornerRadius: 4), with: .color(.brown))
                for i in 0..<planting {
                    context.draw(Text("🌻").font(.title3),
                                 at: CGPoint(x: 18 + 27 * i, y: 18))
                }
                if speechGameProgress?.hasVoicePower == true {
                    let field = planter.insetBy(dx: -size.width * 0.86 * 0.035, dy: -4)
                    context.stroke(Path(roundedRect: field, cornerRadius: 8),
                                   with: .color(aimed ? SonaPalette.teal : SonaPalette.ink),
                                   style: StrokeStyle(lineWidth: 2, dash: [3, 4]))
                    if aimed {
                        context.draw(Image(systemName: "leaf.fill"),
                                     at: CGPoint(x: planter.midX, y: planter.minY - 14))
                    }
                }
                let t = flight ?? 1
                let height = 4 * t * (1 - t) * (aim / 80) * strength
                let center = CGPoint(x: x(horizontalFlight(at: t)), y: baseline - (baseline - 4) * height)
                let seed = Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
                context.fill(seed, with: .color(aimed || flight != nil ? SonaPalette.yellow : SonaPalette.ink))
                context.stroke(seed, with: .color(.white), lineWidth: 2)
            }
            .background(SonaPalette.mint.opacity(0.64), in: RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .bottomLeading) {
                WorkshopPainting("day13-gardener-bird-v1").frame(width: 57, height: 57)
                    .offset(y: -1).allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3).onChanged { value in
                aimSeed(x: value.location.x, width: geo.size.width)
            })
            .accessibilityLabel(aimed ? "Seed aimed at the planter" : "Seed aimed away from the planter")
        }.frame(height: 190 + max(-24, extraHeight))
    }
}

private struct ObservatoryRound: View {
    @Environment(\.workshopExtraHeight) private var extraHeight
    let onFinish: () -> Void
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var selected = 0
    private var starlight: Bool { speechGameProgress?.hasVoicePower == true }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var installed: Set<Int> = []
    @State private var wheelTurns = 0
    @State private var gearLocation: CGPoint?
    @StateObject private var power = StoryMovePower()
    private let required = [1, 0, 2]
    private let names = ["Small", "Medium", "Large"]
    private let lights = ["sun.max.fill", "moon.fill", "star.fill"]
    private var turnsNeeded: Int { (speechGameProgress?.count ?? 6) - required.count }

    var body: some View {
        WorkshopCard(installed.count == 3 ? "Turn the wheel to move the sky" : "Fit a gear for each sky piece") {
            sky
            Picker("Gear size", selection: $selected) {
                ForEach(names.indices, id: \.self) { Text(names[$0]).tag($0) }
            }
            .pickerStyle(.segmented)
            gears
            Button("Turn the wheel · \(wheelTurns)/\(turnsNeeded)") {
                guard speechGameProgress?.isMoveActive != false, installed.count == required.count,
                      wheelTurns < turnsNeeded else { return }
                wheelTurns += 1
                speechGameProgress?.advance()
                if wheelTurns == turnsNeeded { onFinish() }
            }
            .buttonStyle(WorkshopAction())
            .disabled(installed.count < required.count)
        }
        .modifier(StoryMovePowerControls(power: power, title: "Bright edges", id: "workshop-observatory-help",
                                        enabled: gearLocation == nil && installed.count < required.count))
        .onChange(of: speechGameProgress?.isMoveActive) { _ in gearLocation = nil }
    }

    private var sky: some View {
        HStack(spacing: 10) {
            WorkshopPainting("day14-owl-stool-v1").frame(width: 81 + extraHeight * 0.25, height: 108 + extraHeight * 0.4)
            ZStack {
                Circle().stroke(SonaPalette.paper.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [3, 5]))
                    .frame(width: 87, height: 87)
                Image(systemName: "gearshape.fill").font(.largeTitle).foregroundStyle(SonaPalette.yellow)
                    .rotationEffect(.degrees(-Double(wheelTurns) * 60))
                ForEach(lights.indices, id: \.self) { i in
                    Image(systemName: lights[i]).font(.title2.bold())
                        .foregroundStyle(installed.contains(i) ? SonaPalette.yellow : SonaPalette.paper.opacity(0.42))
                        .offset(y: -43)
                        .rotationEffect(.degrees(Double(i * 120 + wheelTurns * 60)))
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: wheelTurns)
            .scaleEffect(1 + extraHeight / 260)
            .frame(maxWidth: .infinity, minHeight: 124 + max(-28, extraHeight * 0.65))
            .background(SonaPalette.ink.opacity(0.85), in: RoundedRectangle(cornerRadius: 30))
        }.accessibilityHidden(true)
    }

    private var gears: some View {
        GeometryReader { geometry in
            let span = geometry.size.width / CGFloat(required.count)
            ZStack {
                if starlight, let match = required.firstIndex(of: selected), !installed.contains(match) {
                    let gear = gearLocation ?? CGPoint(x: geometry.size.width / 2, y: 121)
                    StoryVoiceTrail(points: [gear, socketCenter(match, span: span)])
                }
                ForEach(required.indices, id: \.self) { index in
                    socket(index).frame(width: max(0, span - 8), height: 79)
                        .position(socketCenter(index, span: span))
                }
                if installed.count < required.count {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: CGFloat(18 + 5 * selected), weight: .bold))
                        .foregroundStyle(SonaPalette.teal)
                        .frame(width: 50, height: 50)
                        .background(SonaPalette.yellow, in: Circle())
                        .position(gearLocation ?? CGPoint(x: geometry.size.width / 2, y: 121))
                        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("observatory-gears"))
                            .onChanged { gearLocation = $0.location }
                            .onEnded { end in
                                gearLocation = nil
                                guard let index = required.firstIndex(of: selected) else { return }
                                let socket = socketCenter(index, span: span)
                                let distance = hypot(end.location.x - socket.x, end.location.y - socket.y)
                                let radius = WorkshopPowerGeometry.gearCatch(young: speechGameProgress?.count == 5,
                                                                             powered: power.active)
                                if distance <= radius { install(index) }
                            })
                        .accessibilityLabel("\(names[selected]) gear")
                        .accessibilityHint("Drag it to its matching socket or tap the socket.")
                }
            }
            .coordinateSpace(name: "observatory-gears")
        }
        .frame(height: installed.count < required.count ? 150 : 87)
    }

    private func socketCenter(_ index: Int, span: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(index) + 0.5) * span, y: 44)
    }

    private func socket(_ index: Int) -> some View {
        let filled = installed.contains(index)
        let useful = (power.active || starlight) && !filled && selected == required[index]
        return Button { install(index) } label: {
            VStack(spacing: 7) {
                Image(systemName: filled ? lights[index] : "gearshape")
                    .font(.system(size: CGFloat(25 + 8 * required[index]), weight: .bold))
                    .rotationEffect(.degrees(Double(wheelTurns) * 24))
                    .frame(height: 51)
                    .overlay {
                        if starlight && filled {
                            let angle = Double(wheelTurns + index) * .pi / 3
                            Ellipse().stroke(SonaPalette.ink.opacity(0.36), lineWidth: 1.5)
                                .frame(width: 56, height: 37)
                            Circle().fill(SonaPalette.teal).frame(width: 9, height: 9)
                                .offset(x: 28 * cos(angle), y: 18.5 * sin(angle))
                        }
                    }
                Text(names[required[index]]).font(.caption)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(filled ? SonaPalette.yellow : SonaPalette.mint, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                if useful {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(SonaPalette.teal,
                        style: StrokeStyle(lineWidth: 3, dash: [4, 3]))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(names[required[index]]) gear socket")
        .accessibilityValue(filled ? "Filled" : useful ? "Matching socket highlighted" : "Empty")
    }

    private func install(_ index: Int) {
        guard speechGameProgress?.isMoveActive != false,
              selected == required[index], installed.insert(index).inserted else { return }
        if starlight, let next = required.indices.first(where: { !installed.contains($0) }) {
            selected = required[next]
        }
        speechGameProgress?.advance()
    }
}

// BEGIN WORKSHOP_POWER_GEOMETRY
private enum WorkshopPowerGeometry {
    static func trainSpeed(powered: Bool) -> Double { powered ? 0.58 : 1 }
    static func trainBerth(young: Bool, powered: Bool) -> Double {
        (young ? 0.108 : 0.076) * (powered ? 1.12 : 1)
    }
    static func railJoin(young: Bool, powered: Bool) -> CGFloat {
        (young ? 17 : 12) * (powered ? 1.4 : 1)
    }
    static func stitchCatch(powered: Bool) -> CGFloat { 28 * (powered ? 1.45 : 1) }
    static func clothFlutter(powered: Bool) -> Double { 9 * (powered ? 0.08 : 1) }
    static func liftDamping(young: Bool, powered: Bool) -> Double {
        (young ? 3.5 : 1.8) + (powered ? 7 : 0)
    }
    static func concertPeriod(young: Bool, powered: Bool) -> Double {
        (young ? 1.02 : 0.84) * (powered ? 1.45 : 1)
    }
    static func concertWindow(young: Bool, powered: Bool) -> Double {
        min(0.42, (young ? 0.20 : 0.14) * (powered ? 1.65 : 1))
    }
    static func windScale(powered: Bool) -> Double { powered ? 0.22 : 1 }
    static func gearCatch(young: Bool, powered: Bool) -> CGFloat {
        (young ? 18 : 12) * (powered ? 1.65 : 1)
    }
}
// END WORKSHOP_POWER_GEOMETRY

private struct WorkshopCard<Content: View>: View {
    let prompt: String
    let content: Content

    @Environment(\.workshopExtraHeight) private var extraHeight

    init(_ prompt: String, @ViewBuilder content: () -> Content) {
        self.prompt = prompt
        self.content = content()
    }

    var body: some View {
        VStack(spacing: extraHeight < 0 ? 8 : 14) {
            Text(prompt).font(.system(.headline, design: .rounded).weight(.heavy))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 15).padding(.vertical, 11)
                .frame(maxWidth: .infinity)
                .background(Color(red: 1, green: 0.98, blue: 0.94), in: RoundedRectangle(cornerRadius: 20))
                .shadow(color: .brown.opacity(0.25), radius: 0, y: 3)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity)
    }
}

private struct WorkshopAction: ButtonStyle {
    var secondary = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(secondary ? SonaPalette.ink : .white)
            .background(secondary ? SonaPalette.mint : SonaPalette.teal, in: RoundedRectangle(cornerRadius: 14))
            .opacity(!enabled ? 0.5 : configuration.isPressed ? 0.8 : 1)
    }
}

private struct RailSection: View {
    var body: some View {
        Canvas { c, size in
            var ties = Path(), rails = Path()
            for i in 0..<4 {
                let x = (CGFloat(i) + 0.5) * size.width / 4
                ties.move(to: CGPoint(x: x, y: 3))
                ties.addLine(to: CGPoint(x: x, y: size.height - 3))
            }
            for k in [0.28, 0.72] {
                rails.move(to: CGPoint(x: 0, y: size.height * k))
                rails.addLine(to: CGPoint(x: size.width, y: size.height * k))
            }
            c.stroke(ties, with: .color(.brown), lineWidth: 5)
            c.stroke(rails, with: .color(.gray), lineWidth: 4)
            c.stroke(rails, with: .color(.white), lineWidth: 1)
        }.frame(height: 40)
    }
}
