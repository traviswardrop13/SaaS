import SwiftUI
import SpriteKit
import UIKit

struct FruitSliceView: View {
    let onLifeLost: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.mayPlayArcadeCue) private var mayPlayCue
    @Environment(\.arcadeBuddy) private var arcadeBuddy
    @StateObject private var game: FruitSliceGame
    @StateObject private var cues = ArcadeCuePlayer()

    init(stage: Int = 0, onLifeLost: (() -> Void)? = nil, onRoundFinished: @escaping () -> Void = {}) {
        self.onLifeLost = onLifeLost
        _game = StateObject(wrappedValue: FruitSliceGame(stage: min(2, max(0, stage))))
    }

    private var paused: Bool { scenePhase != .active || power.speed <= 0 || game.hearts == 0 }

    var body: some View {
        ZStack(alignment: .top) {
            FruitOrchardBackdrop()
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            SpriteView(scene: game.scene, options: [.allowsTransparency])
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Fruit Slice")
                .accessibilityIdentifier("nativeFruitSliceBoard")
                .accessibilityValue("\(game.sliced) fruit sliced")
                .accessibilityHint("Double tap to slice a fruit.")
                .accessibilityAction {
                    if voiceOver, !paused { game.scene.accessibleSlice() }
                }
                .allowsHitTesting(!paused)
                .ignoresSafeArea(edges: .bottom)
            FruitStand(buddy: arcadeBuddy)
                .ignoresSafeArea(edges: .bottom)
            VStack(spacing: 8) {
                ArcadeRunHeader(symbol: "leaf.fill", count: game.longest, unit: "best fruit streak",
                                hearts: game.hearts, close: close)
                ArcadeBannerSlot().padding(.horizontal, 14)
                if game.sliced == 0 {
                    Text(voiceOver ? "Double tap to slice" : "Swipe through the fruit")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 9)
                        .background(Color(red: 0.03, green: 0.18, blue: 0.23).opacity(0.84), in: Capsule())
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .onAppear {
            game.scene.configure(level: arcadeRound?.level ?? 1, record: arcadeRound?.record)
            game.scene.setReduceMotion(reduceMotion)
            game.scene.resetClock()
            game.scene.isPaused = paused
            game.scene.enablesLives = onLifeLost != nil
            game.scene.prepareHearts(startingHearts)
            game.scene.setPower(power)
            game.prepareHaptics()
        }
        .task { await cues.prepare([.slash]) }
        #if DEBUG && os(iOS)
        .task { await FruitSliceAudioSmoke.run { game.scene.smokeSwipe() } }
        #endif
        .onDisappear {
            game.scene.isPaused = true
            game.scene.resetClock()
        }
        .onChange(of: game.sliced) { count in
            guard count > 0, !paused, !power.suppressesAudio else { return }
            cues.play(.slash, volume: power.effectsVolume, allowed: mayPlayCue)
        }
        .onChange(of: reduceMotion) { game.scene.setReduceMotion($0) }
        .onChange(of: paused) { paused in
            game.scene.isPaused = paused
            game.scene.resetClock()
        }
        .onChange(of: power) { game.scene.setPower($0) }
        .onChange(of: game.hearts) { if $0 == 0 { onLifeLost?() } }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: game.sliced > 0 && game.hearts > 0, hearts: game.hearts, score: game.longest))
    }

    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }
}

/// The counter the fruit jump out from behind, with Echo and the child's buddy
/// on it. It is a picture only: a finger goes straight through to the fruit.
private struct FruitStand: View {
    let buddy: String

    var body: some View {
        GeometryReader { area in
            let width = area.size.width
            let height = width * 545 / 1440
            let top = height * 0.45                              // the counter's edge in the painting
            let shown = min(height - top, area.size.height * 0.11)
            ZStack(alignment: .topLeading) {
                if let friend = NativeSetupArtworkLoader.image(path: "/assets/crafted/buddy-\(buddy)-peek.webp") {
                    let side = min(width * 0.24, area.size.height * 0.14)
                    Image(uiImage: friend).resizable().scaledToFit()
                        .frame(width: side, height: side * 0.75)
                        .offset(x: width * 0.05, y: top - side * 0.70)
                }
                if let stand = NativeSetupArtworkLoader.image(path: "/assets/crafted/fruit-stand-v2.webp") {
                    Image(uiImage: stand).resizable().frame(width: width, height: height)
                    Text("Fresh fruit!")
                        .font(.system(size: height * 0.15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .position(x: width * 0.5, y: height * 0.655)
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .offset(y: area.size.height - top - shown)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct FruitSliceStageProgress {
    private(set) var slicedFruit = 0
    private(set) var streak = 0
    private(set) var longest = 0

    mutating func slice() {
        slicedFruit += 1
        streak += 1
        longest = max(longest, streak)
    }

    mutating func miss() { streak = 0 }
}

private final class FruitSliceGame: ObservableObject {
    @Published private(set) var sliced = 0
    @Published private(set) var longest = 0
    @Published private(set) var hearts = 3
    let scene: FruitSliceScene
    private let sliceHaptic = UIImpactFeedbackGenerator(style: .light)
    private var lastHaptic: TimeInterval = 0

    init(stage: Int) {
        scene = FruitSliceScene(stage: stage)
        scene.onProgress = { [weak self] progress in
            guard let self else { return }
            self.sliced = progress.slicedFruit
            self.longest = progress.longest
            let now = ProcessInfo.processInfo.systemUptime
            guard now - self.lastHaptic > 0.07 else { return }
            self.sliceHaptic.impactOccurred(intensity: 0.7)
            self.sliceHaptic.prepare()
            self.lastHaptic = now
        }
        scene.onHearts = { [weak self] count in self?.hearts = count }
    }

    func prepareHaptics() { sliceHaptic.prepare() }
}

private final class FruitSliceScene: SKScene {
    private struct Fruit {
        let node: SKSpriteNode
        let held: Bool
        let gold: Bool
        let startX, endX, peak: CGFloat
        let duration: TimeInterval
        var age: TimeInterval = 0
        var radius: CGFloat { node.size.width / 2 }
    }

    var onProgress: ((FruitSliceStageProgress) -> Void)?
    var onHearts: ((Int) -> Void)?
    var enablesLives = false
    private let fruitNames = ["fruit-orange", "fruit-grapes", "fruit-lemon", "fruit-apple",
                              "fruit-kiwi", "fruit-strawberry", "fruit-watermelon"]
    private var textures: [String: SKTexture] = [:]
    private var edges: [String: SKTexture] = [:]
    private var fruit: [Fruit] = []
    private var previousTime: TimeInterval?
    private var activeTime: TimeInterval = 0
    private var spawnTime: TimeInterval = 0.28
    private var progress = FruitSliceStageProgress()
    private var thrown = 0
    private var tosses = 0
    private var level = 1
    private var record: NativeArcadeRoundRecord?
    private var reduceMotion = false
    private var activeTouch: UITouch?
    private var lastPoint: CGPoint?
    private var strokeTravel: CGFloat = 0
    private var strokeCount = 0
    private var lives = NativeArcadeLives()
    private var preparedHearts = false
    private var power = NativeArcadePowerEffect()
    private var initialFruit = false
    private var canPlay: Bool { !isPaused && lives.hearts > 0 && power.speed > 0 }

    init(stage: Int) {
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("FruitSliceScene is created in code.") }

    override func didMove(to view: SKView) {
        guard !initialFruit else { return }
        initialFruit = true
        throwFruit(held: true)
        refreshHint()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        resetClock()
        for item in fruit { position(item) }
        refreshHint()
    }

    func configure(level: Int, record: NativeArcadeRoundRecord?) {
        self.record = record
        self.level = NativeArcadeDifficulty.normalized(level)
    }

    func resetClock() {
        previousTime = nil
        activeTouch = nil
        lastPoint = nil
        strokeTravel = 0
        strokeCount = 0
    }

    func setReduceMotion(_ enabled: Bool) {
        reduceMotion = enabled
        if enabled { fruit.forEach { $0.node.removeAllActions(); $0.node.zRotation = 0 } }
        refreshHint()
    }

    func restart() {
        removeAllChildren()
        resetClock()
        fruit.removeAll()
        progress = FruitSliceStageProgress()
        power = NativeArcadePowerEffect()
        lives = NativeArcadeLives()
        preparedHearts = false
        activeTime = 0
        thrown = 0
        tosses = 0
        spawnTime = 0.28
        throwFruit(held: true)
        refreshHint()
    }

    func prepareHearts(_ count: Int) {
        guard !preparedHearts else { return }
        preparedHearts = true
        lives = NativeArcadeLives(startingHearts: count)
        onHearts?(lives.hearts)
    }

    func setPower(_ next: NativeArcadePowerEffect) {
        if (power.speed > 0) != (next.speed > 0) { resetClock() }
        power = next
    }

    override func update(_ currentTime: TimeInterval) {
        guard canPlay, progress.slicedFruit > 0 else { return }
        let dt = min(0.1, max(0, currentTime - (previousTime ?? currentTime)))
        previousTime = currentTime
        activeTime += dt
        let seconds = dt * power.speed
        for index in fruit.indices {
            fruit[index].age += seconds
            position(fruit[index])
        }
        var missed = false
        fruit.removeAll { item in
            guard !item.held && item.age >= item.duration else { return false }
            item.node.removeFromParent()
            if !item.gold { missed = true }
            return true
        }
        if missed {
            progress.miss()
            _ = record?.recordMove(qualifies: false)
            // Every fruit in a single toss lands together. Never debit more
            // than one heart, including during the earned slowdown.
            if enablesLives && lives.miss(at: activeTime, protected: false) {
                onHearts?(lives.hearts)
                if lives.hearts == 0 { resetClock(); return }
            }
        }
        spawnTime -= seconds
        guard spawnTime <= 0, fruit.count < 4 else { return }
        tosses += 1
        let pair = tosses >= 4 && tosses.isMultiple(of: 2)
        let triple = tosses >= 12 && tosses.isMultiple(of: 5)
        let count = triple ? 3 : pair ? 2 : 1
        let bonus = tosses.isMultiple(of: 8)
        for index in 0..<count {
            throwFruit(gold: bonus && index == count - 1, index: index, count: count)
        }
        spawnTime += [1.58, 1.48, 1.38][level - 1]
    }

    /// A normalized ballistic arc, parameterized by active simulation time.
    /// Changing the board size or speed never relaunches an airborne fruit.
    private func position(_ item: Fruit) {
        let base = min(65, max(26, min(size.width * 0.115, size.height * 0.095)))
        let radius = base * (item.held ? 1.24 : NativeArcadeDifficulty.fruitSize(level: level))
        item.node.size = CGSize(width: radius * 2, height: radius * 2)
        let unit = min(1, max(0, item.age / item.duration))
        let margin = min(size.width / 2, radius + 5)
        let x = margin + (size.width - 2 * margin) * (item.startX + (item.endX - item.startX) * unit)
        let y = min(size.height - radius - 79, size.height * item.peak)
        let ledge = max(4, size.height * 0.055)
        if item.held {
            item.node.position = CGPoint(x: size.width / 2, y: max(radius, size.height * 0.48))
        } else {
            item.node.position = CGPoint(x: x, y: ledge + (max(ledge, y) - ledge) * 4 * unit * (1 - unit))
            if !reduceMotion { item.node.zRotation = (item.startX > 0.5 ? -1 : 1) * unit * 2.1 }
        }
    }

    private func throwFruit(held: Bool = false, gold: Bool = false, index: Int = 0, count: Int = 1) {
        let name = fruitNames[thrown % fruitNames.count]
        thrown += 1
        let node: SKSpriteNode
        #if os(iOS)
        if let texture = textures[name] {
            node = SKSpriteNode(texture: texture)
        } else if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(name).webp") {
            let texture = SKTexture(image: image)
            textures[name] = texture
            edges[name] = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 192, height: 192)).image { page in
                let whole = CGRect(x: 0, y: 0, width: 192, height: 192)
                image.draw(in: whole)
                page.cgContext.setBlendMode(.sourceIn)
                page.cgContext.setFillColor(UIColor.white.cgColor)
                page.cgContext.fill(whole)
            })
            node = SKSpriteNode(texture: texture)
        } else {
            node = SKSpriteNode(imageNamed: "fruit-orange")
        }
        #else
        node = SKSpriteNode(imageNamed: name)
        #endif
        node.name = name
        node.zPosition = 5
        let center = (CGFloat(index) + 0.5) / CGFloat(count)
        let direction: CGFloat = (tosses / count).isMultiple(of: 2) ? -1 : 1
        let drift: CGFloat = count == 1 ? [0.24, 0.32, 0.13, 0.19][tosses % 4] : 0.11
        let peak: CGFloat = [0.61, 0.71, 0.65, 0.56][(tosses + index) % 4]
        let item = Fruit(node: node, held: held, gold: gold,
                         startX: center - direction * drift, endX: center + direction * drift,
                         peak: peak, duration: [2.28, 2.18, 2.08][level - 1])
        position(item)
        if gold {
            node.color = .yellow
            node.colorBlendFactor = 0.26
            let ring = SKShapeNode(circleOfRadius: item.radius * 1.06)
            ring.strokeColor = .white
            ring.fillColor = SKColor(red: 1, green: 0.8, blue: 0.05, alpha: 0.65)
            ring.lineWidth = 3
            ring.zPosition = -1
            node.addChild(ring)
        }
        if !gold, let texture = edges[name] {
            // A white edge, like a sticker, so fruit stands out from the trees.
            let edge = SKSpriteNode(texture: texture, size: CGSize(width: node.size.width * 1.09, height: node.size.height * 1.09))
            edge.zPosition = -1
            node.addChild(edge)
        }
        fruit.append(item)
        addChild(node)
        if held && !reduceMotion {
            node.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 7, duration: 0.7),
                .moveBy(x: 0, y: -7, duration: 0.7)
            ])), withKey: "float")
        }
    }

    private func refreshHint() {
        childNode(withName: "swipe-guide")?.removeFromParent()
        guard !reduceMotion, progress.slicedFruit == 0,
              let apple = fruit.first(where: { $0.held }) else { return }
        let guide = SKShapeNode(circleOfRadius: 14)
        guide.name = "swipe-guide"
        guide.fillColor = .white
        guide.strokeColor = SKColor(red: 0.45, green: 0.26, blue: 0.16, alpha: 0.80)
        guide.lineWidth = 3
        guide.zPosition = 7
        let span = min(apple.radius * 2.45, size.width * 0.38)
        let center = apple.node.position
        let start = CGPoint(x: center.x - span, y: center.y - span * 0.35)
        guide.position = start
        guide.alpha = 0
        addChild(guide)
        guide.run(.repeatForever(.sequence([
            .move(to: start, duration: 0),
            .group([.moveBy(x: span * 2, y: span * 0.70, duration: 1.05),
                    .sequence([.fadeIn(withDuration: 0.15), .wait(forDuration: 0.7), .fadeOut(withDuration: 0.2)])]),
            .wait(forDuration: 0.35)
        ])))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard canPlay, activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        strokeCount = 0
        strokeTravel = 0
        lastPoint = touch.location(in: self)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard canPlay, let touch = activeTouch, touches.contains(touch) else { return }
        moveTouch(to: touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        if canPlay { moveTouch(to: touch.location(in: self)) }
        activeTouch = nil
        lastPoint = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        lastPoint = nil
    }

    func accessibleSlice() {
        guard canPlay, let item = fruit.first else { return }
        strokeCount = 0
        cutFruit(item, angle: .pi / 8)
        onProgress?(progress)
    }

    #if DEBUG && os(iOS)
    /// One stroke through every fruit in the air, for the audio smoke run.
    func smokeSwipe() -> Int {
        guard canPlay, activeTouch == nil, !fruit.isEmpty else { return 0 }
        let before = progress.slicedFruit
        strokeCount = 0
        strokeTravel = 0
        for target in fruit.map(\.node.position) {
            lastPoint = CGPoint(x: target.x - 40, y: target.y - 15)
            moveTouch(to: CGPoint(x: target.x + 40, y: target.y + 15))
        }
        lastPoint = nil
        return progress.slicedFruit - before
    }
    #endif

    private func moveTouch(to end: CGPoint) {
        guard let start = lastPoint, start != end else { return }
        let dx = end.x - start.x, dy = end.y - start.y
        strokeTravel += sqrt(dx * dx + dy * dy)
        drawTrail(from: start, to: end)
        lastPoint = end
        guard strokeTravel >= 18 else { return }
        // Intersect the entire swipe, including a diagonal between frames.
        let hits = fruit.filter { item in
            distanceSquared(from: item.node.position, to: start, end) <= item.radius * item.radius
        }
        guard !hits.isEmpty else { return }
        let angle = atan2(dy, dx)
        for hit in hits { cutFruit(hit, angle: angle) }
        onProgress?(progress)
    }

    private func cutFruit(_ hit: Fruit, angle: CGFloat) {
        _ = record?.recordMove(qualifies: true)
        fruit.removeAll { $0.node === hit.node }
        progress.slice()
        strokeCount += 1
        if hit.held { childNode(withName: "swipe-guide")?.removeFromParent() }
        if hit.gold || strokeCount > 1 || progress.streak.isMultiple(of: 5) {
            childNode(withName: "combo")?.removeFromParent()
            let sign = SKLabelNode(fontNamed: "AvenirNext-Heavy")
            sign.name = "combo"
            sign.fontColor = hit.gold ? .yellow : .white
            sign.fontSize = min(25, size.width * 0.058)
            sign.text = hit.gold ? "Golden!" : strokeCount > 1 ? "\(strokeCount) in one swipe!" : "\(progress.streak) in a row!"
            sign.position = CGPoint(x: size.width / 2, y: size.height - 132)
            sign.zPosition = 22
            addChild(sign)
            sign.run(.sequence([.wait(forDuration: 0.50), .fadeOut(withDuration: 0.22), .removeFromParent()]))
        }
        split(hit.node, angle: angle)
        splash(for: hit)
        hit.node.removeFromParent()
    }

    private func distanceSquared(from point: CGPoint, to start: CGPoint, _ end: CGPoint) -> CGFloat {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = dx * dx + dy * dy
        let along = length > 0 ? min(1, max(0, ((point.x - start.x) * dx + (point.y - start.y) * dy) / length)) : 0
        let x = point.x - start.x - along * dx
        let y = point.y - start.y - along * dy
        return x * x + y * y
    }

    private func drawTrail(from start: CGPoint, to end: CGPoint) {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = max(1, hypot(dx, dy))
        let wing = CGPoint(x: -dy * 4 / length, y: dx * 4 / length)
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: CGPoint(x: end.x + wing.x, y: end.y + wing.y))
        path.addLine(to: CGPoint(x: end.x - wing.x, y: end.y - wing.y))
        path.closeSubpath()
        let trail = SKShapeNode(path: path)
        trail.strokeColor = SKColor(red: 0.55, green: 1, blue: 0.93, alpha: 0.84)
        trail.fillColor = .white
        trail.lineWidth = 3
        trail.lineJoin = .round
        trail.zPosition = 20
        addChild(trail)
        trail.run(.sequence([.fadeOut(withDuration: reduceMotion ? 0.07 : 0.16), .removeFromParent()]))
    }

    private func split(_ original: SKSpriteNode, angle: CGFloat) {
        guard let texture = original.texture else { return }
        if reduceMotion {
            let flash = SKSpriteNode(texture: texture)
            flash.size = original.size
            flash.position = original.position
            flash.zPosition = 8
            addChild(flash)
            flash.run(.sequence([.fadeOut(withDuration: 0.16), .removeFromParent()]))
            return
        }
        // Clip the full image in swipe space. The cut follows the child's
        // diagonal even if the fruit itself was spinning at contact.
        for direction: CGFloat in [-1, 1] {
            let half = SKCropNode()
            let mask = SKSpriteNode(color: .white, size: CGSize(width: original.size.width * 2, height: original.size.height))
            mask.anchorPoint = CGPoint(x: 0.5, y: direction < 0 ? 1 : 0)
            half.maskNode = mask
            let paint = SKSpriteNode(texture: texture)
            paint.name = original.name
            paint.size = original.size
            paint.zRotation = original.zRotation - angle
            half.addChild(paint)
            half.position = original.position
            half.zRotation = angle
            half.zPosition = 8
            addChild(half)
            let dx = -sin(angle) * direction * 65
            let dy = cos(angle) * direction * 65
            half.run(.sequence([
                .group([
                    .sequence([.moveBy(x: dx * 0.35, y: dy * 0.35 + 16, duration: 0.16),
                               .moveBy(x: dx * 0.65, y: dy * 0.65 - 95, duration: 0.32)]),
                    .rotate(byAngle: direction * 0.8, duration: 0.48),
                    .sequence([.wait(forDuration: 0.16), .fadeOut(withDuration: 0.32)])
                ]),
                .removeFromParent()
            ]))
        }
    }

    private func splash(for hit: Fruit) {
        let point = hit.node.position
        let juice: SKColor
        switch hit.node.name {
        case "fruit-grapes": juice = .init(red: 0.75, green: 0.42, blue: 1, alpha: 1)
        case "fruit-lemon": juice = .init(red: 1, green: 0.87, blue: 0.18, alpha: 1)
        case "fruit-kiwi": juice = .init(red: 0.48, green: 0.77, blue: 0.12, alpha: 1)
        case "fruit-orange": juice = .init(red: 1, green: 0.57, blue: 0.08, alpha: 1)
        default: juice = .init(red: 1, green: 0.26, blue: 0.36, alpha: 1)
        }
        let burst = SKShapeNode(circleOfRadius: 12)
        burst.position = point
        burst.fillColor = juice
        burst.strokeColor = .clear
        burst.alpha = 0.7
        burst.zPosition = 10
        addChild(burst)
        let actions: [SKAction] = reduceMotion
            ? [.fadeOut(withDuration: 0.12)]
            : [.scale(to: 3.5, duration: 0.20), .fadeOut(withDuration: 0.20)]
        burst.run(.sequence([.group(actions), .removeFromParent()]))
        guard !reduceMotion else { return }
        let count = hit.gold ? 16 : 10
        for index in 0..<count {
            let angle = CGFloat(index) * 2 * .pi / CGFloat(count)
            let drop = SKShapeNode(circleOfRadius: CGFloat.random(in: 3...6))
            drop.position = point
            drop.fillColor = hit.gold && index.isMultiple(of: 2) ? .yellow : juice
            drop.strokeColor = .clear
            drop.zPosition = 9
            addChild(drop)
            drop.run(.sequence([.group([
                .moveBy(x: cos(angle) * 70, y: sin(angle) * 70 + 8, duration: 0.32),
                .fadeOut(withDuration: 0.32)
            ]), .removeFromParent()]))
        }
    }
}
