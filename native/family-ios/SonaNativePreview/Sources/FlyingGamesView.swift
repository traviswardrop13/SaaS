import SwiftUI
import SpriteKit
import UIKit

enum FlyingGame {
    case glide
    case rise

    var title: String { self == .glide ? "Flappy Glide" : "Rise Up" }
    var instruction: String {
        self == .glide ? "Tap to float through the gaps." : "Tap a block or drag the shield to push it away."
    }
    var balloonAsset: String { self == .glide ? "flying-glide-balloon" : "flying-rise-balloon" }
}

/// What Rise Up's balloon climbs past, by how high it is.
enum RiseSight: String, CaseIterable {
    case cloud = "game/cloud", balloon = "balloon-craft", bee = "buddy-bee-cheer"
    case mint = "game/rocket-planet-mint-v1", ring = "game/space-planet-ring"
    case purple = "game/rocket-planet-lavender-v1", rocket = "game/rocket-ship"

    static func seen(in zone: Int) -> [RiseSight] {
        switch zone {
        case 0: return [.cloud, .bee, .cloud, .balloon]
        case 1: return [.balloon, .cloud, .bee, .cloud]
        default: return [.mint, .rocket, .ring, .purple]
        }
    }

    /// Share of the board's width.
    var width: CGFloat {
        switch self {
        case .cloud: return 0.32
        case .balloon, .ring: return 0.27
        case .mint, .purple: return 0.20
        case .bee: return 0.17
        case .rocket: return 0.13
        }
    }
}

struct FlyingGamesView: View {
    let game: FlyingGame
    let onLifeLost: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arcadeBuddy) private var arcadeBuddy
    @Environment(\.mayPlayArcadeCue) private var mayPlayCue
    @StateObject private var round: FlyingRound
    @StateObject private var cues = ArcadeCuePlayer()

    init(game: FlyingGame, stage: Int = 0, onLifeLost: (() -> Void)? = nil,
         onRoundFinished: @escaping () -> Void = {}) {
        self.game = game
        self.onLifeLost = onLifeLost
        _round = StateObject(wrappedValue: FlyingRound(game: game))
    }

    private var score: Int { game == .glide ? round.bestStreak : round.progress }

    private let cream = Color(red: 1, green: 0.98, blue: 0.92)

    private func bounds(_ update: @escaping (CGRect) -> Void) -> some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .global)
            Color.clear.onAppear { update(frame) }.onChange(of: frame, perform: update)
        }
    }

    @ViewBuilder private var interactiveScene: some View {
        let board = SpriteView(scene: round.scene)
            .background(bounds { round.scene.boardFrame = $0 })
            .ignoresSafeArea()
            .accessibilityLabel(game.title + ". " + game.instruction)
            .accessibilityIdentifier(game == .glide ? "nativeGlideBoard" : "nativeRiseBoard")
        if game == .rise {
            board
                .accessibilityHint("Double-tap to center the shield. Use Push left or Push right to sweep.")
                .accessibilityAction { round.scene.centerShield() }
                .accessibilityAction(named: Text("Push left")) { round.scene.sweep(-1) }
                .accessibilityAction(named: Text("Push right")) { round.scene.sweep(1) }
        } else {
            board.accessibilityAction { round.scene.beginInput() }
        }
    }

    var body: some View {
        ZStack {
            interactiveScene
            ArcadeSlowGlow(on: power.slowing && round.phase == .playing, reduceMotion: reduceMotion)

            VStack {
                HStack(spacing: 8) {
                    ArcadeLeaveButton(fill: cream, identifier: "nativeFlyingClose", close: close)

                    HStack(spacing: 3) {
                        Image(game == .glide ? "flying-star" : "flying-block-purple")
                            .resizable().scaledToFit().frame(width: 24, height: 24)
                            .background(bounds { round.scene.counterFrame = $0 })
                            .accessibilityHidden(true)
                        Text("\(game == .glide ? round.stars : round.progress)")
                            .font(.system(size: 18, weight: .heavy, design: .rounded)).monospacedDigit()
                            .accessibilityLabel(game == .glide ? "\(round.stars) stars collected" : "\(round.progress) blocks moved")
                            .accessibilityIdentifier("nativeFlyingCount")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 44)
                    .background(cream, in: RoundedRectangle(cornerRadius: 17))
                    .allowsHitTesting(false)

                    NativeArcadeHearts(count: round.hearts)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(cream, in: Capsule())
                        .allowsHitTesting(false)

                    if game == .glide {
                        Text("\(round.streak) in a row")
                            .monospacedDigit()
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(minWidth: 60, maxWidth: 110)
                            .padding(.horizontal, 7)
                            .frame(height: 44)
                            .background(cream, in: RoundedRectangle(cornerRadius: 17))
                            .accessibilityLabel("\(round.streak) clean gaps in a row")
                            .allowsHitTesting(false)
                    }
                }
                .shadow(color: .black.opacity(0.16), radius: 1, y: 3)
                ArcadeBannerSlot()
                if round.phase == .ready {
                    VStack(spacing: 4) {
                        Text(game.title)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .accessibilityIdentifier("nativeFlyingTitle")
                        Text(game == .glide ? "Tap to catch the star!" : "Tap or drag to move the shield!")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(cream, in: RoundedRectangle(cornerRadius: 21))
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 3)
                    .allowsHitTesting(false)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 20)
            .foregroundStyle(Color(red: 0.20, green: 0.17, blue: 0.15))

        }
        .onAppear {
            round.scene.configure(level: arcadeRound?.level ?? 1, record: arcadeRound?.record)
            round.scene.configureBuddy(arcadeBuddy)
            round.scene.reduceMotion = reduceMotion
            let scene = round.scene, player = cues, allowed = mayPlayCue
            scene.onCue = { [weak scene, weak player] cue in
                player?.play(cue, volume: scene?.power.effectsVolume, allowed: allowed)
            }
            round.scene.resetClock()
            round.scene.power = power
            round.scene.isPaused = scenePhase != .active || power.speed <= 0
            if round.phase == .ready { round.start(hearts: startingHearts) }
        }
        .task { await cues.prepare() }
        // Load every picture before the first move. Reading one from storage in
        // the middle of a run holds up the frame it first appears in.
        .task { await round.scene.preload() }
        .task {
            guard game == .rise else { return }
            for sky in ["rise-clouds", "rise-stars"] {
                guard let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(sky).webp"),
                      !Task.isCancelled else { return }
                round.scene.installSky(SKTexture(image: image))
            }
            for sight in RiseSight.allCases {
                guard let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(sight.rawValue).webp") else { continue }
                guard !Task.isCancelled else { return }
                round.scene.install(sight, texture: SKTexture(image: image))
            }
        }
        .onDisappear { round.scene.isPaused = true }
        .onChange(of: scenePhase) { phase in
            round.scene.isPaused = phase != .active || power.speed <= 0
            round.scene.resetClock()
        }
        .onChange(of: reduceMotion) { round.scene.reduceMotion = $0 }
        .onChange(of: power) { current in
            round.scene.power = current
            round.scene.isPaused = scenePhase != .active || current.speed <= 0 || round.phase == .ended
        }
        .onChange(of: round.phase) { phase in
            if phase == .ended { onLifeLost?() }
        }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: round.phase == .playing, hearts: round.hearts, score: score))
    }

    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }

}

private enum FlyingPhase {
    case ready, playing, ended
}

private final class FlyingRound: ObservableObject {
    @Published var phase: FlyingPhase = .ready
    @Published var progress = 0
    @Published var streak = 0
    @Published var bestStreak = 0
    @Published var stars = 0
    @Published var hearts = 3
    let scene: FlyingScene

    init(game: FlyingGame) {
        scene = FlyingScene(game: game)
        scene.onLaunch = { [weak self] in self?.phase = .playing }
        scene.onStar = { [weak self] value in
            self?.stars += value
        }
        scene.onProgress = { [weak self] count in
            self?.progress = count
        }
        scene.onStreak = { [weak self] current in
            guard let self else { return }
            self.streak = current
            self.bestStreak = max(self.bestStreak, current)
        }
        scene.onHearts = { [weak self] count in self?.hearts = count }
        scene.onStop = { [weak self] in self?.phase = .ended }
    }

    func start(hearts initialHearts: Int) {
        phase = .ready
        stars = 0
        streak = 0
        bestStreak = 0
        progress = 0
        hearts = initialHearts
        scene.prepareLaunch(hearts: initialHearts)
    }

}

private final class FlyingScene: SKScene {
    private struct Gate {
        let node: SKNode
        let index: Int
        let lower: CGRect
        let upper: CGRect
        let middle: CGFloat
        let star: SKSpriteNode
        let gold: Bool
        var crossed = false
        var hit = false
    }

    private struct Block {
        let node: SKSpriteNode
        let radius: CGFloat
        var velocity: CGVector
        var pushed = false
    }

    var onLaunch: (() -> Void)?
    var onStar: ((Int) -> Void)?
    var onProgress: ((Int) -> Void)?
    var onHearts: ((Int) -> Void)?
    var onStreak: ((Int) -> Void)?
    var onStop: (() -> Void)?
    var onCue: ((ArcadeCue) -> Void)?
    var reduceMotion = false
    var boardFrame = CGRect.zero
    var counterFrame = CGRect.zero
    var power = NativeArcadePowerEffect() {
        didSet {
            if (oldValue.speed <= 0) != (power.speed <= 0) { resetClock() }
        }
    }
    private let game: FlyingGame
    private var level = 1
    private var streak = 0
    private var starRun = 0
    private var record: NativeArcadeRoundRecord?
    private let world = SKNode()
    private let background: SKSpriteNode
    private let balloon: SKSpriteNode
    private let shield = SKSpriteNode(imageNamed: "flying-shield")
    private let shieldRadius: CGFloat = 32
    private var skyTextures: [SKTexture] = []
    private var skyIndex = 0
    private let nextSky = SKSpriteNode()
    private let sights = SKNode()
    private var sightTextures: [RiseSight: SKTexture] = [:]
    private var nextSight: TimeInterval = 1
    private var sightCount = 0
    private var gates: [Gate] = []
    private var blocks: [Block] = []
    private var playing = false
    private var awaitingInput = false
    private var progress = 0
    private var hearts = 3
    private var previousTime: TimeInterval?
    private var elapsed: TimeInterval = 0
    private var activeTime: TimeInterval = 0
    private var nextSpawn: TimeInterval = 0
    private var invulnerableUntil: TimeInterval = 0
    private var verticalSpeed: CGFloat = 0
    private var activeTouch: UITouch?
    private var spawned = 0
    private var groups = 0
    private var safeNext = false
    private let passenger = SKCropNode()

    init(game: FlyingGame) {
        self.game = game
        background = SKSpriteNode(imageNamed: game == .glide ? "flying-glide-bg" : "flying-rise-bg")
        balloon = SKSpriteNode(imageNamed: game.balloonAsset)
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        backgroundColor = .init(red: 0.78, green: 0.91, blue: 0.96, alpha: 1)
    }

    required init?(coder: NSCoder) { fatalError("FlyingScene is created in code.") }

    override func didMove(to view: SKView) {
        guard background.parent == nil else { return }
        background.zPosition = -20
        balloon.zPosition = 8
        shield.zPosition = 12
        addChild(background)
        addChild(world)
        addChild(balloon)
        if game == .glide {
            passenger.maskNode = SKShapeNode(circleOfRadius: 13)
            (passenger.maskNode as? SKShapeNode)?.fillColor = .white
            passenger.position.y = -22
            passenger.zPosition = -1
            balloon.addChild(passenger)
        }
        if game == .rise {
            if let texture = background.texture { skyTextures.insert(texture, at: 0) }
            nextSky.zPosition = -19
            nextSky.alpha = 0
            addChild(nextSky)
            sights.zPosition = -10
            addChild(sights)
            addChild(shield)
        }
        layoutBoard()
    }

    override func didChangeSize(_ old: CGSize) {
        let lastY = balloon.position.y, lastShield = shield.position
        layoutBoard()
        guard playing, old.width > 0, old.height > 0, size.width > 0, size.height > 0 else { return }
        let sx = size.width / old.width, sy = size.height / old.height
        // Resize objects as a single world. Keep each gate's hit, star and passage
        // flags, and rebuild its beam shapes to match the new flight corridor.
        if game == .glide {
            balloon.position.y = max(floorY, min(ceilingY, lastY * sy))
            for i in gates.indices {
                let oldGate = gates[i]
                var gate = makeGate(index: oldGate.index)
                gate.node.position.x = oldGate.node.position.x * sx
                gate.crossed = oldGate.crossed
                gate.hit = oldGate.hit
                if oldGate.star.parent == nil { gate.star.removeFromParent() }
                oldGate.node.removeFromParent()
                gates[i] = gate
            }
        } else {
            for block in blocks {
                block.node.position.x *= sx
                block.node.position.y *= sy
            }
            shield.position.x = max(36, min(size.width - 36, lastShield.x * sx))
            shield.position.y = max(balloon.position.y + 72, min(size.height - 110, lastShield.y * sy))
        }
        resetClock()
        invulnerableUntil = activeTime + 1.5
    }

    func configureBuddy(_ name: String) {
        guard game == .glide else { return }
        let portrait = SKSpriteNode(imageNamed: "buddy-\(name)")
        portrait.size = CGSize(width: 26, height: 26)
        passenger.removeAllChildren()
        passenger.addChild(portrait)
    }

    /// Held for the whole run, so the pictures stay ready.
    private var ready: [SKTexture] = []
    func preload() async {
        guard ready.isEmpty else { return }
        let names = game == .glide
            ? ["flying-beam", "flying-star", "flying-cloud"]
            : ["flying-block-bumpy", "flying-block-yellow", "flying-block-purple", "flying-star", "flying-cloud"]
        ready = names.map { SKTexture(imageNamed: $0) }
        await SKTexture.preload(ready)
    }

    func installSky(_ texture: SKTexture) {
        guard skyTextures.count < 3 else { return }
        skyTextures.append(texture)
    }

    private func layoutSky() {
        let skyHeight = size.height * (game == .rise ? 1.3 : 1)
        for layer in [background, nextSky] {
            guard let original = layer.texture?.size() else { continue }
            let scale = max(size.width / max(1, original.width), skyHeight / max(1, original.height))
            layer.size = CGSize(width: original.width * scale, height: original.height * scale)
            layer.position = CGPoint(x: size.width / 2, y: skyHeight / 2)
        }
    }

    private func scrollSky() {
        let period = 32.0
        let phase = elapsed.truncatingRemainder(dividingBy: period) / period
        if skyTextures.count == 3 {
            // The balloon only ever goes up: garden, clouds, then the stars.
            let zone = min(2, Int(elapsed / period))
            if zone != skyIndex || nextSky.texture == nil {
                skyIndex = zone
                background.texture = skyTextures[zone]
                nextSky.texture = skyTextures[min(2, zone + 1)]
                layoutSky()
                if elapsed > 1 { cheer(zone == 1 ? "Up in the clouds!" : "Hello, stars!") }
            }
            nextSky.alpha = max(0, (phase - 0.88) / 0.12)
        }
        let shift = reduceMotion ? 0.5 : phase
        background.position.y = size.height * (0.65 - 0.30 * shift)
        nextSky.position.y = size.height * (reduceMotion ? 0.5 : 0.65)
    }

    func install(_ sight: RiseSight, texture: SKTexture) { sightTextures[sight] = texture }

    /// Friends and planets the balloon climbs past. They are scenery: smaller
    /// and paler than play, at the sides, behind everything a child can hit,
    /// and slower than the blocks. Saying the sound slows them too.
    private func passSights(_ seconds: CGFloat) {
        guard !reduceMotion else { sights.removeAllChildren(); return }
        for sight in sights.children {
            sight.position.y -= fallSpeed * 0.42 * seconds
            if sight.position.y < -90 { sight.removeFromParent() }
        }
        guard elapsed >= nextSight else { return }
        nextSight = elapsed + 2.4
        let here = RiseSight.seen(in: min(2, Int(elapsed / 32))).filter { sightTextures[$0] != nil }
        guard !here.isEmpty else { return }
        let sight = here[sightCount % here.count]
        guard let texture = sightTextures[sight] else { return }
        let shape = texture.size(), left = sightCount.isMultiple(of: 2)
        sightCount += 1
        let width = min(130, size.width * sight.width)
        let node = SKSpriteNode(texture: texture, size: CGSize(width: width, height: width * shape.height / max(1, shape.width)))
        node.alpha = 0.82
        node.position = CGPoint(x: size.width * (left ? 0.13 : 0.87), y: size.height + node.size.height / 2)
        sights.addChild(node)
        let sway = SKAction.sequence([.moveBy(x: left ? 14 : -14, y: 0, duration: 1.6), .moveBy(x: left ? -14 : 14, y: 0, duration: 1.6)])
        sway.timingMode = .easeInEaseOut
        node.run(.repeatForever(sway))
    }

    private func layoutBoard() {
        layoutSky()
        balloon.removeAction(forKey: "pop")
        balloon.setScale(1)
        if game == .glide {
            balloon.size = CGSize(width: 104, height: 104)
            balloon.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            balloon.position = CGPoint(x: size.width * 0.27, y: size.height * 0.47)
        } else {
            balloon.size = CGSize(width: 66, height: 66 * 918 / 320)
            balloon.anchorPoint = CGPoint(x: 0.5, y: 0.81)
            balloon.position = CGPoint(x: size.width / 2, y: size.height * 0.30)
        }
        shield.size = CGSize(width: 72, height: 70)
        shield.position = CGPoint(x: size.width * 0.20, y: balloon.position.y + 135)
        if awaitingInput { showOpening() }
    }

    func configure(level: Int, record: NativeArcadeRoundRecord?) {
        self.level = NativeArcadeDifficulty.normalized(level)
        self.record = record
    }

    func resetClock() {
        previousTime = nil
        resetTouch()
    }

    // The charged board is immediately playable. The very
    // first touch lifts the balloon or engages the shield. Until then the
    // clock, score and hearts are frozen, even if the app is backgrounded.
    func prepareLaunch(hearts: Int) {
        start(hearts: hearts)
        playing = false
        awaitingInput = true
        showOpening()
    }

    private func showOpening() {
        guard game == .glide else { return }
        gates.forEach { $0.node.removeFromParent() }
        gates.removeAll()
        spawned = 0
        addGate()
        // The first star sits near the top of the first tap's real arc.
        // Keep the timed gap and its collision geometry aligned on resize.
        let speed = flightSpeed
        gates[0].node.position.x = balloon.position.x + speed * 0.78
        balloon.position.y = max(floorY + 10, gates[0].middle - 44)
        // On a wide display the second gate would take several extra
        // seconds to arrive from offscreen. Fill the visible route at the
        // same spacing as the rest of the run, without delaying the start.
        let spacing = speed * NativeArcadeDifficulty.glideSpacing(level: level)
        let edge = size.width + 65
        var nextX = gates[0].node.position.x + spacing
        while nextX < edge {
            addGate()
            gates[gates.count - 1].node.position.x = nextX
            nextX += spacing
        }
        nextSpawn = (nextX - edge) / speed
    }

    func beginInput() {
        guard power.speed > 0, !isPaused else { return }
        if awaitingInput {
            awaitingInput = false
            playing = true
            resetClock()
            onLaunch?()
        }
        guard playing else { return }
        lift()
    }

    func start(hearts initialHearts: Int) {
        awaitingInput = false
        world.removeAllChildren()
        world.removeAllActions()
        world.position = .zero
        balloon.removeAllActions()
        balloon.alpha = 1
        balloon.zRotation = 0
        gates.removeAll()
        blocks.removeAll()
        sights.removeAllChildren()
        nextSight = 1
        sightCount = 0
        playing = true
        progress = 0
        streak = 0
        starRun = 0
        hearts = initialHearts
        spawned = 0
        groups = 0
        safeNext = false
        elapsed = 0
        activeTime = 0
        nextSpawn = game == .glide ? 0.3 : 0.8
        invulnerableUntil = 0
        verticalSpeed = game == .glide ? 110 : 0
        resetClock()
        layoutBoard()
    }

    override func update(_ currentTime: TimeInterval) {
        guard playing, power.speed > 0, !isPaused else { return }
        var remaining = max(0, min(0.10, currentTime - (previousTime ?? currentTime)))
        previousTime = currentTime
        // Substep for safe contacts on slow frames. Tap lift and damage grace
        // use active seconds. Only the world advances on the voice-scaled clock.
        while remaining > 0 && playing {
            let dt = min(remaining, 1.0 / 60)
            remaining -= dt
            activeTime += dt
            let worldSeconds = dt * power.speed
            elapsed += worldSeconds
            if game == .glide { updateGlide(dt, worldSeconds: worldSeconds) }
            else { updateRise(worldSeconds) }
        }
    }

    private var floorY: CGFloat { min(95, size.height * 0.19) }
    private var ceilingY: CGFloat { size.height - min(190, size.height * 0.28) }
    private var flightSpeed: CGFloat { 86 * NativeArcadeDifficulty.glideSpeed(level: level) }

    private func updateGlide(_ seconds: CGFloat, worldSeconds: CGFloat) {
        verticalSpeed = max(-230, verticalSpeed - 220 * seconds)
        balloon.position.y += verticalSpeed * seconds
        if !reduceMotion { balloon.zRotation = max(-0.18, min(0.16, verticalSpeed / 1200)) }
        if balloon.position.y < floorY || balloon.position.y > ceilingY {
            balloon.position.y = min(ceilingY, max(floorY, balloon.position.y))
            verticalSpeed = balloon.position.y == floorY ? 135 : -65
            bump()
            guard playing else { return }
        }
        if elapsed >= nextSpawn {
            addGate()
            nextSpawn = elapsed + NativeArcadeDifficulty.glideSpacing(level: level)
        }
        let speed = flightSpeed
        let body = CGRect(x: balloon.position.x - 25, y: balloon.position.y - 43, width: 50, height: 86)
        for index in gates.indices {
            gates[index].node.position.x -= speed * worldSeconds
            let origin = gates[index].node.position.x
            if body.intersects(gates[index].lower.offsetBy(dx: origin, dy: 0)) ||
                body.intersects(gates[index].upper.offsetBy(dx: origin, dy: 0)) {
                if !gates[index].hit {
                    gates[index].hit = true
                    balloon.position.y = gates[index].middle
                    verticalSpeed = 95
                    bump()
                    guard playing else { return }
                }
            }
            let star = gates[index].star
            // Use a circle against the actual balloon body, including its
            // corners. One contact removes the star before crediting it.
            let starX = max(body.minX - origin, origin - body.maxX, 0)
            let starY = max(body.minY - gates[index].middle, gates[index].middle - body.maxY, 0)
            if star.parent != nil, !gates[index].hit, hypot(starX, starY) <= star.size.width * 0.5 {
                let at = CGPoint(x: origin, y: gates[index].middle)
                star.removeFromParent()
                sparks(at: at)
                starTrail(from: at)
                pop()
                onStar?(gates[index].gold ? 3 : 1)
                onCue?(gates[index].gold ? .gold : .star(starRun % 5))
                starRun += 1
            }
            if !gates[index].crossed && origin + 26 < balloon.position.x - 25 {
                gates[index].crossed = true
                if !gates[index].hit {
                    streak += 1
                    onStreak?(streak)
                    _ = record?.recordMove(qualifies: true)
                    advance()
                    if streak.isMultiple(of: 5) { cheer("\(streak) in a row!") }
                }
            }
        }
        gates.removeAll { gate in
            if gate.node.position.x < -70 { gate.node.removeFromParent(); return true }
            return false
        }
    }

    private func addGate() {
        gates.append(makeGate(index: spawned))
        spawned += 1
    }

    private func makeGate(index: Int) -> Gate {
        let node = SKNode()
        let corridor = ceilingY - floorY
        // Keep successive stars close enough to reach in one lift, including
        // the closest pair on a small phone at maximum travel speed.
        let travel = min(46, max(0, corridor / 2 - 64))
        let center = (floorY + ceilingY) / 2 + sin(CGFloat(index) * 1.12) * travel
        let gap = max(160, min(265, corridor * 0.78) - CGFloat(level - 1) * 10)
        let lower = CGRect(x: -25, y: 0, width: 50, height: center - gap / 2)
        let upper = CGRect(x: -25, y: center + gap / 2, width: 50, height: size.height - center - gap / 2)
        func makeBeam(_ rect: CGRect, direction: CGFloat) -> SKSpriteNode {
            let beam = SKSpriteNode(imageNamed: "flying-beam")
            beam.size = rect.size
            beam.position = CGPoint(x: 0, y: rect.midY)
            let lipY = -direction * (rect.height / 2 - 12)
            let timber = SKSpriteNode(imageNamed: "flying-beam")
            timber.size = CGSize(width: rect.width + 12, height: 22)
            timber.position = CGPoint(x: 0, y: lipY)
            timber.zPosition = 0.5
            beam.addChild(timber)
            node.addChild(beam)
            return beam
        }
        _ = makeBeam(lower, direction: -1)
        _ = makeBeam(upper, direction: 1)
        let star = SKSpriteNode(imageNamed: "flying-star")
        let gold = index % 6 == 2
        let diameter: CGFloat = gold ? 49 : 37
        star.size = CGSize(width: diameter, height: diameter)
        if gold {
            let halo = SKShapeNode(circleOfRadius: 24)
            halo.fillColor = SKColor(red: 1, green: 0.86, blue: 0.23, alpha: 0.6)
            halo.strokeColor = .white
            halo.zPosition = -1
            star.addChild(halo)
        }
        if !reduceMotion {
            star.run(.repeatForever(.sequence([.rotate(byAngle: 0.25, duration: 0.48),
                                              .rotate(byAngle: -0.25, duration: 0.48)])))
        }
        star.position = CGPoint(x: 0, y: center)
        node.addChild(star)
        node.position.x = size.width + 65
        world.addChild(node)
        return Gate(node: node, index: index, lower: lower, upper: upper, middle: center, star: star, gold: gold)
    }

    private var breeze: CGFloat {
        reduceMotion ? 0 : min(0.19, max(0, (elapsed - 12) / 240))
    }

    private func balloonX(at seconds: Double) -> CGFloat {
        let travel = min(85, size.width * breeze)
        return size.width / 2 + travel * CGFloat(sin(seconds * .pi / 4))
    }

    private func updateRise(_ seconds: CGFloat) {
        scrollSky()
        passSights(seconds)
        balloon.position.x = balloonX(at: elapsed)
        if elapsed >= nextSpawn {
            addPattern()
            nextSpawn = elapsed + 2.6 - Double(level - 1) * 0.12
        }
        for index in blocks.indices {
            if blocks[index].pushed { blocks[index].velocity.dy -= 225 * seconds }
            blocks[index].node.position.x += blocks[index].velocity.dx * seconds
            blocks[index].node.position.y += blocks[index].velocity.dy * seconds
            if !reduceMotion { blocks[index].node.zRotation += seconds * (blocks[index].pushed ? 3.4 : 0.35) }
            let point = blocks[index].node.position
            if !blocks[index].pushed && distance(point, shield.position) < blocks[index].radius + shieldRadius {
                // Only a tap or sweep bats a block away.
                // A parked shield cannot win the run.
                let side: CGFloat = point.x < shield.position.x ? -1 : 1
                blocks[index].velocity.dx = side * 23
            }
            if !blocks[index].pushed && distance(point, balloon.position) < blocks[index].radius + 30 {
                blocks[index].node.removeFromParent()
                bump()
                guard playing else { return }
            }
        }
        blocks.removeAll { block in
            let outside = block.node.position.y < -80 || block.node.position.x < -80 || block.node.position.x > size.width + 80
            if outside { block.node.removeFromParent() }
            return outside || block.node.parent == nil
        }
    }

    private var fallSpeed: CGFloat {
        max(85, (size.height * 0.70 - 100) / 3.35)
    }

    // Recreate the web course's opening gate, free side, towers, showers,
    // walls and V formations. Aim moving stages at the balloon's future
    // position. Elapsed time and descent share the same speech slowdown.
    private func addPattern() {
        let gate = max(72, size.width * (0.16 + breeze))
        let center = size.width / 2
        let flight = max(0, size.height - 100 - balloon.position.y) / fallSpeed
        let target = balloonX(at: elapsed + flight)
        defer { groups += 1; safeNext = false }
        if groups == 0 || safeNext {
            addBlock(x: center - gate)
            addBlock(x: center + gate)
        } else if groups == 1 {
            addBlock(x: size.width * 0.78)
        } else {
            switch groups % 4 {
            case 0:
                for i in 0..<(elapsed >= 60 ? 4 : 3) {
                    addBlock(x: target, height: CGFloat(i) * 48)
                }
            case 1:
                let count = elapsed >= 45 ? 5 : 4
                for i in 0..<count {
                    addBlock(x: size.width * (CGFloat(i) + 0.5) / CGFloat(count))
                }
            case 2 where elapsed >= 24:
                for i in -1...1 {
                    addBlock(x: target + CGFloat(i) * size.width * 0.2, height: i == 0 ? 58 : 0, bumpy: true)
                }
            case 3:
                for (i, offset) in [-0.10, 0.08, 0, -0.04].enumerated() {
                    addBlock(x: target + size.width * offset, height: CGFloat(i) * 49, little: true)
                }
            default:
                addBlock(x: target, bumpy: true)
            }
        }
    }

    private func addBlock(x: CGFloat? = nil, height: CGFloat = 0, little: Bool = false, bumpy: Bool = false) {
        let name = bumpy ? "flying-block-bumpy" : (spawned.isMultiple(of: 2) ? "flying-block-yellow" : "flying-block-purple")
        let node = SKSpriteNode(imageNamed: name)
        let radius: CGFloat = little ? 14 : 22
        node.size = CGSize(width: radius * 2, height: radius * 2)
        node.position = CGPoint(x: min(size.width - radius, max(radius, x ?? size.width / 2)), y: size.height - 100 + height)
        node.zPosition = 6
        if !reduceMotion { node.alpha = 0; node.run(.fadeIn(withDuration: 0.22)) }
        world.addChild(node)
        blocks.append(Block(node: node, radius: radius, velocity: CGVector(dx: 0, dy: -fallSpeed)))
        spawned += 1
    }

    // The HUD is SwiftUI and SpriteKit's y axis points up. Measure both
    // views to keep this trail aligned through safe-area and size changes.
    private func starTrail(from point: CGPoint) {
        guard !reduceMotion, !boardFrame.isEmpty, !counterFrame.isEmpty else { return }
        let target = CGPoint(
            x: size.width * (counterFrame.midX - boardFrame.minX) / boardFrame.width,
            y: size.height * (boardFrame.maxY - counterFrame.midY) / boardFrame.height
        )
        for i in 0..<3 {
            let glint = SKSpriteNode(imageNamed: "flying-star")
            let side: CGFloat = 30 - 7 * CGFloat(i)
            glint.size = CGSize(width: side, height: side)
            glint.position = point
            glint.zPosition = 18 - CGFloat(i)
            world.addChild(glint)
            let flight = SKAction.move(to: target, duration: 0.39)
            flight.timingMode = .easeInEaseOut
            glint.run(.sequence([.wait(forDuration: 0.045 * Double(i)), flight, .removeFromParent()]))
        }
    }

    private func sparks(at point: CGPoint) {
        guard !reduceMotion else { return }
        for index in 0..<6 {
            let star = SKSpriteNode(imageNamed: "flying-star")
            let angle = CGFloat(index) * .pi / 3
            star.size = CGSize(width: 16, height: 16)
            star.position = point
            star.zPosition = 14
            world.addChild(star)
            star.run(.sequence([.group([
                .moveBy(x: 58 * cos(angle), y: 58 * sin(angle), duration: 0.36),
                .rotate(byAngle: 1, duration: 0.36),
                .fadeOut(withDuration: 0.36)
            ]), .removeFromParent()]))
        }
    }

    /// A quick squeeze of the balloon. Contacts use fixed sizes, not this.
    private func pop() {
        guard !reduceMotion else { return }
        balloon.run(.sequence([.scale(to: 1.13, duration: 0.07), .scale(to: 1, duration: 0.14)]), withKey: "pop")
    }

    private func cheer(_ words: String) {
        onCue?(.cheer)
        let label = SKLabelNode(text: words)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 24
        label.fontColor = SKColor(red: 0.20, green: 0.17, blue: 0.15, alpha: 1)
        label.verticalAlignmentMode = .center
        let card = SKShapeNode(rectOf: CGSize(width: CGFloat(words.count) * 14 + 34, height: 44), cornerRadius: 22)
        card.fillColor = SKColor(red: 1, green: 0.86, blue: 0.35, alpha: 1)
        card.strokeColor = .white
        card.lineWidth = 3
        card.position = CGPoint(x: size.width / 2, y: size.height * 0.70)
        card.zPosition = 20
        label.zPosition = 1
        card.addChild(label)
        world.addChild(card)
        let leave = SKAction.sequence([.wait(forDuration: 0.8), .fadeOut(withDuration: 0.25), .removeFromParent()])
        guard !reduceMotion else { card.run(leave); return }
        card.setScale(0.5)
        card.run(.sequence([.scale(to: 1.1, duration: 0.10), .scale(to: 1, duration: 0.08), leave]))
    }

    /// Cloud puffs and a short shake. Only the world moves, and it always
    /// comes back to zero, so nothing the child has to hit is out of place.
    private func crash(at point: CGPoint) {
        guard !reduceMotion else { return }
        for index in 0..<5 {
            let puff = SKSpriteNode(imageNamed: "flying-cloud")
            let angle = CGFloat(index) * 2 * .pi / 5
            puff.size = CGSize(width: 42, height: 28)
            puff.position = point
            puff.zPosition = 13
            world.addChild(puff)
            puff.run(.sequence([.group([
                .moveBy(x: 62 * cos(angle), y: 62 * sin(angle), duration: 0.4),
                .fadeOut(withDuration: 0.4)
            ]), .removeFromParent()]))
        }
        world.run(.sequence([
            .move(to: CGPoint(x: -8, y: 3), duration: 0.04), .move(to: CGPoint(x: 7, y: -3), duration: 0.05),
            .move(to: CGPoint(x: -5, y: 2), duration: 0.05), .move(to: .zero, duration: 0.06)
        ]), withKey: "shake")
    }

    private func bump() {
        guard playing && activeTime >= invulnerableUntil else { return }
        invulnerableUntil = activeTime + 1.5
        starRun = 0
        onCue?(.bump)
        crash(at: balloon.position)
        if game == .glide {
            streak = 0
            onStreak?(0)
            _ = record?.recordMove(qualifies: false)
        }
        if game == .rise { safeNext = true }
        hearts -= 1
        onHearts?(hearts)
        balloon.run(.sequence([.fadeAlpha(to: 0.35, duration: 0.1), .fadeAlpha(to: 1, duration: 0.3)]))
        if hearts == 0 {
            playing = false
            isPaused = true
            resetTouch()
            onStop?()
        }
    }

    private func advance() {
        guard playing else { return }
        progress += 1
        onProgress?(progress)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard power.speed > 0, !isPaused, (playing || awaitingInput), let touch = touches.first else { return }
        if game == .rise, activeTouch != nil { return }
        beginInput()
        if game == .rise {
            activeTouch = touch
            moveShield(to: touch.location(in: self), tapping: true)
        }
    }

    private func lift() {
        if game == .glide {
            verticalSpeed = min(165, sqrt(220 * (ceilingY - floorY) * 0.68))
            if !reduceMotion {
                let puff = SKSpriteNode(imageNamed: "flying-cloud")
                puff.size = CGSize(width: 45, height: 30)
                puff.position = CGPoint(x: balloon.position.x, y: balloon.position.y - 54)
                puff.zPosition = 2
                world.addChild(puff)
                puff.run(.sequence([.group([.moveBy(x: -24, y: -28, duration: 0.4), .fadeOut(withDuration: 0.4)]), .removeFromParent()]))
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard game == .rise, let touch = activeTouch, touches.contains(touch) else { return }
        moveShield(to: touch.location(in: self))
    }

    func centerShield() {
        beginInput()
        moveShield(to: CGPoint(x: size.width / 2, y: shield.position.y), tapping: true)
    }

    func sweep(_ direction: CGFloat) {
        beginInput()
        moveShield(to: CGPoint(x: shield.position.x + direction * max(65, size.width / 3),
                               y: shield.position.y))
    }

    private func moveShield(to point: CGPoint, tapping: Bool = false) {
        guard game == .rise, playing, power.speed > 0, !isPaused else { return }
        let start = shield.position
        shield.position = CGPoint(
            x: min(size.width - 36, max(36, point.x)),
            y: max(balloon.position.y + 72, min(size.height - 110, point.y))
        )
        // Tap a block directly, without clearing every block between touches.
        // A real drag sweeps the whole path, even across a dropped frame.
        let from = tapping ? shield.position : start
        let dx = shield.position.x - from.x
        let travel = abs(dx) + abs(shield.position.y - from.y)
        guard tapping || travel > 1 else { return }
        for index in blocks.indices {
            if !blocks[index].pushed && segmentDistance(blocks[index].node.position, from, shield.position) <= blocks[index].radius + shieldRadius {
                blocks[index].pushed = true
                _ = record?.recordPushedBlock()
                sparks(at: blocks[index].node.position)
                let side: CGFloat = abs(dx) > 1 ? (dx < 0 ? -1 : 1) : (blocks[index].node.position.x < shield.position.x ? -1 : 1)
                blocks[index].velocity = CGVector(dx: side * min(390, 190 + travel * 3), dy: 110)
                blocks[index].node.run(.sequence([.wait(forDuration: 0.9), .fadeOut(withDuration: 0.2), .removeFromParent()]))
                onCue?(.push)
                advance()
                if progress.isMultiple(of: 10) { cheer("\(progress) blocks!") }
                guard playing else { return }
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = activeTouch, touches.contains(touch) { resetTouch() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = activeTouch, touches.contains(touch) { resetTouch() }
    }

    private func resetTouch() { activeTouch = nil }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private func segmentDistance(_ point: CGPoint, _ start: CGPoint, _ end: CGPoint) -> CGFloat {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = dx * dx + dy * dy
        let fraction = length > 0 ? min(1, max(0, ((point.x - start.x) * dx + (point.y - start.y) * dy) / length)) : 0
        return hypot(point.x - start.x - fraction * dx, point.y - start.y - fraction * dy)
    }
}
