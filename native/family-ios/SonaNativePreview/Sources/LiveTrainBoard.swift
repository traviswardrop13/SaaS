import SwiftUI

struct LiveTrainBoard: View {
    let onLoss: () -> Void
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.mayPlayArcadeCue) private var allowCue
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var cues = ArcadeCuePlayer()
    @State private var run = LiveTrainRun()
    @State private var passengerArt: [String: UIImage] = [:]
    @State private var friends = ["bunny", "cat", "lion", "penguin", "frog", "bee",
                                  "dino", "dragon", "octopus", "panda", "unicorn"].shuffled()
    @GestureState private var held = false
    @GestureState private var drag = CGSize.zero
    @State private var pressed = false

    private var active: Bool { scene == .active && power.speed > 0 && run.lives.hearts > 0 }
    private var help: Double { power.slowing ? power.boostStrength : 0 }
    private var arrived: Bool { run.state == .driving && run.inStation(help: help) }
    private var friend: String { friends[run.stops % friends.count] }
    private var departing: Bool { run.state == .departing }
    private var boarding: Bool { run.state == .boarding }
    private var ink: Color { Color(red: 0.09, green: 0.20, blue: 0.30) }

    var body: some View {
        ArcadeRunSurface(game: .train, playing: run.started, hearts: run.lives.hearts,
                         score: run.stops, onLoss: onLoss, tick: step) {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    let layout = Track(size: geo.size, progress: run.progress)
                    ZStack {
                        Canvas { context, _ in
                            draw(&context, track: layout)
                        }
                        if !departing { passenger(layout) }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
                control
            }
        }
        .task { await cues.prepare() }
        .task(id: friend) {
            let key = "buddy-\(friend)-rest"
            guard passengerArt[key] == nil else { return }
            let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(key).webp")
            if !Task.isCancelled { passengerArt[key] = image }
        }
        .onChange(of: active) { if !$0 { run.cancelDrive() } }
        .onDisappear { run.cancelDrive() }
    }

    private var prompt: String {
        switch run.state {
        case .waiting: return run.retry ? "Hold to try again" : "Hold to drive"
        case .driving: return arrived ? "Let go!" : "Hold until the flag"
        case .overshot: return "Let go to try again"
        case .boarding: return "Drag \(friend) aboard"
        case .departing: return "All aboard!"
        }
    }

    private var control: some View {
        Label(prompt, systemImage: boarding ? "arrow.up.circle.fill" :
              departing ? "checkmark.circle.fill" : arrived || run.state == .overshot ? "hand.raised.fill" : "tram.fill")
            .font(.system(.title3, design: .rounded).weight(.heavy))
            .foregroundStyle(arrived ? ink : Color.white)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(arrived ? Color.mint : ink, in: RoundedRectangle(cornerRadius: 22))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($held) { _, value, _ in value = true }
                .onChanged { _ in
                    guard active, !pressed else { return }
                    pressed = true
                    run.drive()
                }
                .onEnded { _ in
                    pressed = false
                    guard active else { run.cancelDrive(); return }
                    if run.brake(help: help) { play(.push) }
                })
            .onChange(of: held) { down in
                if !down { pressed = false; run.cancelDrive() }
            }
            .padding(.horizontal, 15).padding(.vertical, 9)
            .background(Color(red: 0.99, green: 0.97, blue: 0.89))
            .accessibilityHidden(boarding || departing)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Drive to station \(run.stops + 1)")
            .accessibilityHint("Activate to stop at the next station.")
            .accessibilityAction { if active { run.accessibleStop() } }
            .accessibilityIdentifier("meadow-train-drive")
    }

    private func passenger(_ track: Track) -> some View {
        let side = min(108, track.size.height * 0.23, track.size.width * 0.26)
        return Group {
            if let image = passengerArt["buddy-\(friend)-rest"] {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image("buddy-\(friend)").resizable().scaledToFit().clipShape(Circle())
            }
        }
            .frame(width: side, height: side)
            .frame(minWidth: 64, minHeight: 64)
            .shadow(color: .black.opacity(0.28), radius: 4, y: 4)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .updating($drag) { touch, offset, _ in
                    if active && boarding { offset = touch.translation }
                }
                .onEnded { touch in
                    guard active, boarding else { return }
                    let dx = track.home.x + touch.translation.width - track.door.x
                    let dy = track.home.y + touch.translation.height - track.door.y
                    board(distance: hypot(dx, dy), track: track)
                })
            .allowsHitTesting(boarding)
            .accessibilityElement(children: .ignore)
            .accessibilityHidden(!boarding)
            .accessibilityLabel("Help \(friend) board the train")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if active { board(distance: 0, track: track) } }
            .accessibilityIdentifier("meadow-train-passenger")
            .position(track.home)
            .offset(drag)
    }

    private func step(_ dt: Double, _ effect: NativeArcadePowerEffect) {
        let wasInside = arrived
        let boost = effect.slowing ? effect.boostStrength : 0
        if run.tick(dt, speed: effect.speed, help: boost) {
            play(.bump)
        } else if !wasInside && arrived {
            play(.lane)
        }
    }

    private func board(distance: Double, track: Track) {
        if run.board(distance: distance, trainWidth: track.width, help: help) {
            play(run.stops.isMultiple(of: 5) ? .gold : .star((run.stops - 1) % 5))
        }
    }

    private func play(_ cue: ArcadeCue) {
        cues.play(cue, volume: power.effectsVolume, allowed: allowCue)
    }

    /// The same door and station coordinates drive the artwork and the hit test.
    private struct Track {
        let size: CGSize
        let width: CGFloat
        let engine: CGPoint
        let door: CGPoint
        let home: CGPoint

        init(size: CGSize, progress: Double) {
            self.size = size
            width = min(size.width * 0.965, size.height * 1.08)
            engine = CGPoint(x: size.width / 2, y: size.height * 0.40)
            door = CGPoint(x: engine.x + width * 0.022, y: engine.y)
            let delta = LiveTrainRun.station - progress
            home = CGPoint(x: door.x + min(0.32, delta * 0.50) * size.width, y: size.height * 0.80)
        }
    }

    private func draw(_ context: inout GraphicsContext, track: Track) {
        let size = track.size, w = size.width, h = size.height
        guard w > 0, h > 54 else { return }
        // Use two mirrored stretches of meadow for a continuous horizon.
        let landscape = max(w, h * 2.35)
        let offset: CGFloat = reduceMotion ? 0 : (run.distance * w * 0.34).truncatingRemainder(dividingBy: landscape * 2)
        for i in 0...2 {
            let left = CGFloat(i) * landscape - offset
            guard left <= w, left + landscape >= 0 else { continue }
            var tile = context
            if i == 1 {
                tile.translateBy(x: 2 * left + landscape, y: 0)
                tile.scaleBy(x: -1, y: 1)
            }
            tile.draw(Image("meadow-train-bg"), in: CGRect(x: left, y: 0, width: landscape + 1, height: h))
        }
        let sky = [Color.clear, .orange.opacity(0.18), .indigo.opacity(0.25), .pink.opacity(0.12)]
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(sky[(run.stops / 3) % sky.count]))
        drawGauge(&context, size: size)
        drawEngine(&context, track: track)
        if departing {
            var symbol = context.resolve(Image(systemName: "star.fill"))
            symbol.shading = .color(.yellow)
            let lift: CGFloat = reduceMotion ? 0 : run.departure * 64
            for i in -1...1 {
                let x = track.home.x + CGFloat(i) * 40
                let y = track.home.y - lift + CGFloat(abs(i)) * 8
                context.draw(symbol, in: CGRect(x: x - 16, y: y - 16, width: 32, height: 32))
            }
        } else {
            let platform = CGRect(x: track.home.x - w * 0.17, y: track.home.y + h * 0.091, width: w * 0.34, height: 14)
            let plank = Path(roundedRect: platform, cornerRadius: 6)
            context.fill(plank, with: .color(.brown))
            context.stroke(plank, with: .color(.white.opacity(0.85)), lineWidth: 2)
            if boarding { drawDoor(&context, track: track) }
        }
    }

    private func drawGauge(_ context: inout GraphicsContext, size: CGSize) {
        let span = size.width * 0.79, left = (size.width - span) / 2
        let y = size.height * 0.10
        let height = min(38, size.height * 0.115)
        let bar = CGRect(x: left - height / 2, y: y - height / 2, width: span + height, height: height)
        let track = Path(roundedRect: bar, cornerRadius: height / 2)
        context.fill(track, with: .color(ink))
        context.stroke(track, with: .color(.white.opacity(0.95)), lineWidth: 3)
        let station = left + LiveTrainRun.station * span
        let radius = run.radius(help: help) * span
        let zone = CGRect(x: station - radius, y: bar.minY + 3, width: radius * 2, height: height - 6)
        let stop = Path(roundedRect: zone, cornerRadius: 9)
        context.fill(stop, with: .color(.mint))
        if power.slowing { context.stroke(stop, with: .color(.yellow), lineWidth: 3) }
        var flag = context.resolve(Image(systemName: "flag.fill"))
        flag.shading = .color(ink)
        context.draw(flag, at: CGPoint(x: station, y: y))

        let side = min(33, height - 3)
        let center = left + span * run.progress
        let stamp = CGRect(x: center - side / 2, y: y - side / 2, width: side, height: side)
        context.fill(Path(ellipseIn: stamp), with: .color(.white))
        let icon = arrived || boarding || departing ? "checkmark" : "tram.fill"
        var engine = context.resolve(Image(systemName: icon))
        engine.shading = .color(ink)
        context.draw(engine, in: stamp.insetBy(dx: side * 0.20, dy: side * 0.20))
    }

    private func drawEngine(_ context: inout GraphicsContext, track: Track) {
        let width = track.width, x = track.engine.x, y = track.engine.y
        let railY = y + width * 0.155
        let phase: CGFloat = reduceMotion ? 0 : (run.distance * track.size.width).truncatingRemainder(dividingBy: 18)
        var rail = Path()
        rail.move(to: CGPoint(x: -20, y: railY))
        rail.addLine(to: CGPoint(x: track.size.width + 20, y: railY))
        context.stroke(rail, with: .color(.brown), style: StrokeStyle(lineWidth: 16, dash: [10, 8], dashPhase: phase))
        context.stroke(rail, with: .color(ink), lineWidth: 5)

        let window = CGRect(x: x - width * 0.406, y: y - width * 0.067, width: width * 0.305, height: width * 0.102)
        context.fill(Path(window), with: .color(.cyan.opacity(0.4)))
        let count = min(5, run.stops)
        for i in 0..<count {
            let name = friends[(run.stops - count + i) % friends.count]
            let center = x + width * (-0.373 + CGFloat(i) * 0.058)
            let rect = CGRect(x: center - width * 0.037, y: y - width * 0.046, width: width * 0.074, height: width * 0.074)
            if let image = passengerArt["buddy-\(name)-rest"] {
                context.draw(Image(uiImage: image), in: rect)
            } else {
                var seat = context
                seat.clip(to: Path(ellipseIn: rect))
                seat.draw(Image("buddy-\(name)"), in: rect)
            }
        }
        let frame = CGRect(x: x - width / 2, y: y - width * 0.2, width: width, height: width * 0.4)
        context.draw(Image("meadow-train"), in: frame)
        if run.state == .driving && !reduceMotion {
            for i in 0..<3 {
                let age = (run.distance * 3 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let side: CGFloat = width * (0.022 + age * 0.07)
                let puff = CGRect(x: x + width * (0.39 - age * 0.17), y: y - width * (0.20 + age * 0.075),
                                  width: side, height: side)
                context.fill(Path(ellipseIn: puff), with: .color(.white.opacity(0.85 * (1 - age))))
            }
        }
    }

    private func drawDoor(_ context: inout GraphicsContext, track: Track) {
        let radius = run.doorRadius(trainWidth: track.width, help: help)
        let rect = CGRect(x: track.door.x - radius, y: track.door.y - radius, width: 2 * radius, height: 2 * radius)
        let dx = track.home.x + drag.width - track.door.x
        let dy = track.home.y + drag.height - track.door.y
        let inside = hypot(dx, dy) <= radius
        var trail = Path()
        trail.move(to: track.home)
        trail.addLine(to: track.door)
        context.stroke(trail, with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 10]))
        context.fill(Path(ellipseIn: rect), with: .color(ink.opacity(0.58)))
        context.stroke(Path(ellipseIn: rect), with: .color(inside ? .mint : .yellow), lineWidth: 4)
        var arrow = context.resolve(Image(systemName: inside ? "checkmark" : "arrow.up.circle.fill"))
        arrow.shading = .color(.white)
        context.draw(arrow, in: rect.insetBy(dx: radius * 0.56, dy: radius * 0.56))
    }
}
