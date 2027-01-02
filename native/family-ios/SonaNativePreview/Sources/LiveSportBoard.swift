import SwiftUI

/// The court owns the ball and gestures. ArcadeRunSurface owns the clock,
/// score display, listener and finish so each run has just one of each.
struct LiveSportBoard: View {
    let soccer: Bool
    let onLoss: () -> Void
    @Environment(\.arcadeRoundContext) private var round
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.mayPlayArcadeCue) private var allowed
    @Environment(\.arcadeBuddy) private var buddy
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @StateObject private var cues = ArcadeCuePlayer()
    @State private var run: LiveSportRun
    @State private var started = false
    @State private var sportArt: [String: UIImage] = [:]
    @GestureState private var held: CGSize?
    private var active: Bool { phase == .active && power.speed > 0 }

    init(soccer: Bool, onLoss: @escaping () -> Void) {
        self.soccer = soccer
        self.onLoss = onLoss
        _run = State(initialValue: LiveSportRun(soccer: soccer))
    }

    var body: some View {
        ArcadeRunSurface(game: soccer ? .soccer : .hoops, playing: run.playing,
                         hearts: run.hearts, score: run.score, onLoss: onLoss, tick: step) {
            GeometryReader { room in
                let camera = SportCamera(size: room.size, soccer: soccer, live: true)
                field(camera)
                    .contentShape(Rectangle())
                    .gesture(aim(camera))
                    .id(active)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(soccer ? "Kick past Bo" : "Shoot a basket")
                    .accessibilityValue(guidance)
                    .accessibilityHint("Double tap to shoot straight or choose a side with Actions.")
                    .accessibilityAction { launch(0, from: camera.home) }
                    .accessibilityAction(named: soccer ? "Kick left" : "Shoot left") {
                        launch(soccer ? -1.6 : -0.67, from: camera.home)
                    }
                    .accessibilityAction(named: soccer ? "Kick right" : "Shoot right") {
                        launch(soccer ? 1.6 : 0.67, from: camera.home)
                    }
            }
        }
        .onAppear {
            guard !started else { return }
            run = LiveSportRun(soccer: soccer, level: round?.level ?? 1, hearts: startingHearts)
            started = true
        }
        .task { await cues.prepare() }
        .task(id: buddy) {
            let names = soccer ? ["soccer-stadium", "soccer-keeper", "soccer-ball"]
                               : ["hoops-gym", "hoops-floor", "hoops-board", "ball"]
            let fans = ["echo-welcome", "echo-cheer", "buddy-\(buddy)-rest", "buddy-\(buddy)-cheer"]
            var images = [String: UIImage]()
            for key in names + fans {
                let folder = names.contains(key) ? "game/" : ""
                let path = "/assets/crafted/\(folder)\(key).webp"
                images[key] = try? await NativeArtworkLoader.shared.image(path: path)
                guard !Task.isCancelled else { return }
            }
            sportArt = images
        }
    }

    private var guidance: String {
        if !run.match.feedback.isEmpty { return run.match.feedback }
        guard run.ready else { return "Ball in play" }
        if soccer { return run.match.openSide < 0 ? "Left side open" : "Right side open" }
        let offset = run.match.target
        return offset < -0.32 ? "Hoop on the left" : offset > 0.32 ? "Hoop on the right" : "Hoop in the middle"
    }

    private func field(_ camera: SportCamera) -> some View {
        let scene = SportScene(match: run.match, camera: camera, art: sportArt, buddy: buddy,
                               held: held, powered: power.slowing, reduced: reduced)
        let guide = LiveSportGuide(run: run, scene: scene, strength: power.boostStrength)
        return Canvas { context, _ in
            scene.draw(context)
            guide.draw(context)
        }
        .background(soccer ? Color(red: 0.75, green: 0.90, blue: 0.98) : Color(red: 0.95, green: 0.82, blue: 0.66))
        .clipped()
    }

    private func aim(_ camera: SportCamera) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($held) { drag, value, _ in
                guard active, run.ready, camera.canAim(from: drag.startLocation) else { return }
                value = drag.translation
            }
            .onEnded { drag in
                guard let aim = camera.liveAim(from: drag.startLocation, delta: drag.translation) else { return }
                launch(aim, from: camera.held(drag.translation), lift: camera.lift(drag.translation))
            }
    }

    private func launch(_ aim: Double, from start: SIMD3<Double>, lift: Double = 1) {
        guard active, run.shoot(aim: aim, from: start, assisted: power.slowing,
                                lift: lift, strength: power.boostStrength) else { return }
        // A throw is silent; the basket makes the sound.
        if soccer { cues.play(.push, volume: power.effectsVolume, allowed: allowed) }
    }

    private func step(_ dt: Double, _ power: NativeArcadePowerEffect) {
        guard let outcome = run.step(dt, speed: power.speed) else { return }
        cues.play(outcome == .scored ? .star(min(4, run.score - 1)) : .bump,
                  volume: power.effectsVolume, allowed: allowed)
    }
}

private struct LiveSportGuide {
    let run: LiveSportRun
    let scene: SportScene
    let strength: Double
    private var camera: SportCamera { scene.camera }
    private var soccer: Bool { camera.soccer }
    private var size: CGSize { camera.size }
    private var gold: Color { Color(red: 1, green: 0.82, blue: 0.22) }
    private var ink: Color { Color(red: 0.04, green: 0.13, blue: 0.23) }
    private var accent: Color { scene.powered ? gold : Color(red: 0.45, green: 1, blue: 0.86) }
    private var time: Double { scene.reduced ? 0 : run.match.age }

    private func disk(_ position: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: position.x - radius, y: position.y - radius, width: radius * 2, height: radius * 2))
    }

    func draw(_ c: GraphicsContext) {
        guard size.width > 1, size.height > 1 else { return }
        if run.match.phase == .flying && !scene.reduced {
            let trail = run.trail.dropLast(2)
            for (i, b) in trail.enumerated() {
                let f = Double(i + 1) / Double(trail.count)
                let (point, scale) = camera.project(b.x, b.y, b.z)
                let glow = run.match.assisted ? gold : Color.white
                c.fill(disk(point, scale * 0.06 * f), with: .color(glow.opacity(f * 0.56)))
            }
        }
        guard run.ready else { return }
        let target = camera.aimPoint(soccer ? run.match.openSide : run.match.target)
        let (home, scale) = camera.project(0, camera.home.y, camera.home.z)
        let radius = scale * (soccer ? 0.11 : 0.12)
        marker(c, at: target)
        if let drag = scene.held {
            let dots = run.guide(camera: camera, delta: drag, assisted: scene.powered, strength: strength)
            for point in dots {
                c.fill(disk(point, 4.5), with: .color(ink.opacity(0.55)))
                c.fill(disk(point, 3), with: .color(scene.powered ? gold : .white))
            }
            if let end = dots.last { c.stroke(disk(end, 8), with: .color(accent), lineWidth: 2.5) }
        } else {
            arrows(c, ball: home, radius: radius, target: target)
            let y = size.height - home.y - radius > 44 ? size.height - 23 : home.y - radius - 62
            caption(c, at: y)
        }
    }

    private func marker(_ c: GraphicsContext, at point: CGPoint) {
        let wave = (sin(time * 4) + 1) * 0.5
        let scale = camera.project(0, soccer ? 0.8 : 3.05, soccer ? 6.3 : 2.7).scale
        let width = (soccer ? min(46, scale * 0.66) : scale * 0.78) * (1 + 0.09 * wave)
        let height = soccer ? width : width * 0.40
        let rect = CGRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height)
        let ring = Path(ellipseIn: rect)
        c.stroke(ring, with: .color(ink.opacity(0.4)), lineWidth: 5)
        c.stroke(ring, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round,
                 dash: [5, 5], dashPhase: -time * 8))
        if soccer {
            c.fill(ring, with: .color(ink.opacity(0.58)))
            let star = Text("★").font(.system(size: width * 0.64, weight: .heavy)).foregroundColor(accent)
            c.draw(star, at: point)
        }
    }

    private func arrows(_ c: GraphicsContext, ball: CGPoint, radius: CGFloat, target: CGPoint) {
        let angle = atan2(target.x - ball.x, ball.y - target.y)
        var arrows = c
        if scene.powered { c.stroke(disk(ball, radius + 5), with: .color(gold), lineWidth: 3) }
        arrows.translateBy(x: ball.x, y: ball.y)
        arrows.rotate(by: .radians(angle))
        for i in 0..<2 {
            let y = -(radius + 18 + CGFloat(i) * 10 + sin(time * 4) * 3)
            var p = Path()
            p.addLines([CGPoint(x: -10, y: y + 6), CGPoint(x: 0, y: y), CGPoint(x: 10, y: y + 6)])
            arrows.stroke(p, with: .color(ink.opacity(0.45)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            arrows.stroke(p, with: .color(i == 0 ? .white : accent), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
    }

    private func caption(_ c: GraphicsContext, at y: CGFloat) {
        let prompt = scene.powered ? (soccer ? "Curve kick!" : "Magnet shot!") :
            (soccer ? "Swipe past Bo" : "Swipe at the hoop")
        let label = Text(prompt).font(.system(size: min(17, size.width * 0.05), weight: .heavy, design: .rounded))
            .foregroundColor(scene.powered ? gold : .white)
        let content = c.resolve(label)
        let width = content.measure(in: size).width + 32
        let rect = CGRect(x: (size.width - width) * 0.5, y: y - 16, width: width, height: 32)
        let capsule = Path(roundedRect: rect, cornerRadius: 16)
        c.fill(capsule, with: .color(ink.opacity(0.9)))
        c.stroke(capsule, with: .color(accent.opacity(0.85)), lineWidth: 1.5)
        c.draw(content, at: CGPoint(x: rect.midX, y: rect.midY))
    }
}
