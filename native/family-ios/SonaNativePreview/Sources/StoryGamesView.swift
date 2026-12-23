import SwiftUI
import UIKit
import Combine

/// The host owns the speech grants, progress and quest receipt. These
/// boards own the finger interaction for each earned move.
enum NativeStoryGame: String, CaseIterable, Identifiable {
    case lighthouse, windup, bridge
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lighthouse: return "Light the Way"
        case .windup: return "Wind-Up Toys"
        case .bridge: return "Puzzle Bridge"
        }
    }
    fileprivate var ending: String {
        switch self {
        case .lighthouse: return "Every boat is home!"
        case .windup: return "The parade is on!"
        case .bridge: return "The bridge is whole again!"
        }
    }
    fileprivate var detail: String {
        switch self {
        case .lighthouse: return "You lit the way through the fog."
        case .windup: return "You woke up every toy."
        case .bridge: return "Every stone is back where it belongs."
        }
    }
}

struct StoryGamesView: View {
    let game: NativeStoryGame
    let onComplete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.guidedReplay) private var guidedReplay
    @State private var finished = false
    @State private var reported = false

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button { if finished { continueStory() } else { dismiss() } } label: {
                        Image(systemName: "xmark").font(.body.weight(.bold))
                            .frame(width: 46, height: 46).background(.white, in: Circle())
                    }
                    .accessibilityLabel("Close game").accessibilityIdentifier("story-game-close")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.title)
                            .font(.system(.title3, design: .rounded).weight(.heavy))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("story-game-\(game.rawValue)")
                        if speechGameProgress == nil { Text("Play preview").font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                if finished {
                    Spacer(minLength: 0)
                    Image(systemName: "sparkles").font(.system(size: 44)).foregroundStyle(StoryGameStyle.gold)
                    Text(game.ending).font(.system(.title, design: .rounded).weight(.heavy)).multilineTextAlignment(.center)
                        .accessibilityIdentifier("story-game-finished")
                    Text(game.detail).font(.body).multilineTextAlignment(.center)
                    Spacer(minLength: 0)
                    Button(action: continueStory) {
                        Text("Continue").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                            .modifier(EchoAction())
                    }
                    .buttonStyle(.plain)
                    .disabled(reported).accessibilityIdentifier("story-game-continue")
                    if let guidedReplay { Button("Play again", action: guidedReplay).frame(minHeight: 44) }
                } else {
                    Group {
                        switch game {
                        case .lighthouse: NativeLighthouseRound { finished = true }
                        case .windup: NativeWindupRound { finished = true }
                        case .bridge: NativeBridgeRound { finished = true }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .padding(16)
            .frame(maxWidth: 720, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
        .background(StoryGameStyle.paper.ignoresSafeArea())
        .foregroundStyle(StoryGameStyle.ink)
        .preferredColorScheme(.light)
    }

    private func continueStory() {
        guard finished, !reported else { return }
        reported = true
        onComplete()
    }
}

private enum StoryGameStyle {
    static let ink = Color(red: 0.13, green: 0.20, blue: 0.27)
    static let paper = Color(red: 0.97, green: 0.96, blue: 0.92)
    static let gold = Color(red: 0.94, green: 0.68, blue: 0.22)
    static let teal = Color(red: 0.13, green: 0.48, blue: 0.46)
}

/// Use the cached paintings synchronously so switching poses never flashes a placeholder.
private struct StoryGameArt: View {
    let name: String
    var symbol = "sparkles"
    var fillsFrame = false
    var body: some View {
        Group {
            if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/game/\(name).webp") ?? UIImage(named: name) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fillsFrame ? .fill : .fit)
            } else if !symbol.isEmpty {
                Image(systemName: symbol).resizable().scaledToFit().padding(8).foregroundStyle(StoryGameStyle.gold)
            }
        }.accessibilityHidden(true)
    }
}

private struct StoryGameBackdrop: View {
    let name: String
    let color: Color
    var body: some View {
        GeometryReader { geo in
            color
            StoryGameArt(name: name, symbol: "", fillsFrame: true)
                .frame(width: geo.size.width, height: geo.size.height)
        }.clipped().allowsHitTesting(false)
    }
}

private struct StoryGameInstruction: View {
    let text: String
    var body: some View {
        Text(text).font(.system(.body, design: .rounded).weight(.bold))
            .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 48)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("story-game-instruction")
    }
}

private struct NativeLighthouseRound: View {
    let onFinish: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var stage = 0
    @State private var finger: CGPoint?
    @State private var held: Double = 0
    @State private var lit: Set<Int> = []
    @State private var boardSize: CGSize = .zero
    @State private var lastTick: Date?
    @State private var bright: TimeInterval = 0
    private let clock = Timer.publish(every: 1 / 30, on: .main, in: .common).autoconnect()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var seaTime = 0.0
    private var boats: [String] { young ? ["tug", "row", "banana", "bathtub", "sail"] : seaBoats }
    private var names: [String] { young ? ["tugboat", "rowboat", "banana boat", "bathtub boat", "sailboat"] : seaNames }
    private let seaBoats = ["tug", "row", "sail", "banana", "teacup", "bathtub", "ferry"]
    private let seaNames = ["tugboat", "rowboat", "sailboat", "banana boat", "teacup boat", "bathtub boat", "big ferry"]
    // Exact authored directions from lighthouse.js STEP_LINES.
    private let lines = [
        "Move the light over the fog. Find the tugboat!",
        "Find the rowboat with the three mice!",
        "The sailboat is drifting. Find it with the light!",
        "Find the banana boat! Something big is napping out there.",
        "Uh oh, the moon went behind a cloud. Look by the big rocks for the teacup boat!",
        "Find the bathtub boat. Rub-a-dub!",
        "Find the big ferry and bring everyone home!",
        "Now shine the light on the town. Light up every window!"
    ]
    private var anchors: [CGPoint] {
        young ? [.init(x: 0.30, y: 0.68), .init(x: 0.58, y: 0.45), .init(x: 0.40, y: 0.58),
                 .init(x: 0.26, y: 0.80), .init(x: 0.70, y: 0.46)] : seaAnchors
    }
    private let youngLines = [
        "Touch the glowing tugboat with the light!", "Now the rowboat! Touch it with the light.",
        "Find the banana boat with the light!", "Find the bathtub boat. Rub-a-dub!",
        "Find the sailboat with the light!", "Touch every window with the light!"
    ]
    private let seaAnchors: [CGPoint] = [
        .init(x: 0.30, y: 0.68), .init(x: 0.58, y: 0.45), .init(x: 0.70, y: 0.45),
        .init(x: 0.38, y: 0.575), .init(x: 0.15, y: 0.455), .init(x: 0.60, y: 0.415), .init(x: 0.30, y: 0.66)
    ]
    private let townWindows: [CGPoint] = [
        .init(x: 0.6439, y: 0.5658), .init(x: 0.7283, y: 0.5656), .init(x: 0.8231, y: 0.5659), .init(x: 0.9180, y: 0.5654),
        .init(x: 0.5912, y: 0.6253), .init(x: 0.6993, y: 0.6253), .init(x: 0.8048, y: 0.6254), .init(x: 0.9079, y: 0.6254),
        .init(x: 0.5604, y: 0.6971), .init(x: 0.6698, y: 0.6971), .init(x: 0.7778, y: 0.6971), .init(x: 0.8915, y: 0.6971)
    ]
    private var young: Bool { speechGameProgress?.count == 6 }
    private var windows: [CGPoint] {
        young ? stride(from: 0, to: 12, by: 2).map { i in
            CGPoint(x: (townWindows[i].x + townWindows[i + 1].x) / 2, y: townWindows[i].y)
        } : townWindows
    }
    private var boatCount: Int { min(boats.count, (speechGameProgress?.count ?? 8) - 1) }
    private var beacon: Bool { speechGameProgress?.hasVoicePower == true }
    private var beamScale: CGFloat {
        (young ? 1.25 : 1) * (bright > 0 ? 2 : beacon ? 1.24 : 1)
    }

    var body: some View {
        VStack(spacing: 10) {
            StoryGameInstruction(text: young ? youngLines[stage] : lines[stage < boatCount ? stage : lines.count - 1])
            GeometryReader { geo in
                let rect = picture(in: geo.size)
                harbor(rect, in: geo.size)
                .contentShape(Rectangle()).clipped()
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    guard scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
                    finger = value.location
                    boardSize = geo.size
                }.onEnded { _ in finger = nil; held = 0 })
                .onAppear { boardSize = geo.size }
                .onChange(of: geo.size) { boardSize = $0 }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stage < boatCount ? "Lost boat: the \(names[stage])" : "Town windows")
                .accessibilityHint("Move and hold the light on the picture.")
                .accessibilityIdentifier("lighthouse-sea")
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            HStack {
                Image(systemName: "light.beacon.max.fill").foregroundStyle(StoryGameStyle.gold)
                Text(stage < boatCount ? "\(stage) of \(boatCount) boats home" : "\(lit.count) of \(windows.count) windows lit")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                Spacer()
            }.frame(minHeight: 30)
            // Keep the board's dimensions stable throughout a touch, including
            // the instant a boost ends. Removing this row moves the targets.
            if let requestHelp = speechGameProgress?.requestHelp {
                Button("Bright beam") { _ = requestHelp { earned in if earned { bright = 10 } } }
                    .buttonStyle(.bordered).frame(minHeight: 44)
                    .disabled(finger != nil || bright > 0)
                    .accessibilityIdentifier("lighthouse-help")
            }
        }
        .onReceive(clock) { now in
            guard scenePhase == .active, speechGameProgress?.isMoveActive != false else {
                if lastTick != nil { lastTick = nil }
                return
            }
            let dt = min(0.1, max(0, now.timeIntervalSince(lastTick ?? now)))
            lastTick = now
            if !reduceMotion { seaTime += dt }
            if bright > 0 { bright = max(0, bright - dt) }
            guard let finger, boardSize.width > 0 else { return }
            if stage < boatCount {
                if illuminated(point(target, in: boardSize), by: finger) {
                    held += dt
                    if held >= 0.5 {
                        stage += 1; held = 0; self.finger = nil; bright = 0
                        speechGameProgress?.advance()
                    }
                } else { held = 0 }
            } else {
                for index in windows.indices where illuminated(point(windows[index], in: boardSize), by: finger) { lit.insert(index) }
                if lit.count == windows.count { self.finger = nil; speechGameProgress?.advance(); onFinish() }
            }
        }
        .onChange(of: scenePhase) { phase in if phase != .active { finger = nil; held = 0; lastTick = nil } }
        .onDisappear { finger = nil; held = 0 }
    }
    private var target: CGPoint {
        var p = anchors[stage]
        guard !young, !reduceMotion else { return p }
        let sway = [0.0, 0, 0.09, 0.06, 0.095, 0.06, 0.08][stage]
        let cycle = [1.0, 1, 11, 9, 8, 10, 14][stage]
        let wave = sin(seaTime * 2 * .pi / cycle)
        p.x += sway * wave
        if sway > 0 { p.y += stage == 4 ? -0.027 * wave : 0.012 * sin(seaTime) }
        return p
    }

    private func harbor(_ rect: CGRect, in size: CGSize) -> some View {
        let lamp = CGPoint(x: size.width * 0.5, y: size.height - rect.height * 0.088)
        let pool = finger.map { CGPoint(x: $0.x, y: max(0, $0.y - (young ? 0 : 56))) }
        let radius = min(86, rect.width * 0.31) * beamScale
        return ZStack {
            StoryGameBackdrop(name: "lighthouse-sea", color: Color(red: 0.05, green: 0.10, blue: 0.29))
                .blur(radius: 12).brightness(-0.12)
            StoryGameArt(name: "lighthouse-sea", symbol: "moon.stars.fill")
                .frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
            if stage < boatCount {
                lostBoat(rect, in: size)
            }
            StoryGameArt(name: "lighthouse-rocks-front", symbol: "")
                .frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
            Canvas { ink, _ in
                ink.fill(Path(rect), with: .color(.black.opacity(bright > 0 ? 0.06 : 0.21)))
                let banks = [(0.12,0.40), (0.42,0.37), (0.74,0.39), (0.24,0.52), (0.60,0.47),
                             (0.90,0.50), (0.14,0.67), (0.44,0.63), (0.80,0.69), (0.30,0.80)]
                let mist = Color(red: 0.83, green: 0.79, blue: 1)
                let fog = Gradient(colors: [mist.opacity(young ? 0.13 : 0.33), .clear])
                for (x, y) in banks {
                    let p = point(CGPoint(x: x + 0.035 * sin(seaTime + y * 12), y: y), in: size)
                    ink.fill(Path(rect), with: .radialGradient(fog, center: p, startRadius: 0, endRadius: rect.width * 0.25))
                }
                if let pool {
                    ink.blendMode = .destinationOut
                    ink.fill(Path(rect), with: .radialGradient(Gradient(colors: [.white, .white, .clear]),
                             center: pool, startRadius: 0, endRadius: radius))
                }
            }
            StoryGameArt(name: "lighthouse-moon").frame(width: rect.width * 0.09)
                .shadow(color: .yellow, radius: 10).position(point(.init(x: 0.47, y: 0.295), in: size))
            if !young && stage == 4 {
                StoryGameArt(name: "lighthouse-cloud").frame(width: rect.width * 0.25)
                    .position(point(.init(x: 0.47, y: 0.295), in: size))
            }
            dock(rect, in: size)
            if let pool {
                Path { path in
                    let theta = atan2(pool.y - lamp.y, pool.x - lamp.x) + .pi / 2
                    path.move(to: lamp)
                    path.addLine(to: CGPoint(x: pool.x + radius * cos(theta), y: pool.y + radius * sin(theta)))
                    path.addLine(to: CGPoint(x: pool.x - radius * cos(theta), y: pool.y - radius * sin(theta)))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [.yellow.opacity(0.10), .yellow.opacity(0.38)], startPoint: .top, endPoint: .bottom))
                .blendMode(.plusLighter)
                Circle().fill(RadialGradient(colors: [.yellow.opacity(0.38), .clear], center: .center, startRadius: 0, endRadius: radius))
                    .frame(width: radius * 2, height: radius * 2).position(pool)
            }
            StoryGameArt(name: "lighthouse-ledge", symbol: "").frame(width: size.width)
                .position(x: lamp.x, y: size.height + size.width * 0.015)
            StoryGameArt(name: pool != nil ? "lighthouse-lamp-on" : "lighthouse-lamp-off")
                .frame(width: rect.height * 0.097).shadow(color: .yellow.opacity(pool == nil ? 0 : 0.85), radius: 10).position(lamp)
        }
    }

    private func lostBoat(_ rect: CGRect, in size: CGSize) -> some View {
        let boat = point(target, in: size)
        let width = max(46, rect.width * [0.16,0.15,0.16,0.17,0.12,0.15,0.24][stage])
        let decoys = ["", "", "barrel", "whale", "", "duckie", "buoy"]
        return ZStack {
            if !young && !decoys[stage].isEmpty {
                let x = [0.0, 0, 0.2, 0.72, 0, 0.24, 0.63][stage]
                let y = [0.0, 0, 0.62, 0.44, 0, 0.79, 0.47][stage]
                let p = point(CGPoint(x: x, y: y), in: size)
                let found = finger.map { illuminated(p, by: $0) } ?? false
                let key = stage == 3 && found ? "whale-wink" : decoys[stage]
                StoryGameArt(name: "lighthouse-" + key).frame(width: rect.width * (stage == 3 ? 0.22 : 0.12))
                    .offset(y: found ? -6 * abs(sin(seaTime * 9)) : 0).position(p)
            }
            if beacon || young || held > 0 {
                Circle().fill(RadialGradient(colors: [StoryGameStyle.gold.opacity(0.86), .clear],
                                             center: .center, startRadius: 8, endRadius: width))
                    .frame(width: width * 2, height: width * 2).position(boat)
            }
            StoryGameArt(name: "lighthouse-boat-" + boats[stage], symbol: "ferry.fill")
                .frame(width: width).rotationEffect(.degrees(young ? 0 : 3 * sin(seaTime * 2))).position(boat)
            Circle().trim(from: 0, to: held / 0.5).stroke(StoryGameStyle.gold, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: width * 1.25, height: width * 1.25).rotationEffect(.degrees(-90)).position(boat)
        }
    }

    private func dock(_ rect: CGRect, in size: CGSize) -> some View {
        let places = [(0.56,0.795),(0.475,0.785),(0.50,0.85),(0.395,0.79),(0.42,0.86),(0.315,0.80),(0.33,0.865)]
        return ZStack {
            ForEach(0..<min(stage, boatCount), id: \.self) { i in
                StoryGameArt(name: "lighthouse-boat-" + boats[i], symbol: "ferry.fill")
                    .frame(width: rect.width * 0.08)
                    .position(point(CGPoint(x: places[i].0, y: places[i].1), in: size))
            }
            if stage >= boatCount {
                StoryGameArt(name: "lighthouse-town-lit").frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .mask {
                        ForEach(townWindows.indices, id: \.self) { i in
                            if lit.contains(young ? i / 2 : i) {
                                Circle().frame(width: rect.width * 0.05).position(point(townWindows[i], in: size))
                            }
                        }
                        Rectangle().frame(width: rect.width * 0.32, height: rect.height * 0.06)
                            .position(point(.init(x: 0.74, y: 0.78), in: size))
                    }
                ForEach(townWindows.indices, id: \.self) { i in
                    Circle().stroke(.yellow.opacity(lit.contains(young ? i / 2 : i) ? 0.85 : 0.35), lineWidth: 1.5)
                        .frame(width: rect.width * 0.033).position(point(townWindows[i], in: size))
                }
                StoryGameArt(name: "lighthouse-wally").frame(width: rect.width * 0.09)
                    .position(point(.init(x: 0.74, y: 0.735), in: size))
            }
        }
    }

    private func picture(in size: CGSize) -> CGRect {
        let scale = min(size.width / 704, size.height / 1200)
        return CGRect(x: (size.width - 800 * scale) / 2, y: (size.height - 1200 * scale) / 2, width: 800 * scale, height: 1200 * scale)
    }
    private func point(_ anchor: CGPoint, in size: CGSize) -> CGPoint {
        let r = picture(in: size)
        return CGPoint(x: r.minX + anchor.x * r.width, y: r.minY + anchor.y * r.height)
    }
    private func illuminated(_ point: CGPoint, by finger: CGPoint) -> Bool {
        // The original light sits 56 points above the finger; the find zone
        // includes the fingertip so touching a visible boat also finds it.
        let beam = CGPoint(x: finger.x, y: finger.y - (young ? 0 : 56))
        return hypot(point.x - beam.x, point.y - beam.y) < 66 * beamScale ||
               hypot(point.x - finger.x, point.y - finger.y) < 47 * beamScale
    }
}

private struct NativeWindupRound: View {
    let onFinish: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var stage = 0
    @State private var toyTime = 0.0
    @State private var turns: Double = 0
    @State private var misses = 0
    @State private var previousAngle: Double?
    @State private var previousPoint: CGPoint?
    @State private var fingerStart: CGPoint?
    @State private var sweep: Double = 0
    @State private var origin: Double = 0
    @State private var credit: Double = 0
    @State private var effort: Double = 0
    @State private var effortAtTouch: Double = 0
    @State private var woundTotal: Double = 0
    @State private var lastMovement: TimeInterval = -.infinity
    @State private var lastQuarterTurn: TimeInterval = -.infinity
    @State private var lastTick: TimeInterval?
    @State private var feedback = ""
    @State private var awake = false
    @State private var oiled: TimeInterval = 0
    private let oilClock = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    private let bigToys = ["bunny", "frog", "top", "croc", "elephant", "jack-closed", "hippo", "musicbox"]
    private let littleToys = ["bunny", "frog", "elephant", "hippo", "top", "musicbox"]
    // Exact authored directions from windup.js STEP_LINES.
    private let bigLines = [
        "Draw circles around the key to wind it. Let go at the star!",
        "Wind up the frog. Let go when the needle reaches the star!",
        "Wind up the spinning top. Round and round, then let go at the star!",
        "Wind up the crocodile. Clack, clack!",
        "Cuckoo! Now the big toys on the top shelf. Their keys need more turns.",
        "Wind up the jack-in-the-box. Let go at the star, and pop!",
        "Wind up the hippo. She wants to dance!",
        "Turn the big crank on the music box to start the parade!"
    ]
    private let littleLines = [
        "Draw circles on the key until it rings!",
        "Wind up the frog until it rings!",
        "Wind up the elephant. Round and round!",
        "Wind up the hippo. She wants to dance!",
        "Wind up the spinning top!",
        "Turn the big crank to start the parade!"
    ]
    private var little: Bool { speechGameProgress?.count == littleToys.count }
    private var toys: [String] { little ? littleToys : bigToys }
    private var lines: [String] { little ? littleLines : bigLines }
    private var lastToy: Bool { stage == toys.count - 1 }
    private var hasStar: Bool { !little && !lastToy }
    private var onUpperShelf: Bool { !little && stage >= 4 && !lastToy }
    private var need: Double { little ? 2 : lastToy ? 4 : stage >= 4 ? 3.5 : 2.5 }
    private var halfStar: Double { (stage >= 4 ? 0.25 : 0.3) * (oiled > 0 ? 1.8 : misses > 0 ? 1.6 : 1) }
    private var top: Double { hasStar ? need / 0.7 : need }
    private var superSpring: Bool { speechGameProgress?.hasVoicePower == true }

    // Wind faster up to the star, then gear down to leave time to let go.
    // A stopped finger never creates winding, even inside the release zone.
    private func springGain(_ gain: Double) -> Double {
        guard superSpring else { return gain }
        guard hasStar else { return gain * 1.3 }
        let fastPart = min(gain, max(0, (need - turns) / 1.3))
        return fastPart * 1.3 + (gain - fastPart) * 0.16
    }

    var body: some View {
        VStack(spacing: 10) {
            StoryGameInstruction(text: lines[stage])
            GeometryReader { geo in
                let radius = min(112, geo.size.width * 0.28, geo.size.height * 0.165)
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.787)
                workshop(geo.size, center: center, radius: radius)
                .contentShape(Rectangle()).clipped()
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    guard !awake, scenePhase == .active else { return }
                    wind(value.location, center: center, radius: radius)
                }.onEnded { _ in release() })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Winding key")
                .accessibilityHint(hasStar ? "Draw circles around the key, then let go at the star." : lines[stage])
                .accessibilityIdentifier("windup-dial")
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            Text(feedback.isEmpty ? "\(stage) of \(toys.count) toys awake" : feedback)
                .font(.subheadline.weight(.semibold)).frame(minHeight: 22).multilineTextAlignment(.center)
            if awake {
                Button(lastToy ? "Finish parade" : "Next toy") { advance() }
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    .background(StoryGameStyle.ink, in: Capsule()).foregroundStyle(.white)
                    .accessibilityIdentifier("windup-next")
            } else if let requestHelp = speechGameProgress?.requestHelp {
                Button("Oil the key") {
                    _ = requestHelp { earned in if earned { oiled = 10; feedback = "The key turns more easily." } }
                }.buttonStyle(.bordered).frame(minHeight: 44)
                    .disabled(previousPoint != nil || oiled > 0)
                    .accessibilityIdentifier("windup-help")
            }
        }
        .onReceive(oilClock) { _ in
            if scenePhase == .active && !reduceMotion && speechGameProgress?.isMoveActive != false { toyTime += 0.05 }
            updateClock()
        }
        .onChange(of: scenePhase) { phase in if phase != .active { resetFinger(); lastTick = nil } }
    }
    private func workshop(_ size: CGSize, center: CGPoint, radius: CGFloat) -> some View {
        let width = size.width, height = size.height
        let gaugeWidth = radius * 1.95
        let pivot = CGPoint(x: center.x, y: center.y - radius * 1.2)
        return ZStack {
            StoryGameBackdrop(name: onUpperShelf ? "windup-shelf" : "windup-shop", color: .brown)
            if !onUpperShelf {
                StoryGameArt(name: "windup-grandpa")
                    .frame(width: width * 0.20, height: height * 0.25)
                    .rotationEffect(.degrees(sin(toyTime * 2) * 4), anchor: .bottom)
                    .position(x: width * 0.15, y: height * 0.25)
            }
            StoryGameArt(name: "windup-cuckoo")
                .frame(width: width * 0.12, height: height * 0.18)
                .position(x: width * 0.87, y: height * 0.12)
            activeToy(size)
            parade(size)
            gauge(pivot, width: gaugeWidth)
            dial(center, radius: radius)
            if oiled > 0 {
                StoryGameArt(name: "windup-oilcan").frame(width: radius * 0.66)
                    .position(x: center.x + radius * 1.33, y: center.y - radius * 0.87)
            }
        }
    }

    private func activeToy(_ size: CGSize) -> some View {
        let toy = toys[stage]
        let hop = awake && !reduceMotion ? abs(sin(toyTime * 5)) : 0
        let lift = hop * size.height * (toy == "frog" ? 0.085 : 0.025)
        let height = min(size.height * (toy == "jack-closed" ? 0.39 : 0.30), size.width * 0.46)
        let twist = ["top", "hippo"].contains(toy) && awake ? toyTime * 240 : 0
        let cap = [(0.42,0.21), (0.52,0.14), (0.50,0.09), (0.36,0.13), (0.47,0.12), (0.51,0.57), (0.45,0.08)]
        let index = bigToys.firstIndex(of: toy) ?? 0
        let aspect = [0.684,1.127,0.742,1.316,1.02,0.731,0.651,0.802][index]
        let width = height * aspect
        let sprite = awake && toy == "jack-closed" ? "jack-open" : toy
        return ZStack {
            StoryGameArt(name: "windup-" + sprite, symbol: "teddybear.fill")
                .frame(width: width, height: height)
            if !lastToy && !awake {
                let brim = cap[index]
                StoryGameArt(name: "windup-nightcap")
                    .frame(width: height * 0.31)
                    .offset(x: width * (brim.0 - 0.5), y: height * (brim.1 - 0.56))
            }
        }
        .rotation3DEffect(.degrees(twist), axis: (x: 0, y: 1, z: 0))
        .rotationEffect(.degrees(awake && !reduceMotion ? sin(toyTime * 9) * 8 : 0), anchor: .bottom)
        .shadow(color: .brown.opacity(0.36), radius: 4, y: 4)
        .position(x: size.width * 0.5, y: size.height * 0.37 - height / 2 - lift)
    }

    private func parade(_ size: CGSize) -> some View {
        let count = min(stage, toys.count - 1)
        return ForEach(0..<count, id: \.self) { i in
            let toy = toys[i] == "jack-closed" ? "jack-open" : toys[i]
            let x = lastToy && awake && !reduceMotion ?
                (Double(i) / Double(count) + toyTime * 0.12).truncatingRemainder(dividingBy: 1) :
                0.10 + 0.8 * Double(i) / Double(max(1, count - 1))
            let bounce = abs(sin(toyTime * 5 + Double(i))) * 4
            StoryGameArt(name: "windup-" + toy)
                .frame(width: size.width * 0.10, height: size.height * 0.10)
                .position(x: size.width * x, y: size.height * 0.395 - bounce)
        }
    }

    private func gauge(_ pivot: CGPoint, width: CGFloat) -> some View {
        let angle = .pi + .pi * min(1, turns / top)
        let goal = hasStar ? need / top : 0.93
        let gold = abs(turns - need) <= halfStar
        return ZStack {
            StoryGameArt(name: "windup-gauge").frame(width: width)
                .position(x: pivot.x - width * 0.01, y: pivot.y - width * 0.191)
            Canvas { ink, _ in
                var band = Path()
                let start = hasStar ? .pi * (1 + (need - halfStar) / top) : angle
                let end = hasStar ? .pi * (1 + (need + halfStar) / top) : 2 * .pi
                band.addArc(center: pivot, radius: width * 0.385, startAngle: .radians(start), endAngle: .radians(end), clockwise: false)
                let color = hasStar ? Color.yellow.opacity(gold ? 0.95 : 0.68) : Color.brown.opacity(0.56)
                ink.stroke(band, with: .color(color), lineWidth: width * 0.17)
                var needle = Path()
                needle.move(to: CGPoint(x: pivot.x + width * 0.44 * cos(angle), y: pivot.y + width * 0.44 * sin(angle)))
                needle.addLine(to: CGPoint(x: pivot.x - 5 * sin(angle), y: pivot.y + 5 * cos(angle)))
                needle.addLine(to: CGPoint(x: pivot.x + 5 * sin(angle), y: pivot.y - 5 * cos(angle)))
                needle.closeSubpath()
                ink.fill(needle, with: .color(gold ? .yellow : .brown))
                ink.stroke(needle, with: .color(.black.opacity(0.6)), lineWidth: 1.2)
            }
            Image(systemName: "star.fill").font(.system(size: max(18, width * 0.16)))
                .foregroundStyle(.yellow).shadow(color: .brown, radius: 1, y: 2)
                .position(x: pivot.x - width * 0.52 * cos(goal * .pi), y: pivot.y - width * 0.52 * sin(goal * .pi))
        }
        .accessibilityLabel("Spring meter").accessibilityValue("\(Int(min(1, turns / need) * 100)) percent")
    }

    private func dial(_ center: CGPoint, radius: CGFloat) -> some View {
        ZStack {
            ZStack {
                StoryGameArt(name: "windup-dial")
                    .frame(width: radius * 2, height: radius * 2)
                if lastToy {
                    StoryGameArt(name: "windup-crank")
                        .frame(width: radius * 1.04)
                        .rotationEffect(.degrees(-90)).offset(y: -radius * 0.43)
                } else {
                    StoryGameArt(name: "windup-key")
                        .frame(width: radius * (little ? 0.84 : 0.64))
                        .offset(y: -radius * 0.65)
                }
            }
            .rotationEffect(.radians(reduceMotion ? 0 : turns * .pi * 2))
            .shadow(color: .brown.opacity(0.52), radius: 3, y: 4)
            ForEach(0..<3, id: \.self) { i in
                Circle().trim(from: 0, to: 0.21)
                    .stroke(StoryGameStyle.teal, style: StrokeStyle(lineWidth: max(3, radius * 0.055), lineCap: .round))
                    .overlay {
                        Image(systemName: "arrowtriangle.down.fill").font(.system(size: radius * 0.23))
                            .foregroundStyle(StoryGameStyle.teal)
                            .offset(x: radius * 1.13).rotationEffect(.degrees(85))
                    }
                    .frame(width: radius * 2.26, height: radius * 2.26)
                    .rotationEffect(.degrees(Double(i * 120) - 75))
            }
            if superSpring {
                Circle().trim(from: 0, to: min(1, turns / need))
                    .stroke(.yellow, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: radius * 2, height: radius * 2).rotationEffect(.degrees(-90))
            }
        }
        .position(center)
    }

    private func wind(_ p: CGPoint, center: CGPoint, radius: CGFloat) {
        guard !awake, scenePhase == .active, speechGameProgress?.isMoveActive != false, radius > 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if fingerStart == nil { fingerStart = p; effortAtTouch = effort }
        let distance = hypot(p.x - center.x, p.y - center.y)
        let angle = atan2(Double(p.y - center.y), Double(p.x - center.x))
        let inRing = distance >= radius * 0.15 && distance <= radius * 1.4
        var gained: Double = 0
        if let previousPoint {
            let travel = hypot(p.x - previousPoint.x, p.y - previousPoint.y)
            if travel > 0.5 { lastMovement = now }
            let previousDistance = hypot(previousPoint.x - center.x, previousPoint.y - center.y)
            let rubbingTheDial = (little || effort >= 8) && max(previousDistance, distance) <= radius * 1.4
            if rubbingTheDial || effort >= (little ? 6 : 12) {
                gained = Double(travel / (2 * .pi * radius))
            }
        }
        if inRing, let previousAngle {
            var delta = angle - previousAngle
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            if abs(delta) <= 1.2 {
                sweep += delta
                let far = abs(sweep - origin)
                if far > credit { gained = max(gained, (far - credit) / (2 * .pi)); credit = far }
                else if credit - far > .pi * 1.5 { origin = sweep; credit = 0 }
            }
        }
        previousAngle = inRing ? angle : nil
        previousPoint = p
        let biggerGain = (little && effort >= 4) || (lastToy && effort >= 12)
        let amount = springGain(gained * (misses > 0 ? 0.75 : 1) * (oiled > 0 ? 2 : 1) * (biggerGain ? 2 : 1))
        if floor((woundTotal + amount) * 4) > floor(woundTotal * 4) { lastQuarterTurn = now }
        woundTotal += amount
        turns = min(top, turns + amount)
        if little && effort >= 6, let fingerStart, hypot(fingerStart.x - p.x, fingerStart.y - p.y) > 30 {
            turns = need
        }
        if misses >= 2 { turns = min(turns, need) }
        if !hasStar && turns >= need {
            awake = true; feedback = lastToy ? "The parade is on!" : "Ding! Wake up!"; resetFinger()
        } else if little && effort >= 6 { feedback = "One big drag!" }
        else if little && effort >= 4 { feedback = "Rub the key fast!" }
        else if effort >= 12 { feedback = "Drag anywhere to wind!" }
        else if effort >= 8 { feedback = "Rub the dial to wind it" }
    }

    private func updateClock() {
        let now = ProcessInfo.processInfo.systemUptime
        guard scenePhase == .active, speechGameProgress?.isMoveActive != false, !awake else {
            lastTick = nil
            return
        }
        let dt = min(0.1, max(0, now - (lastTick ?? now)))
        lastTick = now
        if oiled > 0 { oiled = max(0, oiled - dt) }
        if previousPoint != nil, now - lastMovement < 0.3, now - lastQuarterTurn > 0.4 {
            effort += dt
        }
    }

    private func release() {
        if let fingerStart, let previousPoint, hypot(fingerStart.x - previousPoint.x, fingerStart.y - previousPoint.y) < 10 {
            effort = max(effort, effortAtTouch + 0.5)
        }
        resetFinger()
        guard !awake, scenePhase == .active, hasStar, turns >= (need - halfStar) * 0.3 else { return }
        if misses >= 3 || abs(turns - need) <= halfStar {
            awake = true; feedback = "Just right!"
        } else if turns < need {
            misses += 1; feedback = "A little more winding!"
        } else {
            misses += 1; turns = max(need * 0.3, need - halfStar - 0.05)
            feedback = "Whoa, dizzy! Let go a bit sooner"
        }
    }
    private func resetFinger() {
        previousAngle = nil; previousPoint = nil; fingerStart = nil
        sweep = 0; origin = 0; credit = 0; lastMovement = -.infinity
    }
    private func advance() {
        guard awake, speechGameProgress?.isMoveActive != false else { return }
        speechGameProgress?.advance()
        if lastToy { onFinish(); return }
        stage += 1
        turns = 0; misses = 0; effort = 0; feedback = ""; awake = false; oiled = 0
        woundTotal = 0; lastQuarterTurn = -.infinity; resetFinger()
    }
}

private struct NativeBridgeRound: View {
    let onFinish: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var stage = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var riverTime = 0.0
    @State private var quarterTurns = 3
    @State private var stone: CGPoint?
    @State private var dragStart: CGPoint?
    @State private var touchBegan: Date?
    @State private var misses = 0
    @State private var feedback = ""
    @State private var seated = false
    @State private var calmRiver: TimeInterval = 0
    private let riverClock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    private let initialTurns = [3, 3, 2, 3, 2, 1, 2, 3]
    private let littleLines = [
        "Slide the stone into the hole with the same shape!",
        "Which hole is the same shape? Slide it in!",
        "Find the hole that matches. Click!",
        "Look, ducks! Slide the stone into its hole.",
        "Find the same shape and slide it in!",
        "The heart goes on top. Slide it in!"
    ]
    private var little: Bool { speechGameProgress?.count == littleLines.count }
    private var count: Int { little ? littleLines.count : initialTurns.count }
    private var magnet: Bool { speechGameProgress?.hasVoicePower == true }
    private var aligned: Bool { little || quarterTurns % 4 == 0 || misses >= 2 }
    private var reach: CGFloat { misses >= 2 ? 1.1 : magnet && aligned ? 0.93 : 0.72 }
    private var shapeIndex: Int { little ? (stage == littleLines.count - 1 ? 7 : stage + 8) : stage }
    // Exact authored directions from bridge.js STEP_LINES.
    private let lines = [
        "Tap the stone to turn it. Then slide it into its hole!",
        "Turn the stone the right way, then slide it in. Click!",
        "This one looks like a boot! Turn it and fit it.",
        "Look at the hole. Turn the stone to match, then slide it in.",
        "The river is rising! Grab the stone from the water. Then turn it and fit it.",
        "Catch the floating stone. Turn it, and slide it in!",
        "Up high now! Turn the stone and fit it in the arch.",
        "The last stone is the heart. Put it at the very top!"
    ]

    var body: some View {
        VStack(spacing: 10) {
            StoryGameInstruction(text: little ? littleLines[stage] : lines[stage])
            GeometryReader { geo in
                let map = StoryBridgeMap(size: geo.size, little: little, stage: stage, finale: seated && stage + 1 == count)
                let side = map.side
                let hole = map.hole
                let start = map.floating(riverTime)
                let position = seated ? hole : stone ?? start
                ZStack {
                    StoryBridgeCanyon(map: map, time: riverTime, seated: seated, calm: calmRiver > 0)
                    StoryBridgeStone(index: shapeIndex).fill(Color(red: 0.20, green: 0.23, blue: 0.22))
                        .frame(width: side, height: side).position(hole)
                    StoryBridgeStone(index: shapeIndex).stroke(.white.opacity(misses > 0 ? 0.9 : 0.45), style: StrokeStyle(lineWidth: 3, dash: [6, 5]))
                        .frame(width: side, height: side).position(hole)
                    if magnet && !seated {
                        if aligned {
                            Circle().stroke(StoryGameStyle.gold, style: StrokeStyle(lineWidth: 3, dash: [4, 7]))
                                .frame(width: side * reach * 2, height: side * reach * 2)
                                .position(hole).allowsHitTesting(false)
                        } else {
                            Image(systemName: "rotate.right").font(.headline.bold()).foregroundStyle(.white)
                                .frame(width: 34, height: 34).background(StoryGameStyle.teal, in: Circle())
                                .position(hole).allowsHitTesting(false)
                        }
                    }
                    if calmRiver > 0 {
                        StoryBridgeStone(index: shapeIndex).fill(StoryGameStyle.gold.opacity(0.48))
                            .frame(width: side, height: side).position(hole).allowsHitTesting(false)
                    }
                    if !seated {
                        Image(systemName: "arrow.up").font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                            .rotationEffect(.radians(atan2(hole.x - start.x, start.y - hole.y)))
                            .shadow(color: .black.opacity(0.36), radius: 2)
                            .position(x: (hole.x + start.x) / 2, y: (hole.y + start.y) / 2).allowsHitTesting(false)
                    }
                    StoryGameArt(name: "bridge-stone", fillsFrame: true)
                        .overlay(LinearGradient(colors: [.white.opacity(0.25), .orange.opacity(0.36)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(StoryBridgeStone(index: shapeIndex))
                        .overlay(StoryBridgeStone(index: shapeIndex).stroke(.brown, lineWidth: 2))
                        .frame(width: side, height: side)
                        .rotationEffect(.degrees(little || seated ? 0 : Double(quarterTurns * 90)))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: quarterTurns)
                        .scaleEffect(seated ? 1 : 1.15)
                        .shadow(color: .black.opacity(0.32), radius: seated ? 1 : 7, y: seated ? 0 : 6)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("bridge-board"))
                            .onChanged { value in
                                guard !seated, scenePhase == .active, speechGameProgress?.isMoveActive != false else { return }
                                if dragStart == nil { dragStart = stone ?? start; touchBegan = value.time }
                                stone = CGPoint(x: (dragStart?.x ?? start.x) + value.translation.width,
                                                y: (dragStart?.y ?? start.y) + value.translation.height)
                            }
                            .onEnded { value in
                                guard !seated, scenePhase == .active, speechGameProgress?.isMoveActive != false else {
                                    dragStart = nil; touchBegan = nil; stone = nil; return
                                }
                                if !little && hypot(value.translation.width, value.translation.height) < 12 && value.time.timeIntervalSince(touchBegan ?? value.time) < 0.3 {
                                    stone = dragStart; turn()
                                } else { drop(at: stone ?? start, hole: hole, side: side) }
                                dragStart = nil; touchBegan = nil
                            })
                        .position(position)
                        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.76), value: seated)
                        .accessibilityLabel("Bridge stone")
                        .accessibilityHint(little ? "Drag to the matching hole." : "Tap to turn. Drag to the matching hole.")
                        .accessibilityAction(named: "Fit stone") { drop(at: hole, hole: hole, side: side) }
                        .accessibilityIdentifier("bridge-stone")
                }
                .coordinateSpace(name: "bridge-board").clipped()
                .accessibilityIdentifier("bridge-board")
                .onChange(of: geo.size) { _ in stone = nil; dragStart = nil }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            HStack {
                Text(feedback.isEmpty ? "\(stage) of \(count) stones fitted" : feedback)
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                if seated {
                    Button(stage + 1 == count ? "Finish bridge" : "Next stone") { advance() }
                        .font(.headline).padding(.horizontal, 16).frame(minHeight: 48)
                        .background(StoryGameStyle.ink, in: Capsule()).foregroundStyle(.white)
                        .accessibilityIdentifier("bridge-next")
                } else if !little {
                    Button { turn() } label: {
                        Label("Turn", systemImage: "rotate.right").font(.headline).padding(.horizontal, 18).frame(minHeight: 48)
                    }.background(.white, in: Capsule()).accessibilityIdentifier("bridge-turn")
                }
            }
            // Resizing the board resets dragStart above. Disable the help row
            // during a drag instead of removing it and cancelling the gesture.
            if !seated, let requestHelp = speechGameProgress?.requestHelp {
                Button("Calm river") {
                    _ = requestHelp { earned in if earned { calmRiver = 10; feedback = "Calm river! The water is still." } }
                }.buttonStyle(.bordered).frame(minHeight: 44)
                    .disabled(dragStart != nil || calmRiver > 0)
                    .accessibilityIdentifier("bridge-help")
            }
        }
        .onReceive(riverClock) { _ in
            guard scenePhase == .active && speechGameProgress?.isMoveActive != false else { return }
            if calmRiver > 0 { calmRiver = max(0, calmRiver - 1.0 / 30) }
            else if !reduceMotion && dragStart == nil { riverTime += 1.0 / 30 }
        }
        .onChange(of: scenePhase) { phase in if phase != .active { stone = nil; dragStart = nil } }
    }
    private func turn() {
        guard !little, !seated, speechGameProgress?.isMoveActive != false else { return }
        quarterTurns = (quarterTurns + 1) % 4
        feedback = ""
    }
    private func drop(at p: CGPoint, hole: CGPoint, side: CGFloat) {
        guard !seated, speechGameProgress?.isMoveActive != false else { return }
        guard hypot(p.x - hole.x, p.y - hole.y) < side * reach else { stone = nil; return }
        if aligned {
            quarterTurns = 0; stone = hole; seated = true; feedback = "Click!"
        } else {
            misses += 1; stone = nil; feedback = "Almost! Give it a turn."
        }
    }
    private func advance() {
        guard seated, speechGameProgress?.isMoveActive != false else { return }
        speechGameProgress?.advance()
        if stage + 1 == count { onFinish(); return }
        stage += 1; quarterTurns = initialTurns[stage]; stone = nil; dragStart = nil
        misses = 0; feedback = ""; seated = false; calmRiver = 0
    }
}

/// The canyon illustration and both sets of sockets share bridge.js's
/// 1536 × 1024 coordinates. Frame the loose piece and the open holes together.
private struct StoryBridgeMap {
    let little: Bool
    let stage: Int
    let slots: [CGPoint]
    let origin: CGPoint
    let scale: CGFloat
    let home: CGPoint
    var side: CGFloat { 84 * scale }
    var water: CGFloat { !little && stage >= 4 ? 578 : 780 }
    var hole: CGPoint { project(slots[stage]) }

    init(size: CGSize, little: Bool, stage: Int, finale: Bool) {
        self.little = little
        self.stage = stage
        let sockets: [(Int, Int)] = little ?
            [(646,566),(740,566),(834,566),(834,472),(740,472),(646,472)] :
            [(446,666),(493,572),(587,481),(681,438),(1057,572),(963,481),(869,438),(775,425)]
        let starts: [(Int, Int)] = little ?
            [(693,690),(787,690),(960,520),(787,362),(693,362),(560,380)] :
            [(570,700),(615,630),(700,572),(780,552),(935,568),(860,568),(790,568),(700,568)]
        slots = sockets.map { CGPoint(x: $0.0, y: $0.1) }
        home = CGPoint(x: starts[stage].0, y: starts[stage].1)
        let other = slots[little ? min(stage + 1, slots.count - 1) : stage]
        let left = min(slots[stage].x, other.x, home.x), right = max(slots[stage].x, other.x, home.x)
        let top = min(slots[stage].y, other.y, home.y), bottom = max(slots[stage].y, other.y, home.y)
        let w = max(1, size.width), h = max(1, size.height)
        let margin: CGFloat = !little && stage >= 4 ? 156 : 122
        scale = finale ? w / 936 : min(w * 0.31 / 84, w / (right - left + margin), h / (bottom - top + 142))
        let x = finale ? 760 : (left + right) / 2
        let y = finale ? 530 : (top + bottom) / 2
        origin = CGPoint(x: w / 2 - x * scale, y: min(0, max(h - 1024 * scale, h / 2 - y * scale)))
    }

    func project(_ p: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale)
    }
    func floating(_ t: Double) -> CGPoint {
        guard !little, stage >= 4 else { return project(home) }
        let wave = t * 2 * .pi / 7
        return project(CGPoint(x: home.x + 26 * sin(wave), y: home.y + 7 * sin(2 * wave)))
    }
}

private struct StoryBridgeCanyon: View {
    let map: StoryBridgeMap
    let time: TimeInterval
    let seated: Bool
    let calm: Bool
    private static let sprites = ["canyon-wide", "stone", "crowd", "grandma", "moss", "ducks", "blossom", "spiral"].reduce(into: [String: Image]()) { art, key in
        if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/game/bridge-" + key + ".webp") {
            art[key] = Image(uiImage: image)
        }
    }

    var body: some View {
        Canvas { ink, size in
            ink.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.cyan))
            ink.translateBy(x: map.origin.x, y: map.origin.y)
            ink.scaleBy(x: map.scale, y: map.scale)
            draw("canyon-wide", in: CGRect(x: 0, y: 0, width: 1536, height: 1024), ink)
            draw("crowd", in: CGRect(x: 232, y: 234, width: 160, height: 144), ink)
            draw("grandma", in: CGRect(x: 1146, y: 448, width: 72, height: 104), ink)
            bridge(ink)
            water(ink)
            sockets(ink)
            if map.little && map.stage >= 3 {
                let x = (size.width * (0.5 + 0.25 * sin(time * .pi / 10)) - map.origin.x) / map.scale
                let y = (size.height * 0.89 - map.origin.y) / map.scale
                draw("ducks", in: CGRect(x: x - 54, y: y - 22, width: 108, height: 44), ink)
            }
        }.allowsHitTesting(false)
    }

    private func draw(_ key: String, in box: CGRect, _ ink: GraphicsContext) {
        if let sprite = Self.sprites[key] { ink.draw(sprite, in: box) }
    }

    private func bridge(_ ink: GraphicsContext) {
        let little = map.little
        let cx = little ? 740.0 : 775.0, cy = little ? 919.0 : 770.0
        let r = little ? 299.0 : 280.0
        var body = Path()
        for n in 0...144 {
            let x = 398 + 724 * Double(n) / 144
            let d = x - (little ? 619.5 : 683.9)
            let radius = little ? 718.4 : 499.1
            let deck = (little ? 1063.4 : 789.1) - sqrt(max(0, radius * radius - d * d))
            let ring = little ? deck : cy - sqrt(max(0, 410 * 410 - (x - cx) * (x - cx))) - 6
            let p = CGPoint(x: x, y: min(deck, ring))
            if n == 0 { body.move(to: p) } else { body.addLine(to: p) }
        }
        let rail = body
        for n in (0...216).reversed() {
            let x = 398 + 724 * Double(n) / 216, d = x - cx
            let y = abs(d) < r ? min(790, cy - sqrt(r * r - d * d)) : 790
            body.addLine(to: CGPoint(x: x, y: y))
        }
        body.closeSubpath()
        var rock = ink
        rock.clip(to: body)
        for x in stride(from: 380, through: 1122, by: 190) {
            for y in stride(from: 270, through: 790, by: 190) {
                draw("stone", in: CGRect(x: x, y: y, width: 190, height: 190), rock)
            }
        }
        rock.fill(body, with: .linearGradient(Gradient(colors: [.orange.opacity(0.2), .brown.opacity(0.60)]),
                                              startPoint: CGPoint(x: 700, y: 300), endPoint: CGPoint(x: 700, y: 790)))
        if !little {
            var joints = Path()
            joints.addArc(center: CGPoint(x: cx, y: cy), radius: 410, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            for angle in stride(from: -81, through: 81, by: 18) {
                let a = Double(angle) * .pi / 180
                joints.move(to: CGPoint(x: cx + 280 * sin(a), y: cy - 280 * cos(a)))
                joints.addLine(to: CGPoint(x: cx + 410 * sin(a), y: cy - 410 * cos(a)))
            }
            rock.stroke(joints, with: .color(.brown.opacity(0.65)), lineWidth: 3)
        }
        ink.stroke(body, with: .color(.brown), lineWidth: 3)
        ink.stroke(rail, with: .color(.brown.opacity(0.7)), lineWidth: 11)
        ink.stroke(rail, with: .color(.yellow.opacity(0.40)), lineWidth: 4)
        for x in [421, 622, 887, 1030] {
            let d = Double(x) - (little ? 619.5 : 683.9)
            let r = little ? 718.4 : 499.1
            let y = (little ? 1063.4 : 789.1) - sqrt(max(0, r * r - d * d))
            draw("moss", in: CGRect(x: Double(x) - 36, y: y - 6, width: 78, height: 32), ink)
        }
    }

    private func water(_ ink: GraphicsContext) {
        let y = map.water
        let area = CGRect(x: 0, y: y, width: 1536, height: 2048)
        ink.fill(Path(area), with: .linearGradient(Gradient(colors: [.cyan.opacity(0.48), StoryGameStyle.teal.opacity(0.88)]),
                 startPoint: CGPoint(x: 720, y: y), endPoint: CGPoint(x: 720, y: y + 310)))
        var ripples = Path()
        for i in 0..<48 {
            let dx = calm ? 0 : sin(time * 2 + Double(i)) * 17
            let x = 270 + Double(i * 163 % 1020) + dx
            let row = y + Double(i * 37 % 300)
            ripples.move(to: CGPoint(x: x, y: row))
            ripples.addQuadCurve(to: CGPoint(x: x + 45, y: row), control: CGPoint(x: x + 22, y: row + 6))
        }
        ink.stroke(ripples, with: .color(.white.opacity(0.58)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    private func sockets(_ ink: GraphicsContext) {
        for i in map.slots.indices {
            guard i != map.stage || seated else { continue }
            let center = map.slots[i]
            let box = CGRect(x: center.x - 42, y: center.y - 42, width: 84, height: 84)
            let key = map.little ? (i == 5 ? 7 : i + 8) : i
            let shape = StoryBridgeStone(index: key).path(in: box)
            let placed = i < map.stage || i == map.stage && seated
            if placed {
                var tile = ink
                tile.clip(to: shape)
                draw("stone", in: box, tile)
                draw("blossom", in: box.insetBy(dx: 22, dy: 22), tile)
                ink.stroke(shape, with: .color(.brown), lineWidth: 2)
            } else if map.little && i != map.stage + 1 {
                ink.stroke(shape, with: .color(.brown), style: StrokeStyle(lineWidth: 2, dash: [5,6]))
            } else {
                ink.fill(shape, with: .color(.black.opacity(0.48)))
                ink.stroke(shape, with: .color(.brown), lineWidth: 3)
            }
        }
    }
}

/// Original bridge.js SHAPES polygons; the bridge is drawn in the shipping
/// game too, so the native piece and its matching hole share one exact path.
private struct StoryBridgeStone: Shape {
    let index: Int
    func path(in rect: CGRect) -> Path {
        let polygons: [[[Double]]] = [
            [[-0.5,-0.5],[-0.17,-0.5],[-0.17,0.17],[0.5,0.17],[0.5,0.5],[-0.5,0.5]],
            [[-0.5,-0.5],[0.5,-0.5],[0.5,-0.12],[0.17,-0.12],[0.17,0.5],[-0.17,0.5],[-0.17,-0.12],[-0.5,-0.12]],
            [[-0.44,-0.5],[-0.02,-0.5],[-0.02,0.04],[0.32,0.1],[0.5,0.28],[0.5,0.5],[-0.44,0.5]],
            [[-0.5,-0.17],[0.04,-0.17],[0.04,-0.5],[0.5,0],[0.04,0.5],[0.04,0.17],[-0.5,0.17]],
            [[-0.5,0.5],[-0.5,0.17],[-0.17,0.17],[-0.17,-0.17],[0.17,-0.17],[0.17,-0.5],[0.5,-0.5],[0.5,0.5]],
            [[0.17,-0.5],[0.5,-0.5],[0.5,0.5],[-0.5,0.5],[-0.5,0.02],[-0.17,0.02],[-0.17,0.17],[0.17,0.17]]
        ]
        var points: [CGPoint]
        if index == 8 { return Path(ellipseIn: rect) }
        if index == 9 { return Path(rect) }
        if index == 10 {
            points = [.init(x: 0, y: -0.5), .init(x: 0.5, y: 0.42), .init(x: -0.5, y: 0.42)]
        } else if index == 11 {
            points = (0..<10).map { i in
                let a = Double(i) * .pi / 5 - .pi / 2
                let r = i.isMultiple(of: 2) ? 0.50 : 0.23
                return CGPoint(x: r * cos(a), y: r * sin(a))
            }
        } else if index == 12 {
            var cut = Path()
            cut.move(to: CGPoint(x: rect.midX, y: rect.minY))
            cut.addCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control1: rect.origin, control2: CGPoint(x: rect.minX, y: rect.maxY))
            cut.addCurve(to: CGPoint(x: rect.midX, y: rect.minY), control1: CGPoint(x: rect.maxX + rect.width / 5, y: rect.maxY), control2: CGPoint(x: rect.maxX + rect.width / 5, y: rect.minY))
            return cut
        } else if index < polygons.count {
            points = polygons[index].map { CGPoint(x: $0[0], y: $0[1]) }
        } else if index == 6 {
            points = (0...24).map { i in
                let angle = Double(i) / 24 * .pi
                return CGPoint(x: 0.5 * cos(angle), y: -0.25 + 0.5 * sin(angle))
            }
        } else {
            let raw = (0..<40).map { i -> CGPoint in
                let t = Double(i) / 40 * .pi * 2
                return CGPoint(x: 16 * pow(sin(t), 3), y: -(13 * cos(t) - 5 * cos(2*t) - 2 * cos(3*t) - cos(4*t)))
            }
            let minX = raw.map(\.x).min() ?? -16, maxX = raw.map(\.x).max() ?? 16
            let minY = raw.map(\.y).min() ?? -16, maxY = raw.map(\.y).max() ?? 16
            points = raw.map { CGPoint(x: ($0.x - minX) / (maxX - minX) - 0.5, y: ($0.y - minY) / (maxY - minY) - 0.5) }
        }
        var path = Path()
        for (i, p) in points.enumerated() {
            let at = CGPoint(x: rect.midX + p.x * rect.width, y: rect.midY + p.y * rect.height)
            if i == 0 { path.move(to: at) } else { path.addLine(to: at) }
        }
        path.closeSubpath()
        return path
    }
}
