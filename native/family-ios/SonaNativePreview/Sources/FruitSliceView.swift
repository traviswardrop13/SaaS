import SwiftUI
import SpriteKit
import UIKit

struct FruitSliceView: View {
    let stage: Int
    let onRoundFinished: () -> Void
    let onLifeLost: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.guidedReplay) private var guidedReplay
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.guidedArcadeRestoredLives) private var restoredLives
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arcadeBuddy) private var arcadeBuddy
    @StateObject private var game: FruitSliceGame
    private let sand = Color(red: 1, green: 0.98, blue: 0.93)

    /// The host remounts this view for stages 0, 1 and 2, keeping the two
    /// between-wave speech checkpoints outside the gesture-only game scene.
    init(stage: Int = 0, onLifeLost: (() -> Void)? = nil, onRoundFinished: @escaping () -> Void = {}) {
        self.stage = min(2, max(0, stage))
        self.onRoundFinished = onRoundFinished
        self.onLifeLost = onLifeLost
        _game = StateObject(wrappedValue: FruitSliceGame(stage: min(2, max(0, stage))))
    }

    var body: some View {
        ZStack {
            SpriteView(scene: game.scene)
                .ignoresSafeArea(edges: [.top, .horizontal])
                .accessibilityLabel("Fruit Slice. Swipe across the fruit to slice it.")
                .accessibilityIdentifier("nativeFruitSliceBoard")
                .accessibilityValue(game.finished ? "\(game.sliced) fruit sliced" : (game.isFinale ? "\(game.finaleCuts) of \(game.giantGoal) watermelon swipes" : "\(game.wavePoints) of \(game.normalGoal) wave points"))
                .allowsHitTesting(!game.finished)

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .bold))
                            .frame(width: 46, height: 46)
                            .background(sand, in: Circle())
                    }
                    .accessibilityLabel("Back to games")
                    .accessibilityIdentifier("nativeFruitSliceClose")

                    HStack(spacing: 3) {
                        Image(game.isFinale ? "giant-watermelon" : "fruit-apple")
                            .resizable().scaledToFit().frame(width: 25, height: 25)
                            .accessibilityHidden(true)
                        Text(game.isFinale ? "\(game.finaleCuts)/\(game.giantGoal)" : "\(game.sliced)")
                            .monospacedDigit()
                            .accessibilityLabel(game.isFinale ? "\(game.finaleCuts) watermelon cuts" : "\(game.sliced) fruit sliced")
                            .accessibilityIdentifier("nativeFruitSliceCount")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 44)
                    .background(sand, in: RoundedRectangle(cornerRadius: 17))
                    .allowsHitTesting(false)

                    if onLifeLost != nil && !game.isFinale && !game.finished {
                        NativeArcadeHearts(count: game.hearts)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(sand, in: Capsule())
                            .allowsHitTesting(false)
                    } else { Spacer(minLength: 0) }

                    VStack(spacing: 3) {
                        Text(game.isFinale ? "Giant melon" : "Wave \(stage + 1)")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                        ProgressView(value: Double(game.isFinale ? game.finaleCuts : game.wavePoints),
                                     total: Double(game.isFinale ? game.giantGoal : game.normalGoal))
                            .tint(SonaPalette.teal)
                            .accessibilityLabel(game.isFinale ? "Watermelon cuts" : "Round progress")
                            .accessibilityValue(game.finished ? "Complete" : (game.isFinale ? "\(game.finaleCuts) of \(game.giantGoal) swipes" : "\(game.wavePoints) of \(game.normalGoal) wave points"))
                    }
                    .frame(minWidth: 54, maxWidth: 86)
                    .padding(.horizontal, 11)
                    .frame(height: 44)
                    .background(sand, in: RoundedRectangle(cornerRadius: 17))
                    .allowsHitTesting(false)
                }
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.75)
                .shadow(color: .black.opacity(0.16), radius: 1, y: 3)

                if game.isFinale || game.wavePoints == 0 {
                    Text(game.isFinale ? "Swipe across the watermelon!" : "Swipe across the fruit!")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(sand, in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 3)
                        .allowsHitTesting(false)
                }
                Spacer()
            }
            .foregroundStyle(SonaPalette.ink)
            .padding(.horizontal, 12)
            .padding(.top, 8)

            if game.finished && game.isFinalStage {
                Color.black.opacity(0.22).ignoresSafeArea()
                VStack(spacing: 16) {
                    Image("giant-watermelon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150, height: 136)
                        .accessibilityHidden(true)
                    Text("You sliced the giant watermelon!")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("nativeFruitSliceFinish")
                    Button("Play again") {
                        if let guidedReplay { guidedReplay() }
                        else { game.restart() }
                    }
                        .buttonStyle(FruitSliceButtonStyle(reduceMotion: reduceMotion))
                        .accessibilityIdentifier("nativeFruitSliceReplay")
                    Button("Back home", action: close)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .frame(minHeight: 48)
                        .accessibilityIdentifier("nativeFruitSliceHome")
                }
                .foregroundStyle(SonaPalette.ink)
                .padding(28)
                .frame(maxWidth: 340)
                .background(sand, in: RoundedRectangle(cornerRadius: 28))
                .shadow(color: .black.opacity(0.18), radius: 28, y: 12)
                .padding(24)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: game.finished)
        .onAppear {
            game.configure(level: arcadeRound?.level ?? 1, record: arcadeRound?.record)
            game.scene.setReduceMotion(reduceMotion)
            game.scene.resetClock()
            game.scene.isPaused = scenePhase != .active
            game.scene.enablesLives = onLifeLost != nil
            game.scene.prepareHearts(startingHearts)
            game.scene.setPower(power, allowBurst: false)
            game.prepareHaptics()
        }
        #if os(iOS)
        .task(id: arcadeBuddy) {
            guard let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/buddy-\(arcadeBuddy)-peek.webp"),
                  !Task.isCancelled else { return }
            game.scene.showBuddy(SKTexture(image: image))
        }
        #endif
        .onDisappear {
            game.scene.isPaused = true
            game.scene.resetClock()
        }
        .onChange(of: reduceMotion) { game.scene.setReduceMotion($0) }
        .onChange(of: game.finished) { finished in
            if finished { onRoundFinished() }
        }
        .onChange(of: scenePhase) { phase in
            game.scene.isPaused = phase != .active
            game.scene.resetClock()
        }
        .onChange(of: power) { game.scene.setPower($0, allowBurst: scenePhase == .active) }
        .onChange(of: restoredLives) { _ in game.scene.restoreLife() }
        .onChange(of: game.hearts) { if $0 == 0 { onLifeLost?() } }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: !game.isFinale && !game.finished && game.hearts > 0,
            fractionComplete: Double(game.wavePoints) / Double(game.normalGoal),
            clearsPower: game.isFinale, hearts: game.hearts))
    }

    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }
}

private struct FruitSliceButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 23, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(SonaPalette.teal, in: RoundedRectangle(cornerRadius: 18))
            .shadow(color: Color.black.opacity(0.12), radius: 0, y: configuration.isPressed ? 1 : 4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
    }
}

// MARK: - Gesture-earned stage progress

/// Fruit and giant cuts require intersections. The original active-time
/// cap can end a normal wave without awarding a slice or a speech rep.
private struct FruitSliceStageProgress {
    let stage: Int
    let normalGoal: Int
    let giantGoal: Int
    private(set) var normalEnded = false
    private(set) var normalSliced = 0
    private(set) var wavePoints = 0
    private(set) var bonusSliced = 0
    private(set) var giantCuts = 0
    private var giantEntryStroke = 0
    private var lastGiantStroke = 0

    init(stage: Int, level: Int = 1) {
        self.stage = min(2, max(0, stage))
        normalGoal = NativeArcadeDifficulty.sliceWave(level: level, stage: self.stage).goal
        giantGoal = self.stage == 2 ? NativeArcadeDifficulty.watermelonCuts(level: level) : 0
    }
    var isFinale: Bool { giantGoal > 0 && normalEnded && giantCuts < giantGoal }
    var isComplete: Bool { normalEnded && (giantGoal == 0 || giantCuts == giantGoal) }

    mutating func endNormal(at stroke: Int) {
        guard !normalEnded else { return }
        normalEnded = true
        giantEntryStroke = stroke
    }
    var slicedFruit: Int { normalSliced + bonusSliced + (giantGoal > 0 && giantCuts == giantGoal ? 1 : 0) }

    mutating func sliceBonus() {
        if !normalEnded { bonusSliced += 1 }
    }

    mutating func sliceNormal(stroke: Int, gold: Bool) -> Bool {
        guard stroke > 0, !normalEnded else { return false }
        normalSliced += 1
        // A golden fruit moves the wave by three but is still just one fruit.
        wavePoints = min(normalGoal, wavePoints + (gold ? 3 : 1))
        if wavePoints == normalGoal { endNormal(at: stroke) }
        return true
    }
    mutating func cutGiant(stroke: Int) -> Bool {
        guard isFinale, stroke > giantEntryStroke, stroke > lastGiantStroke else { return false }
        lastGiantStroke = stroke
        giantCuts += 1
        return true
    }
}

private final class FruitSliceGame: ObservableObject {
    let stage: Int
    @Published private(set) var normalGoal: Int
    @Published private(set) var giantGoal = 5
    @Published var sliced = 0
    @Published var wavePoints = 0
    @Published var finaleCuts = 0
    @Published var finished = false
    @Published var hearts = 3
    let scene: FruitSliceScene
    var isFinalStage: Bool { stage == 2 }
    @Published private(set) var isFinale = false
    private let sliceHaptic = UIImpactFeedbackGenerator(style: .light)
    private let finishHaptic = UINotificationFeedbackGenerator()
    private var lastHaptic: TimeInterval = 0

    init(stage: Int) {
        let plan = FruitSliceStageProgress(stage: stage)
        self.stage = plan.stage
        normalGoal = plan.normalGoal
        scene = FruitSliceScene(stage: plan.stage)
        scene.onProgress = { [weak self] progress in
            DispatchQueue.main.async {
                guard let self else { return }
                self.sliced = progress.slicedFruit
                self.wavePoints = progress.wavePoints
                self.finaleCuts = progress.giantCuts
                self.isFinale = progress.isFinale
                let now = ProcessInfo.processInfo.systemUptime
                if !progress.isComplete && now - self.lastHaptic > 0.07 {
                    self.sliceHaptic.impactOccurred(intensity: 0.7)
                    self.sliceHaptic.prepare()
                    self.lastHaptic = now
                }
            }
        }
        scene.onFinish = { [weak self] in
            DispatchQueue.main.async {
                guard let self, !self.finished else { return }
                self.finished = true
                self.finishHaptic.notificationOccurred(.success)
            }
        }
        scene.onHearts = { [weak self] count in
            DispatchQueue.main.async { self?.hearts = count }
        }
    }

    func configure(level: Int, record: NativeArcadeRoundRecord?) {
        normalGoal = NativeArcadeDifficulty.sliceWave(level: level, stage: stage).goal
        giantGoal = NativeArcadeDifficulty.watermelonCuts(level: level)
        scene.configure(level: level, record: record)
    }

    func prepareHaptics() {
        sliceHaptic.prepare()
        finishHaptic.prepare()
    }

    func restart() {
        sliced = 0
        wavePoints = 0
        finaleCuts = 0
        isFinale = false
        finished = false
        hearts = 3
        lastHaptic = 0
        scene.restart()
        prepareHaptics()
    }
}

private final class FruitSliceScene: SKScene {

    private struct Fruit {
        let node: SKSpriteNode
        let radius: CGFloat
        var velocity: CGVector
        let spin: CGFloat
        let held: Bool
        let isFinale: Bool
        let isBonus: Bool
        var gold = false
    }

    var onProgress: ((FruitSliceStageProgress) -> Void)?
    var onFinish: (() -> Void)?
    var onHearts: ((Int) -> Void)?
    var enablesLives = false
    // The portrait orchard and foreground counter are separate paintings.
    private let jungle = SKSpriteNode(imageNamed: "orchard")
    private let stand = SKSpriteNode(imageNamed: "fruit-stand")
    private let buddy = SKSpriteNode()
    private let sign = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private var wells: [SKSpriteNode] = []
    private var restockTime = Array(repeating: 0.0, count: 5)
    private var standWidth: CGFloat { min(size.width, 560, size.height * 0.98) }
    private var ledge: CGFloat { standWidth * 0.1979 }
    private var streak = 0
    private let fruitNames = ["fruit-apple", "fruit-orange", "fruit-strawberry", "fruit-kiwi", "fruit-watermelon"]
    private var fruit: [Fruit] = []
    private var previousTime: TimeInterval?
    private var spawnTime: TimeInterval = 0.25
    private var progress: FruitSliceStageProgress
    private var thrown = 0
    private var level = 1
    private var wavePlay: TimeInterval = 0
    private var missRun = 0
    private var record: NativeArcadeRoundRecord?
    private var wave: NativeArcadeDifficulty.Wave { NativeArcadeDifficulty.sliceWave(level: level, stage: progress.stage) }
    private var sentFinish = false
    private var reduceMotion = false
    private var activeTouch: UITouch?
    private var lastPoint: CGPoint?
    private var stroke = 0
    private var strokeTravel: CGFloat = 0
    private var lives = NativeArcadeLives()
    private var preparedHearts = false
    private var power = NativeArcadePowerEffect()
    private var isSuperSlice: Bool { power.earnedBoost && !progress.normalEnded }
    private var lastBurstRevision = 0
    // Only nodes from the earned five-fruit toss may be struck. A normal
    // fruit under the bolt is scenery to it, even on the very last wave point.
    private struct LightningSweep {
        var targets: [SKSpriteNode] = []
        var elapsed: TimeInterval = 0
        var next = 0
        var previous: CGPoint?
    }
    private var sweep: LightningSweep?
    private var gravity: CGFloat { max(620, size.height * 0.88) }

    init(stage: Int) {
        progress = FruitSliceStageProgress(stage: stage)
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.73, green: 0.90, blue: 0.91, alpha: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("FruitSliceScene is created in code.")
    }

    override func didMove(to view: SKView) {
        guard jungle.parent == nil else { return }
        jungle.zPosition = -20
        addChild(jungle)
        stand.zPosition = -5
        stand.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(stand)
        sign.verticalAlignmentMode = .center
        sign.zPosition = 1
        stand.addChild(sign)
        buddy.anchorPoint = CGPoint(x: 0, y: 0)
        buddy.zPosition = 1
        stand.addChild(buddy)
        for name in fruitNames {
            let stock = SKSpriteNode(imageNamed: name)
            stock.zPosition = 1
            stand.addChild(stock)
            wells.append(stock)
        }
        layoutArt()
        serveFruit(named: "fruit-apple", radiusScale: 1.15)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        layoutArt()
        guard oldSize.width > 0, oldSize.height > 0, size.width > 0, size.height > 0 else { return }
        resetClock()
        sweep?.previous = nil
        clearBolts()
        defer { refreshHint() }
        for item in fruit {
            if item.held {
                item.node.position = CGPoint(x: size.width / 2, y: size.height * 0.47)
            } else {
                let p = item.node.position
                item.node.position = CGPoint(x: p.x * size.width / oldSize.width, y: p.y * size.height / oldSize.height)
            }
        }
    }

    private func layoutArt() {
        guard size.width > 0, size.height > 0 else { return }
        let original = jungle.texture?.size() ?? size
        let scale = max(size.width / max(original.width, 1), size.height / max(original.height, 1))
        jungle.size = CGSize(width: original.width * scale, height: original.height * scale)
        jungle.position = CGPoint(x: size.width / 2, y: jungle.size.height / 2)
        stand.size = CGSize(width: standWidth, height: standWidth * 545 / 1440)
        stand.position = CGPoint(x: size.width / 2, y: 0)
        buddy.position = CGPoint(x: -standWidth / 2, y: standWidth * 0.2007)
        buddy.size = CGSize(width: standWidth * 0.23, height: standWidth * 0.23 * 0.75)
        sign.fontSize = standWidth * 0.045
        sign.text = "Swipe to slice!"
        sign.position = CGPoint(x: 0, y: standWidth * 0.1325)
        let side = min(40, standWidth * 0.10)
        for (index, stock) in wells.enumerated() {
            stock.size = CGSize(width: side, height: side)
            stock.position = CGPoint(x: standWidth * (-0.23 + CGFloat(index) * 0.11), y: ledge + side * 0.45)
        }
    }

    func showBuddy(_ texture: SKTexture) { buddy.texture = texture }

    private func restock(_ delta: TimeInterval) {
        for index in wells.indices where wells[index].isHidden {
            restockTime[index] -= delta
            if restockTime[index] <= 0 {
                let stock = wells[index]
                stock.isHidden = false
                if !reduceMotion {
                    stock.setScale(0.5)
                    stock.run(.sequence([.scale(to: 1.16, duration: 0.17), .scale(to: 1, duration: 0.12)]))
                }
            }
        }
    }

    func configure(level: Int, record: NativeArcadeRoundRecord?) {
        self.record = record
        guard self.level != level, !progress.normalEnded, progress.normalSliced == 0 else { return }
        self.level = level
        progress = FruitSliceStageProgress(stage: progress.stage, level: level)
    }

    func resetClock() {
        previousTime = nil
        activeTouch = nil
        lastPoint = nil
        strokeTravel = 0
    }

    func setReduceMotion(_ enabled: Bool) {
        reduceMotion = enabled
        if enabled { clearBolts() }
        if enabled {
            fruit.forEach { $0.node.removeAction(forKey: "float") }
            wells.forEach { $0.removeAllActions(); $0.setScale(1) }
        }
        refreshHint()
    }

    func restart() {
        children.filter { $0 !== jungle && $0 !== stand }.forEach { $0.removeFromParent() }
        fruit.removeAll()
        sweep = nil
        power = NativeArcadePowerEffect()
        progress = FruitSliceStageProgress(stage: progress.stage, level: level)
        thrown = 0; missRun = 0; wavePlay = 0
        streak = 0
        sign.removeAllActions()
        sign.text = "Swipe to slice!"
        wells.forEach { $0.removeAllActions(); $0.setScale(1); $0.isHidden = false }
        lives = NativeArcadeLives()
        sentFinish = false
        stroke = 0
        spawnTime = 0.25
        resetClock()
        serveFruit(named: "fruit-apple", radiusScale: 1.15)
    }

    func prepareHearts(_ count: Int) {
        guard !preparedHearts else { return }
        preparedHearts = true
        lives = NativeArcadeLives(startingHearts: count)
        onHearts?(lives.hearts)
    }

    override func update(_ currentTime: TimeInterval) {
        guard !isPaused, !progress.isComplete, lives.hearts > 0 else { return }
        let delta = min(currentTime - (previousTime ?? currentTime), 0.05)
        previousTime = currentTime
        if !progress.normalEnded {
            restock(max(0, delta))
            wavePlay += max(0, delta)
            if wavePlay >= 45 {
                progress.endNormal(at: stroke)
                if progress.isFinale { serveFinale() }
                reportProgress()
                return
            }
        }
        let seconds = CGFloat(max(delta, 0) * (isSuperSlice ? power.speed : 1))
        let fall = gravity
        for index in fruit.indices {
            if fruit[index].held { continue }
            fruit[index].velocity.dy -= fall * seconds
            fruit[index].node.position.x += fruit[index].velocity.dx * seconds
            fruit[index].node.position.y += fruit[index].velocity.dy * seconds
            fruit[index].node.zRotation += fruit[index].spin * seconds
        }
        var missedNormalFruit = false
        fruit.removeAll { item in
            let gone = item.node.position.y < -item.radius * 3 && item.velocity.dy < 0
            if gone {
                item.node.removeFromParent()
                if !item.isBonus { missedNormalFruit = true }
            }
            return gone
        }
        guard !progress.normalEnded else { return }
        if sweep != nil { advanceLightning(by: max(0, delta)) }
        if missedNormalFruit && !power.protectsHearts {
            missRun += 1
            streak = 0
            _ = record?.recordMove(qualifies: false)
        }
        if missedNormalFruit && progress.normalSliced > 0 && enablesLives && lives.miss(at: currentTime, protected: power.protectsHearts) {
            onHearts?(lives.hearts)
            if lives.hearts == 0 { resetClock(); return }
        }
        spawnTime -= Double(seconds)
        if spawnTime <= 0 {
            if isSuperSlice && fruit.count < 8 {
                let bonusCount = thrown.isMultiple(of: 2) ? 3 : 2
                for _ in 0..<bonusCount { throwFruit(bonus: true) }
                spawnTime = wave.tossInterval * 0.45
            } else if !isSuperSlice {
                let help = missRun >= 2
                let limit = help ? 1 : wave.maximumPerToss
                let normal = fruit.filter { !$0.isBonus && !$0.held }.count
                if normal < limit {
                    let requested = help ? 1 : 1 + (Bool.random() ? 1 : 0) + (Bool.random() ? 1 : 0)
                    for _ in 0..<min(limit - normal, requested) {
                        throwFruit(gold: !help && Double.random(in: 0..<1) < wave.goldChance, assisted: help)
                    }
                    spawnTime = help ? NativeArcadeDifficulty.sliceWave(level: 1, stage: progress.stage).tossInterval * 1.25 : wave.tossInterval
                }
            }
        }
    }

    func setPower(_ effect: NativeArcadePowerEffect, allowBurst: Bool) {
        if effect.earnedBoost && effect.revision <= lastBurstRevision { return }
        power = effect
        refreshHint()
        guard isSuperSlice else {
            sweep = nil
            clearBolts()
            return
        }
        lastBurstRevision = effect.revision
        guard allowBurst, !isPaused, lives.hearts > 0 else { return }
        var bolt = LightningSweep()
        // Stagger the two rows so that the lightning leaves a golden fruit
        // and a second bonus fruit within easy reach of a rainbow swipe.
        for index in 0..<5 {
            throwFruit(bonus: true, gold: index == 1)
            let i = fruit.count - 1
            let marked = index.isMultiple(of: 2)
            let x = size.width * (0.15 + CGFloat(index) * 0.175)
            let y = size.height * (marked ? (index == 2 ? 0.32 : 0.25) : 0.12)
            fruit[i].node.position = CGPoint(x: x, y: y)
            fruit[i].velocity = CGVector(dx: (size.width / 2 - x) * 0.18,
                dy: sqrt(2 * gravity * size.height * (marked ? 0.19 : 0.36)))
            if marked { bolt.targets.append(fruit[i].node) }
        }
        sweep = bolt
        spawnTime = wave.tossInterval * 0.45
    }

    private func advanceLightning(by seconds: TimeInterval) {
        guard var bolt = sweep, isSuperSlice else { return }
        bolt.elapsed += seconds
        // Use active frame time, never a dispatch timer. Swipes can beat
        // lightning to any target, in which case it is simply skipped.
        let gap: TimeInterval = reduceMotion ? 0 : 0.13
        while bolt.next < bolt.targets.count && bolt.elapsed >= 0.18 + Double(bolt.next) * gap {
            let target = bolt.targets[bolt.next]
            bolt.next += 1
            guard let hit = fruit.first(where: { $0.node === target && $0.isBonus }) else { continue }
            let start = bolt.previous ?? CGPoint(x: size.width * 0.26, y: size.height * 0.67)
            let end = target.position
            if !reduceMotion { drawBolt(from: start, to: end) }
            bolt.previous = end
            cutFruit(hit)
            reportProgress()
        }
        sweep = bolt.next < bolt.targets.count ? bolt : nil
    }

    private func clearBolts() {
        children.filter { $0.name == "super-slice-bolt" }.forEach { $0.removeFromParent() }
    }

    private func drawBolt(from start: CGPoint, to end: CGPoint) {
        let path = CGMutablePath()
        path.move(to: start)
        let dx = end.x - start.x, dy = end.y - start.y
        let unit = min(0.11, 24 / max(1, hypot(dx, dy)))
        // A solid, outlined zigzag is legible over both foliage and sky.
        // Each segment fades once. There is no screen flash or strobing.
        for (t, bend): (CGFloat, CGFloat) in [(0.28,-0.6),(0.48,0.7),(0.46,-1),(0.72,0.65)] {
            path.addLine(to: CGPoint(x: start.x + dx*t - dy*bend*unit, y: start.y + dy*t + dx*bend*unit))
        }
        path.addLine(to: end)
        let line = SKNode()
        line.name = "super-slice-bolt"
        line.zPosition = 12
        let colors = [SKColor(red: 0.14, green: 0.19, blue: 0.50, alpha: 0.88),
                      SKColor(red: 1, green: 0.73, blue: 0.08, alpha: 1), .white]
        for (index, color) in colors.enumerated() {
            let arc = SKShapeNode(path: path)
            arc.strokeColor = color
            arc.lineCap = .round
            arc.lineJoin = .round
            arc.lineWidth = [14, 10, 4][index]
            arc.zPosition = CGFloat(index)
            line.addChild(arc)
        }
        addChild(line)
        line.run(.sequence([.wait(forDuration: 0.16), .fadeOut(withDuration: 0.32), .removeFromParent()]))
    }

    func restoreLife() {
        guard lives.hearts == 0 else { return }
        lives.restore(at: ProcessInfo.processInfo.systemUptime)
        onHearts?(lives.hearts)
        resetClock()
    }

    private func throwFruit(bonus: Bool = false, gold: Bool = false, assisted: Bool = false) {
        // A throw starts at the same painted fruit that leaves the counter.
        // A bonus fan can exceed the stock, in which case it starts below.
        let well = (0..<wells.count).map { (thrown + $0) % wells.count }.first { !wells[$0].isHidden }
        let name = fruitNames[well ?? (thrown % fruitNames.count)]
        thrown += 1
        let sizeScale = assisted ? 1.3 : NativeArcadeDifficulty.fruitSize(level: level)
        let radius = min(max(size.width * 0.11, 30), 54) * sizeScale
        let node = SKSpriteNode(imageNamed: name)
        node.userData = ["kind": name]
        if gold {
            node.color = .yellow
            node.colorBlendFactor = 0.35
            let ring = SKShapeNode(circleOfRadius: radius * 1.07)
            ring.strokeColor = .white
            ring.fillColor = SKColor(red: 1, green: 0.8, blue: 0.05, alpha: 0.65)
            ring.lineWidth = 3
            ring.zPosition = -1
            node.addChild(ring)
        }
        node.size = CGSize(width: radius * 2, height: radius * 2)
        let margin = radius + 12
        let left = min(margin, size.width / 2)
        let right = max(left, size.width - margin)
        if let well {
            let stock = wells[well]
            node.position = stock.position.applying(CGAffineTransform(translationX: stand.position.x, y: 0))
            stock.isHidden = true
            restockTime[well] = 2.4
        } else {
            node.position = CGPoint(x: CGFloat.random(in: left...right), y: -radius)
        }
        node.zPosition = 5
        addChild(node)
        let rise = max(160, min(size.height * 0.67, size.height - 170))
        let lift = max(80, rise - node.position.y)
        let velocity = CGVector(dx: (node.position.x - size.width / 2) * 0.10, dy: sqrt(2 * gravity * lift))
        fruit.append(Fruit(node: node, radius: radius, velocity: velocity,
                           spin: reduceMotion ? 0 : CGFloat.random(in: -1.5...1.5), held: false, isFinale: false, isBonus: bonus, gold: gold))
    }

    private func serveFruit(named name: String, radiusScale: CGFloat, isFinale: Bool = false) {
        let radius = min(max(size.width * 0.11, 30), 54) * radiusScale
        let node = SKSpriteNode(imageNamed: name)
        node.size = CGSize(width: radius * 2, height: radius * 2)
        node.position = CGPoint(x: size.width / 2, y: size.height * 0.47)
        node.zPosition = 5
        addChild(node)
        node.userData = ["kind": name]
        fruit.append(Fruit(node: node, radius: radius, velocity: .zero, spin: 0, held: true, isFinale: isFinale, isBonus: false))
        refreshHint()
        if !reduceMotion {
            node.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 7, duration: 0.7),
                .moveBy(x: 0, y: -7, duration: 0.7)
            ])), withKey: "float")
        }
    }

    private func refreshHint() {
        childNode(withName: "swipe-guide")?.removeFromParent()
        guard !reduceMotion, !power.suppressesAudio, !isSuperSlice, progress.normalSliced == 0,
              let apple = fruit.first(where: { $0.held && !$0.isFinale }) else { return }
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

    private func serveFinale() {
        childNode(withName: "swipe-guide")?.removeFromParent()
        sign.text = "Keep slicing!"
        fruit.forEach { $0.node.removeFromParent() }
        fruit.removeAll()
        serveFruit(named: "giant-watermelon", radiusScale: 1.85, isFinale: true)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A second finger cannot manufacture another distinct slash.
        guard activeTouch == nil, let touch = touches.first, !progress.isComplete, lives.hearts > 0 else { return }
        activeTouch = touch
        stroke += 1
        strokeTravel = 0
        lastPoint = touch.location(in: self)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch), !progress.isComplete else { return }
        moveTouch(to: touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        if !progress.isComplete { moveTouch(to: touch.location(in: self)) }
        activeTouch = nil
        lastPoint = nil
        strokeTravel = 0
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        lastPoint = nil
        strokeTravel = 0
    }

    private func moveTouch(to end: CGPoint) {
        guard let start = lastPoint else { return }
        let dx = end.x - start.x, dy = end.y - start.y
        strokeTravel += sqrt(dx * dx + dy * dy)
        drawTrail(from: start, to: end)
        // Touch-down, a tap, or a stationary held finger never slices anything.
        if strokeTravel >= 18 { slice(from: start, to: end) }
        lastPoint = progress.isComplete ? nil : end
    }

    private func slice(from start: CGPoint, to end: CGPoint) {
        let hits = fruit.filter { item in
            let radius = item.radius + (isSuperSlice ? 34 : 0)
            return distanceSquared(from: item.node.position, to: start, end) <= radius * radius
        }
        let angle = atan2(end.y - start.y, end.x - start.x)
        for hit in hits {
            guard !progress.isComplete else { break }
            if hit.isFinale {
                guard progress.cutGiant(stroke: stroke) else { continue }
                splash(for: hit)
                if progress.isComplete {
                    _ = record?.recordMove(qualifies: true)
                    split(hit.node, angle: angle)
                    fruit.removeAll { $0.node === hit.node }
                    hit.node.removeFromParent()
                } else { markFinaleCut(on: hit.node, number: progress.giantCuts, angle: angle) }
            } else {
                if !hit.isBonus && !progress.sliceNormal(stroke: stroke, gold: hit.gold) { continue }
                cutFruit(hit, angle: angle)
                if progress.isFinale {
                    serveFinale()
                    reportProgress()
                    break
                }
            }
            reportProgress()
        }
    }

    private func cutFruit(_ hit: Fruit, angle: CGFloat = .pi / 2) {
        // Extras count toward the row, never toward the wave or a speech rep.
        if hit.isBonus { progress.sliceBonus() }
        missRun = 0
        _ = record?.recordMove(qualifies: true)
        fruit.removeAll { $0.node === hit.node }
        streak += 1
        if !hit.isBonus { childNode(withName: "swipe-guide")?.removeFromParent() }
        if hit.gold || streak.isMultiple(of: 5) {
            if !reduceMotion {
                buddy.run(.sequence([.moveBy(x: 0, y: 8, duration: 0.13), .moveBy(x: 0, y: -8, duration: 0.16)]))
            }
            sign.removeAllActions()
            sign.text = hit.gold ? "Golden!" : "\(streak) in a row!"
            sign.run(.sequence([.wait(forDuration: 1), .run { [weak self] in
                guard let self, !self.progress.isFinale else { return }
                self.sign.text = "Swipe to slice!"
            }]))
        }
        split(hit.node, angle: angle)
        splash(for: hit)
        hit.node.removeFromParent()
    }

    private func reportProgress() {
        if progress.normalEnded {
            sweep = nil
            clearBolts()
        }
        onProgress?(progress)
        guard progress.isComplete, !sentFinish else { return }
        sentFinish = true
        activeTouch = nil
        lastPoint = nil
        onFinish?()
    }

    private func markFinaleCut(on node: SKSpriteNode, number: Int, angle: CGFloat) {
        let width = node.size.width * 0.58
        let offset = (CGFloat(number) / CGFloat(progress.giantGoal) - 0.5) * node.size.height * 0.5
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -width / 2, y: offset))
        path.addLine(to: CGPoint(x: width / 2, y: offset))
        for thickness: CGFloat in [10, 3] {
            let mark = SKShapeNode(path: path)
            mark.strokeColor = thickness == 10 ? SKColor(red: 1, green: 0.29, blue: 0.39, alpha: 1) : .white
            mark.lineWidth = thickness
            mark.lineCap = .round
            mark.zRotation = angle
            mark.zPosition = thickness == 10 ? 2 : 3
            node.addChild(mark)
        }
        if !reduceMotion {
            node.run(.sequence([.scale(to: 1.04, duration: 0.06), .scale(to: 1, duration: 0.08)]), withKey: "cut")
        }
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
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        let trail = SKShapeNode(path: path)
        trail.strokeColor = isSuperSlice
            ? SKColor(hue: CGFloat(strokeTravel.truncatingRemainder(dividingBy: 150)) / 150, saturation: 0.9, brightness: 1, alpha: 1)
            : .white
        trail.lineWidth = isSuperSlice ? 26 : 7
        trail.lineCap = .round
        trail.zPosition = 20
        addChild(trail)
        trail.run(.sequence([.fadeOut(withDuration: 0.18), .removeFromParent()]))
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
        switch hit.node.userData?["kind"] as? String {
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
