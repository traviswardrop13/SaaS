import SwiftUI

struct LiveStackBoard: View {
    let onLoss: () -> Void
    @Environment(\.arcadeRoundContext) private var round
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.mayPlayArcadeCue) private var allowCue
    @Environment(\.arcadeBuddy) private var buddy
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var cues = ArcadeCuePlayer()
    @State private var run = LiveStackRun()
    @State private var art: [String: UIImage] = [:]
    @GestureState private var touching = false
    @State private var pressed = false

    private var level: Int { round?.level ?? 1 }
    private var help: Double { power.slowing ? power.boostStrength : 0 }
    private var flight: Double { run.elapsed - (run.launched ?? -.infinity) }

    var body: some View {
        ArcadeRunSurface(game: .stack, playing: run.started, hearts: run.lives.hearts,
                         score: run.best, onLoss: onLoss, tick: step) {
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    Canvas { context, size in
                        drawWorkshop(&context, size: size)
                    }
                    floorProgress.padding(.top, 8)
                    Text(message)
                        .font(.system(size: min(23, geo.size.height * 0.045), weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: geo.size.width * 0.68)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.895)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($touching) { _, down, _ in down = true }
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        drop()
                    }
                    .onEnded { _ in pressed = false })
                .onChange(of: touching) { if !$0 { pressed = false } }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Drop block")
                .accessibilityValue("\(run.streak) in a row. \(run.goal(level: level) - run.floorCount) until launch.")
                .accessibilityHint("Activate to line up and drop a block.")
                .accessibilityAction { drop(aligned: true) }
                .accessibilityIdentifier("stacker-drop")
            }
        }
        .task { await cues.prepare() }
        .task(id: buddy) { await loadArtwork() }
    }

    private var message: String {
        if flight < 0.85 { return "Blast off!" }
        if run.missed && run.age < 0.9 { return "Try again!" }
        if run.isGold(level: level) { return "Land the gold!" }
        return power.slowing ? "Magnet on!" : "Tap to drop"
    }

    private var floorProgress: some View {
        HStack(spacing: 5) {
            ForEach(0..<run.goal(level: level), id: \.self) { i in
                let last = i == run.goal(level: level) - 1
                Image(systemName: last ? "star.fill" : "square.fill")
                    .font(.system(size: last ? 17 : 12, weight: .bold))
                    .foregroundStyle(last ? Color.yellow : Color.white.opacity(i < run.floorCount ? 1 : 0.30))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(.black.opacity(0.38), in: Capsule())
    }

    private func step(_ dt: Double, _ effect: NativeArcadePowerEffect) {
        run.tick(dt, speed: effect.speed, level: level)
    }

    private func drop(aligned: Bool = false) {
        guard scene == .active, power.speed > 0,
              let hit = run.drop(level: level, help: help, aligned: aligned) else { return }
        round?.record?.recordMove(qualifies: hit)
        let cue: ArcadeCue = !hit ? .bump : run.top.paint == "gold" ? .gold : .star((run.streak - 1) % 5)
        cues.play(cue, volume: power.effectsVolume, allowed: allowCue)
    }

    private func loadArtwork() async {
        let custom = buddy != "fox" && buddy != "echo"
        var names = ["stack-workshop-v2", "stack-rocket-v2"]
        if custom { names += ["stack-workshop-v3", "buddy-\(buddy)-rest", "buddy-\(buddy)-cheer"] }
        names += (LiveStackRun.colors + ["gold"]).map { "stack-block-\($0)-v2" }
        var images: [String: UIImage] = [:]
        for name in names {
            images[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(name).webp")
            guard !Task.isCancelled else { return }
        }
        art = images
    }

    private func drawWorkshop(_ context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height, table = h * 0.791
        let rest = art["buddy-\(buddy)-rest"]
        let background = rest != nil ? art["stack-workshop-v3"] : nil
        let bounds = CGRect(origin: .zero, size: size)
        if let image = background ?? art["stack-workshop-v2"] {
            context.draw(Image(uiImage: image), in: bounds)
        } else {
            context.fill(Path(bounds), with: .color(.indigo))
        }
        if background != nil, let rest {
            let side = min(w * 0.33, h * 0.24)
            let friend = flight < 0.8 && !reduceMotion ? art["buddy-\(buddy)-cheer"] ?? rest : rest
            context.draw(Image(uiImage: friend), in: CGRect(x: 0, y: table - side * 0.92, width: side, height: side))
        }

        let step = min(h * 0.049, w * 0.085)
        let topY = table - CGFloat(run.rows.count) * step
        let gap = min(h * 0.091, w * 0.14)
        let settle: Double = reduceMotion ? 1 : pow(min(1, run.age / 0.17), 2)
        let scroll: CGFloat = run.built > 7 && !run.missed ? (1 - settle) * step : 0
        var tower = context
        tower.clip(to: Path(CGRect(x: 0, y: 0, width: w, height: table)))
        for (i, row) in run.rows.enumerated() {
            let top = i == run.rows.count - 1 && !run.missed && run.started
            let shift = top ? (1 - settle) : 0
            let x = row.x + (run.releasedAt - row.x) * shift
            let y: CGFloat = table - CGFloat(run.rows.count - i) * step - scroll - gap * shift
            drawBlock(row, at: CGPoint(x: x * w, y: y), width: w, height: step, in: &tower)
        }
        if let cut = run.falling, !reduceMotion, run.age < 0.7, run.missed || run.age > 0.14 {
            let age = max(0, run.age - (run.missed ? 0 : 0.14))
            let dx = (cut.x < run.top.x ? -1.0 : 1.0) * age * 120
            let y: CGFloat = topY - (run.missed ? gap + step : 0) + age * age * h * 2.5
            var falling = context
            falling.opacity = 1 - run.age / 0.7
            falling.translateBy(x: cut.x * w + dx, y: y)
            falling.rotate(by: .radians(dx * 0.032))
            drawBlock(cut, at: .zero, width: w, height: step, in: &falling)
        }
        if run.ready {
            drawGuide(&context, width: w, topY: topY, gap: gap, step: step)
        }
        if !reduceMotion && flight < 1.4, let rocket = art["stack-rocket-v2"] {
            let side = min(w * 0.18, h * 0.14)
            let y: CGFloat = h * (0.63 - 0.58 * flight * flight)
            let x = w * 0.866
            for i in 0..<8 {
                let offset = CGFloat(i) * 6
                let puff = CGRect(x: x - 4 + sin(flight * 20 + offset) * 3, y: y + side * 1.4 + offset, width: 9, height: 10)
                context.fill(Path(ellipseIn: puff), with: .color(.yellow.opacity(0.78 - Double(i) * 0.1)))
            }
            context.draw(Image(uiImage: rocket), in: CGRect(x: x - side / 2, y: y, width: side, height: side * 1.5))
        }
    }

    private func drawGuide(_ context: inout GraphicsContext, width: CGFloat, topY: CGFloat,
                           gap: CGFloat, step: CGFloat) {
        let landed = run.canLand(help: help)
        let tint: Color = power.slowing ? .yellow : landed ? .mint : .white
        let mid = run.top.x * width, radius = run.reach(help: help) * width
        let window = CGRect(x: mid - radius, y: topY - gap + 3, width: radius * 2, height: gap - 3)
        context.fill(Path(roundedRect: window, cornerRadius: 7), with: .color(tint.opacity(landed ? 0.20 : 0.10)))
        let track = CGRect(x: mid - radius, y: topY - 5, width: radius * 2, height: 4)
        context.fill(Path(roundedRect: track, cornerRadius: 2), with: .color(tint))
        let moving = run.moving(level: level)
        let origin = CGPoint(x: moving.x * width, y: topY - gap - step)
        drawBlock(moving, at: origin, width: width, height: step, in: &context)
        var marker = context.resolve(Image(systemName: landed ? "checkmark.circle.fill" : "arrowtriangle.down.fill"))
        marker.shading = .color(tint)
        let side = min(24, gap * 0.65)
        context.draw(marker, in: CGRect(x: origin.x - side / 2, y: topY - gap + 2, width: side, height: side))
    }

    private func drawBlock(_ block: LiveStackRun.Block, at origin: CGPoint, width: CGFloat,
                           height: CGFloat, in context: inout GraphicsContext) {
        let length = width * block.width
        let rect = CGRect(x: origin.x - length / 2, y: origin.y, width: length, height: height + 1)
        if let image = art["stack-block-\(block.paint)-v2"] {
            context.draw(Image(uiImage: image), in: rect)
        } else {
            context.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(block.paint == "gold" ? .yellow : .orange))
        }
        if block.paint == "gold" {
            var star = context.resolve(Image(systemName: "star.fill"))
            star.shading = .color(.white)
            let side = height * 0.68
            context.draw(star, in: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
        }
    }
}
