import SwiftUI
import SpriteKit
import UIKit

enum FlyingGame {
    case glide
    case rise

    var title: String { self == .glide ? "Flappy Glide" : "Rise Up" }
    var instruction: String {
        self == .glide ? "Tap to float through the gaps." : "Drag the shield to push blocks away."
    }
    var goal: Int { self == .glide ? 6 : 8 }
    var balloonAsset: String { self == .glide ? "flying-glide-balloon" : "flying-rise-balloon" }
}

struct FlyingGamesView: View {
    let game: FlyingGame
    let stage: Int
    let onRoundFinished: () -> Void
    let onLifeLost: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.guidedReplay) private var guidedReplay
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.guidedArcadeRestoredLives) private var restoredLives
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arcadeBuddy) private var arcadeBuddy
    @StateObject private var round: FlyingRound

    init(game: FlyingGame, stage: Int = 0, onLifeLost: (() -> Void)? = nil,
         onRoundFinished: @escaping () -> Void = {}) {
        self.game = game
        self.stage = stage
        self.onRoundFinished = onRoundFinished
        self.onLifeLost = onLifeLost
        _round = StateObject(wrappedValue: FlyingRound(game: game, goal: game.goal + stage))
    }

    private var level: Int { arcadeRound?.level ?? 1 }
    private var goal: Int {
        game == .glide ? NativeArcadeDifficulty.glideGoal(level: level, stage: stage) : game.goal + stage
    }

    private var playTip: String {
        guard power.earnedBoost, round.phase == .playing else { return game.instruction }
        return game == .glide ? "Tap to fly through the wider gaps." : "Drag the big shield to sweep blocks away."
    }

    private var legName: String {
        game == .glide ? "Leg \(stage + 1)" : ["Garden", "Clouds", "Stars"][stage]
    }

    private let cream = Color(red: 1, green: 0.98, blue: 0.92)

    var body: some View {
        ZStack {
            SpriteView(scene: round.scene)
                .ignoresSafeArea(edges: [.top, .horizontal])
                .accessibilityLabel(game.title + ". " + playTip)
                .accessibilityIdentifier(game == .glide ? "nativeGlideBoard" : "nativeRiseBoard")
                .accessibilityAction { round.scene.beginInput() }

            VStack {
                HStack(spacing: 8) {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .bold))
                            .frame(width: 46, height: 46)
                            .background(cream, in: Circle())
                    }
                    .accessibilityLabel("Back to games")
                    .accessibilityIdentifier("nativeFlyingClose")

                    HStack(spacing: 3) {
                        Image(game == .glide ? "flying-star" : "flying-block-purple")
                            .resizable().scaledToFit().frame(width: 24, height: 24)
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

                    VStack(spacing: 3) {
                        Text("\(legName) · \(round.progress)/\(goal)")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.75)
                        ProgressView(value: Double(round.progress), total: Double(goal))
                            .tint(SonaPalette.teal)
                            .accessibilityLabel(game == .glide ? "Gaps crossed" : "Blocks moved")
                    }
                    .frame(minWidth: 72, maxWidth: 112)
                    .padding(.horizontal, 9)
                    .frame(height: 44)
                    .background(cream, in: RoundedRectangle(cornerRadius: 17))
                    .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.16), radius: 1, y: 3)
                if round.phase == .ready {
                    VStack(spacing: 4) {
                        Text(game.title)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .accessibilityIdentifier("nativeFlyingTitle")
                        Text(game == .glide ? "Tap to catch the star!" : "Drag anywhere to move the shield!")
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
                if round.phase == .playing && (round.progress == 0 || power.earnedBoost) {
                    Text(playTip)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.white.opacity(0.95), in: Capsule())
                        .allowsHitTesting(false)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 20)
            .foregroundStyle(Color(red: 0.20, green: 0.17, blue: 0.15))

            if round.phase == .finished || round.phase == .retry {
                Color.black.opacity(0.15).ignoresSafeArea()
                VStack(spacing: 17) {
                    Image(round.phase == .finished ? "flying-star" : game.balloonAsset)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 105, height: 124)
                        .accessibilityHidden(true)
                    Text(panelTitle)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("nativeFlyingTitle")
                    Text(panelMessage)
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .multilineTextAlignment(.center)
                    Button("Play again") {
                        if round.phase == .finished, let guidedReplay { guidedReplay() }
                        else { round.start(hearts: startingHearts) }
                    }
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Color(red: 0.04, green: 0.48, blue: 0.51), in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityIdentifier("nativeFlyingPlay")
                    Button("Back home", action: close)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("nativeFlyingHome")
                }
                .foregroundStyle(Color(red: 0.20, green: 0.17, blue: 0.15))
                .padding(26)
                .frame(maxWidth: 340)
                .background(Color(red: 1, green: 0.97, blue: 0.92), in: RoundedRectangle(cornerRadius: 28))
                .shadow(color: .black.opacity(0.16), radius: 20, y: 8)
                .padding(24)
                .transition(.opacity)
            }
        }
        .onAppear {
            round.scene.configure(level: level, stage: stage, goal: goal,
                                  startingBest: arcadeRound?.startingBest ?? 0,
                                  record: arcadeRound?.record)
            round.scene.configureBuddy(arcadeBuddy)
            round.scene.reduceMotion = reduceMotion
            round.scene.resetClock()
            round.scene.isPaused = scenePhase != .active
            round.scene.power = power
            if round.phase == .ready { round.start(hearts: startingHearts) }
        }
        .task(id: stage) {
            guard game == .rise, stage > 0 else { return }
            let sky = stage == 1 ? "rise-clouds" : "rise-stars"
            guard let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(sky).webp"),
                  !Task.isCancelled else { return }
            round.scene.setSky(SKTexture(image: image))
        }
        .onDisappear { round.scene.isPaused = true }
        .onChange(of: scenePhase) { phase in
            round.scene.isPaused = phase != .active
            round.scene.resetClock()
        }
        .onChange(of: reduceMotion) { round.scene.reduceMotion = $0 }
        .onChange(of: power) { round.scene.power = $0 }
        .onChange(of: restoredLives) { _ in round.restoreLife() }
        .onChange(of: round.phase) { phase in
            if phase == .finished { onRoundFinished() }
            if phase == .retry { onLifeLost?() }
        }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: round.phase == .playing,
            fractionComplete: Double(round.progress) / Double(goal), hearts: round.hearts))
    }

    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }

    private var panelTitle: String {
        switch round.phase {
        case .ready: return game.title
        case .retry: return "Let's try another flight"
        case .finished: return game == .glide ? "Through every gap!" : "You cleared the sky!"
        case .playing: return ""
        }
    }

    private var panelMessage: String {
        if round.phase == .finished {
            return game == .glide ? "You crossed all \(goal) gaps." : "You moved \(goal) blocks out of the way."
        }
        return game.instruction
    }
}

private enum FlyingPhase {
    case ready, playing, retry, finished
}

private final class FlyingRound: ObservableObject {
    @Published var phase: FlyingPhase = .ready
    @Published var progress = 0
    @Published var stars = 0
    @Published var hearts = 3
    let scene: FlyingScene
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    init(game: FlyingGame, goal: Int) {
        scene = FlyingScene(game: game, goal: goal)
        scene.onLaunch = { [weak self] in self?.phase = .playing }
        scene.onStar = { [weak self] value in
            DispatchQueue.main.async {
                self?.stars += value
                self?.haptic.impactOccurred(intensity: 0.4)
            }
        }
        scene.onProgress = { [weak self] count in
            DispatchQueue.main.async {
                self?.progress = count
                self?.haptic.impactOccurred(intensity: 0.65)
            }
        }
        scene.onHearts = { [weak self] count in
            DispatchQueue.main.async { self?.hearts = count }
        }
        scene.onStop = { [weak self] finished in
            DispatchQueue.main.async { self?.phase = finished ? .finished : .retry }
        }
    }

    func start(hearts initialHearts: Int) {
        phase = .ready
        stars = 0
        progress = 0
        hearts = initialHearts
        haptic.prepare()
        scene.prepareLaunch(hearts: initialHearts)
    }

    func restoreLife() {
        guard phase == .retry else { return }
        hearts = 3
        phase = .playing
        scene.restoreLife()
    }
}

private final class FlyingScene: SKScene {
    private struct Gate {
        let node: SKNode
        var lower: CGRect
        var upper: CGRect
        let middle: CGFloat
        let bottomBeam, topBeam: SKSpriteNode
        let star: SKSpriteNode
        let gold: Bool
        let reach: CGFloat
        var spread: CGFloat = 0
        var crossed = false
        var hit = false

        mutating func widen(_ active: Bool, seconds: CGFloat, reduceMotion: Bool, approaching: Bool) {
            // Never close the opening around a balloon already entering it.
            // Slide the collision rectangles and beam art in one operation.
            guard active || approaching else { return }
            let target = active ? reach : 0
            guard spread != target else { return }
            let step = reduceMotion ? reach : seconds * 260
            let change = min(step, max(-step, target - spread))
            spread += change
            lower.origin.y -= change
            upper.origin.y += change
            bottomBeam.position.y = lower.midY
            topBeam.position.y = upper.midY
            for beam in [bottomBeam, topBeam] {
                beam.colorBlendFactor = 0.48 * spread / reach
                beam.children.first?.alpha = spread / reach
            }
        }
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
    var onStop: ((Bool) -> Void)?
    var reduceMotion = false
    var power = NativeArcadePowerEffect() {
        didSet { shieldAura.isHidden = !power.earnedBoost }
    }
    private let game: FlyingGame
    private var goal: Int
    private var level = 1
    private var stage = 0
    private var bumps = 0
    private var startingBest = 0
    private var record: NativeArcadeRoundRecord?
    private let world = SKNode()
    private let background: SKSpriteNode
    private let balloon: SKSpriteNode
    private let shield = SKSpriteNode(imageNamed: "flying-shield")
    private static let outerRadius: CGFloat = 60
    private let shieldAura = SKShapeNode(circleOfRadius: FlyingScene.outerRadius)
    private var shieldRadius: CGFloat { power.earnedBoost ? Self.outerRadius : 32 }
    private var gates: [Gate] = []
    private var blocks: [Block] = []
    private var playing = false
    private var awaitingInput = false
    private var progress = 0
    private var hearts = 3
    private var previousTime: TimeInterval?
    private var elapsed: TimeInterval = 0
    private var nextSpawn: TimeInterval = 0
    private var invulnerableUntil: TimeInterval = 0
    private var verticalSpeed: CGFloat = 0
    private var lastTouch: CGPoint?
    private var activeTouch: UITouch?
    private var spawned = 0
    private var groups = 0
    private var safeNext = false
    private let passenger = SKCropNode()

    init(game: FlyingGame, goal: Int) {
        self.game = game
        self.goal = goal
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
            shieldAura.fillColor = .init(red: 0.12, green: 0.81, blue: 0.87, alpha: 0.35)
            shieldAura.strokeColor = .init(red: 1, green: 0.91, blue: 0.42, alpha: 1)
            shieldAura.lineWidth = 4
            shieldAura.zPosition = -1
            shieldAura.isHidden = !power.earnedBoost
            shield.addChild(shieldAura)
            addChild(shield)
        }
        layoutBoard()
    }

    override func didChangeSize(_ oldSize: CGSize) { layoutBoard() }

    func configureBuddy(_ name: String) {
        guard game == .glide else { return }
        let portrait = SKSpriteNode(imageNamed: "buddy-\(name)")
        portrait.size = CGSize(width: 26, height: 26)
        passenger.removeAllChildren()
        passenger.addChild(portrait)
    }

    func setSky(_ texture: SKTexture) {
        background.texture = texture
        layoutSky()
    }

    private func layoutSky() {
        let skyHeight = size.height * (game == .rise ? 1.3 : 1)

        if let texture = background.texture {
            let original = texture.size()
            let scale = max(size.width / max(1, original.width), skyHeight / max(1, original.height))
            background.size = CGSize(width: original.width * scale, height: original.height * scale)
        }
        background.position = CGPoint(x: size.width / 2, y: skyHeight / 2)
    }

    private func layoutBoard() {
        layoutSky()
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

    func configure(level: Int, stage: Int, goal: Int, startingBest: Int, record: NativeArcadeRoundRecord?) {
        self.level = level; self.stage = stage; self.goal = goal
        self.startingBest = startingBest; self.record = record
    }

    func resetClock() {
        previousTime = nil
        activeTouch = nil
        lastTouch = nil
    }

    // When the speech card closes the board is already playable. The very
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
        let speed = 86 * NativeArcadeDifficulty.glideSpeed(level: level)
        gates[0].node.position.x = balloon.position.x + speed * 0.78
        balloon.position.y = gates[0].middle - 44
        nextSpawn = 0.45
    }

    func beginInput() {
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
        balloon.removeAllActions()
        balloon.alpha = 1
        balloon.zRotation = 0
        gates.removeAll()
        blocks.removeAll()
        playing = true
        progress = 0
        bumps = 0
        hearts = initialHearts
        spawned = 0
        groups = 0
        safeNext = false
        elapsed = 0
        nextSpawn = game == .glide ? 0.3 : 0.8
        invulnerableUntil = 0
        verticalSpeed = game == .glide ? 110 : 0
        resetClock()
        layoutBoard()
    }

    override func update(_ currentTime: TimeInterval) {
        guard playing else { return }
        let seconds = CGFloat(max(0, min(0.04, currentTime - (previousTime ?? currentTime))))
        previousTime = currentTime
        let worldSeconds = seconds * power.speed
        elapsed += Double(worldSeconds)
        if game == .glide { updateGlide(seconds, worldSeconds: worldSeconds) }
        else { updateRise(worldSeconds) }
    }

    private func updateGlide(_ seconds: CGFloat, worldSeconds: CGFloat) {
        verticalSpeed = max(-230, verticalSpeed - 220 * seconds)
        balloon.position.y += verticalSpeed * seconds
        if !reduceMotion { balloon.zRotation = max(-0.18, min(0.16, verticalSpeed / 1200)) }
        let bottom: CGFloat = 95
        let top = size.height - 155
        if balloon.position.y < bottom || balloon.position.y > top {
            balloon.position.y = min(top, max(bottom, balloon.position.y))
            verticalSpeed = balloon.position.y == bottom ? 135 : -65
            bump()
            // Freeze the gates in the very frame that costs the last heart.
            // Otherwise a gate can be marked crossed while advance() is
            // disabled, leaving a revived player with no gates remaining.
            guard playing else { return }
        }
        let flightLevel = bumps > 0 ? 1 : level
        if elapsed >= nextSpawn && spawned < goal {
            addGate()
            nextSpawn = elapsed + NativeArcadeDifficulty.glideSpacing(level: flightLevel)
        }
        let speed: CGFloat = 86 * NativeArcadeDifficulty.glideSpeed(level: flightLevel) * (bumps > 0 ? 0.9 : 1)
        let body = CGRect(x: balloon.position.x - 25, y: balloon.position.y - 43, width: 50, height: 86)
        for index in gates.indices {
            gates[index].node.position.x -= speed * worldSeconds
            let origin = gates[index].node.position.x
            gates[index].widen(power.earnedBoost, seconds: seconds, reduceMotion: reduceMotion,
                               approaching: origin > body.maxX + 45)
            if body.intersects(gates[index].lower.offsetBy(dx: origin, dy: 0)) ||
                body.intersects(gates[index].upper.offsetBy(dx: origin, dy: 0)) {
                if elapsed >= invulnerableUntil && !gates[index].hit {
                    gates[index].hit = true
                    balloon.position.y = gates[index].middle
                    verticalSpeed = 95
                    bump()
                    guard playing else { return }
                }
            }
            let star = gates[index].star
            if star.parent != nil, !gates[index].hit, abs(origin - balloon.position.x) < 26,
               abs(gates[index].middle - balloon.position.y) < 46 {
                let at = CGPoint(x: origin, y: gates[index].middle)
                star.removeFromParent()
                sparks(at: at)
                onStar?(gates[index].gold ? 3 : 1)
            }
            if !gates[index].crossed && origin + 26 < balloon.position.x - 25 {
                gates[index].crossed = true
                if !gates[index].hit { _ = record?.recordMove(qualifies: true) }
                advance()
            }
        }
        gates.removeAll { gate in
            if gate.node.position.x < -70 { gate.node.removeFromParent(); return true }
            return false
        }
    }

    private func addGate() {
        let node = SKNode()
        let bottom: CGFloat = 60
        let top = max(bottom + 260, size.height - 130)
        let gapBase = min(265, (top - bottom) * 0.55)
        let bestFactor = 1 + min(0.3, Double(startingBest) / 21 * 0.3)
        let decrease = NativeArcadeDifficulty.glideShrink(level: bumps > 0 ? 1 : level, stage: stage) * bestFactor
        let gap = max(146, bumps > 0 ? gapBase * 1.12 : gapBase * (1 - decrease))
        let center = (bottom + top) / 2 + sin(CGFloat(spawned) * 1.3) * min(75, size.height * 0.08)
        let lower = CGRect(x: -25, y: 0, width: 50, height: center - gap / 2)
        let upper = CGRect(x: -25, y: center + gap / 2, width: 50, height: size.height - center - gap / 2)
        func makeBeam(_ rect: CGRect, direction: CGFloat) -> SKSpriteNode {
            let beam = SKSpriteNode(imageNamed: "flying-beam")
            beam.size = rect.size
            beam.position = CGPoint(x: 0, y: rect.midY)
            beam.color = .init(red: 1, green: 0.83, blue: 0.18, alpha: 1)
            // Outward-facing chevrons make the opening clear without a
            // pulsing or flashing effect. Keep the art inside the hit box.
            let cap = SKShapeNode(rectOf: CGSize(width: 48, height: 22), cornerRadius: 6)
            cap.position.y = -direction * (rect.height / 2 - 12)
            cap.zPosition = 1
            cap.fillColor = .init(red: 0.01, green: 0.39, blue: 0.43, alpha: 1)
            cap.strokeColor = .white
            cap.lineWidth = 2
            cap.alpha = 0
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -10, y: -4 * direction))
            path.addLine(to: CGPoint(x: 0, y: 4 * direction))
            path.addLine(to: CGPoint(x: 10, y: -4 * direction))
            let arrow = SKShapeNode(path: path)
            arrow.lineWidth = 4
            arrow.strokeColor = .white
            arrow.zPosition = 1
            cap.addChild(arrow)
            beam.addChild(cap)
            let timber = SKSpriteNode(imageNamed: "flying-beam")
            timber.size = CGSize(width: rect.width + 12, height: 22)
            timber.position = cap.position
            timber.zPosition = 0.5
            beam.addChild(timber)
            node.addChild(beam)
            return beam
        }
        let bottomBeam = makeBeam(lower, direction: -1)
        let topBeam = makeBeam(upper, direction: 1)
        let star = SKSpriteNode(imageNamed: "flying-star")
        let gold = stage > 0 && spawned % 6 == 2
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
        let reach = min(44, size.height * 0.065, max(1, min(lower.height, upper.height) - 12))
        gates.append(Gate(node: node, lower: lower, upper: upper, middle: center,
                          bottomBeam: bottomBeam, topBeam: topBeam, star: star, gold: gold, reach: reach))
        spawned += 1
    }

    private var breeze: CGFloat { reduceMotion ? 0 : [0, 0.16, 0.22][stage] }

    private func balloonX(at seconds: Double) -> CGFloat {
        let travel = size.width * breeze * min(1, seconds / 3)
        return size.width / 2 + travel * CGFloat(sin(seconds * .pi / 4))
    }

    private func updateRise(_ seconds: CGFloat) {
        let pan = reduceMotion ? 0 : min(1, elapsed / [28, 32, 36][stage])
        background.position.y = size.height * (0.65 - 0.30 * pan)
        balloon.position.x = balloonX(at: elapsed)
        if elapsed >= nextSpawn {
            addPattern()
            nextSpawn = elapsed + [2.6, 2.4, 2.2][stage]
        }
        for index in blocks.indices {
            if blocks[index].pushed { blocks[index].velocity.dy -= 225 * seconds }
            blocks[index].node.position.x += blocks[index].velocity.dx * seconds
            blocks[index].node.position.y += blocks[index].velocity.dy * seconds
            if !reduceMotion { blocks[index].node.zRotation += seconds * (blocks[index].pushed ? 3.4 : 0.35) }
            let point = blocks[index].node.position
            if !blocks[index].pushed && distance(point, shield.position) < blocks[index].radius + shieldRadius {
                // A still shield lets a block slide past without counting it.
                // Slide toward the nearer edge, keeping the garden's safe opening clear.
                let side: CGFloat = point.x < size.width / 2 ? -1 : 1
                blocks[index].velocity.dx = side * 95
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
        max(105, size.height * 0.185) * [1, 1.1, 1.2][stage]
    }

    // Recreate the web course's opening gate, free side, towers, showers,
    // walls and V formations. Aim moving stages at the balloon's future
    // position. Elapsed time and descent share the same speech slowdown.
    private func addPattern() {
        let gate = size.width * (0.16 + breeze)
        let center = size.width / 2
        let flight = max(0, size.height - 100 - balloon.position.y) / fallSpeed
        let target = balloonX(at: elapsed + flight)
        defer { groups += 1; safeNext = false }
        if groups == 0 || safeNext {
            addBlock(x: center - gate)
            addBlock(x: center + gate)
        } else if groups == 1 && stage == 0 {
            addBlock(x: size.width * 0.78)
        } else {
            switch (groups + stage) % 4 {
            case 0:
                for i in 0..<(stage == 2 ? 4 : 3) {
                    addBlock(x: target, height: CGFloat(i) * 48)
                }
            case 1:
                let count = stage == 2 ? 5 : 4
                for i in 0..<count {
                    addBlock(x: size.width * (CGFloat(i) + 0.5) / CGFloat(count))
                }
            case 2 where stage > 0:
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

    private func bump() {
        guard playing && elapsed >= invulnerableUntil && !power.protectsHearts else { return }
        invulnerableUntil = elapsed + 1.5
        if game == .glide { bumps += 1; _ = record?.recordMove(qualifies: false) }
        if game == .rise { safeNext = true }
        hearts -= 1
        onHearts?(hearts)
        balloon.run(.sequence([.fadeAlpha(to: 0.35, duration: 0.1), .fadeAlpha(to: 1, duration: 0.3)]))
        if hearts == 0 { stop(finished: false) }
    }

    private func advance() {
        guard playing else { return }
        progress += 1
        onProgress?(progress)
        if progress == goal { stop(finished: true) }
    }

    private func stop(finished: Bool) {
        guard playing else { return }
        playing = false
        activeTouch = nil
        lastTouch = nil
        onStop?(finished)
    }

    func restoreLife() {
        guard !playing, hearts == 0 else { return }
        hearts = 3
        invulnerableUntil = elapsed + 1.5
        playing = true
        resetClock()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard (playing || awaitingInput), let touch = touches.first else { return }
        beginInput()
        activeTouch = touch
        lastTouch = touch.location(in: self)
    }

    private func lift() {
        if game == .glide {
            verticalSpeed = 165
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
        guard playing, game == .rise, let touch = activeTouch, touches.contains(touch), let previous = lastTouch else { return }
        let point = touch.location(in: self)
        let start = shield.position
        let dx = point.x - previous.x
        let dy = point.y - previous.y
        shield.position = CGPoint(
            x: min(size.width - 36, max(36, start.x + dx)),
            y: min(size.height - 140, max(balloon.position.y + 72, start.y + dy))
        )
        lastTouch = point
        // Dragging farther into a wall moves the finger but not the shield.
        let travel = abs(shield.position.x - start.x) + abs(shield.position.y - start.y)
        guard travel > 1 else { return }
        for index in blocks.indices {
            if !blocks[index].pushed && segmentDistance(blocks[index].node.position, start, shield.position) <= blocks[index].radius + shieldRadius {
                blocks[index].pushed = true
                _ = record?.recordPushedBlock()
                sparks(at: blocks[index].node.position)
                let side: CGFloat = abs(dx) > 1 ? (dx < 0 ? -1 : 1) : (blocks[index].node.position.x < shield.position.x ? -1 : 1)
                blocks[index].velocity = CGVector(dx: side * min(390, 190 + travel * 3), dy: 110)
                blocks[index].node.run(.sequence([.wait(forDuration: 0.9), .fadeOut(withDuration: 0.2), .removeFromParent()]))
                advance()
                guard playing else { return }
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = activeTouch, touches.contains(touch) { resetTouch() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { resetTouch() }

    private func resetTouch() { activeTouch = nil; lastTouch = nil }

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
