import Combine
import SwiftUI
import UIKit

/// The renderer and contact check read the same three lane positions. Only
/// the next few rows are materialized. Each replay can take a different road.
struct SprintCourse {
    struct Row: Identifiable {
        let id: Int
        let arrival: TimeInterval
        let star: Int
        let hazard: Int?
        let extraHazard: Int?

        func blocked(_ lane: Int) -> Bool { lane == hazard || lane == extraHazard }
    }
    enum Event { case star, bump, lost }

    private let seed: UInt64
    private let spacing: Double
    private var tick: TimeInterval?
    private var activeSeconds: TimeInterval = 0
    private(set) var progress: TimeInterval = 0
    private(set) var lane = 1
    private(set) var next = 0
    private(set) var stars = 0
    /// Stars since the last tumble. Only picks the next note.
    private(set) var starRun = 0
    private(set) var lives: NativeArcadeLives
    private(set) var pickupTime: TimeInterval = -1
    private(set) var tumbleTime: TimeInterval = -1
    private(set) var started = false
    var running: Bool { started && lives.hearts > 0 }

    init(seed: UInt64 = .random(in: .min ... .max), level: Int = 1, hearts: Int = 3) {
        self.seed = seed
        spacing = 1.40 - 0.07 * Double(NativeArcadeDifficulty.normalized(level) - 1)
        lives = NativeArcadeLives(startingHearts: hearts)
    }

    // A stable seeded hash allows rendering ahead without mutating the
    // generator. A speed change cannot move a target into another lane.
    private func variation(_ index: Int) -> UInt64 {
        var word = seed &+ UInt64(index) &* 0x9E3779B97F4A7C15
        word = (word ^ (word >> 30)) &* 0xBF58476D1CE4E5B9
        word = (word ^ (word >> 27)) &* 0x94D049BB133111EB
        return word ^ (word >> 31)
    }

    func row(_ index: Int) -> Row {
        let time = 1.75 + Double(index) * spacing
        let choice = variation(index)
        guard index >= 2, index.isMultiple(of: 2) else {
            return Row(id: index, arrival: time, star: index == 0 ? 1 : Int(choice % 3),
                       hazard: nil, extraHazard: nil)
        }
        // Every group of three obstacles tests all three lanes exactly once.
        // Hazard rows are 1.57 seconds apart at 1.6×, and still 0.93 at the top 2.7×.
        let number = index / 2 - 1
        let order = variation(number / 3)
        let direction = order & 1 == 0 ? 1 : 2
        let blocked = (Int((order >> 1) % 3) + direction * (number % 3)) % 3
        let open = (blocked + 1 + Int(choice & 1)) % 3
        let second = index >= 28 && choice % 5 == 0 ? 3 - blocked - open : nil
        return Row(id: index, arrival: time, star: open, hazard: blocked, extraHazard: second)
    }

    var visibleRows: [Row] {
        (next..<(next + 3)).map(row).filter { $0.arrival - progress <= 2.60 }
    }

    mutating func steer(_ index: Int, at time: TimeInterval) {
        guard lives.hearts > 0 else { return }
        lane = min(2, max(0, index))
        if !started { tick = time; started = true }
    }

    mutating func suspend() { tick = nil }

    mutating func advance(at now: TimeInterval, speed: Double) -> Event? {
        guard running, speed > 0 else { suspend(); return nil }
        let dt = max(0, min(0.10, now - (tick ?? now)))
        tick = now
        activeSeconds += dt
        progress += dt * speed
        let marker = row(next)
        guard progress >= marker.arrival else { return nil }
        next += 1
        if marker.blocked(lane), lives.miss(at: activeSeconds, protected: false) {
            tumbleTime = progress
            starRun = 0
            return lives.hearts == 0 ? .lost : .bump
        }
        if lane == marker.star {
            stars += 1
            starRun += 1
            pickupTime = progress
            return .star
        }
        return nil
    }
}

struct SprintView: View {
    let onRoundFinished: () -> Void
    var stage: Int = 0
    var onLifeLost: (() -> Void)?
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.arcadeStartingHearts) private var startingHearts

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arcadeBuddy) private var arcadeBuddy
    @Environment(\.mayPlayArcadeCue) private var mayPlayCue
    @StateObject private var cues = ArcadeCuePlayer()
    @State private var course = SprintCourse()
    @State private var prepared = false
    private var lane: Int { course.lane }
    private var progress: TimeInterval { course.progress }
    private var pickupTime: TimeInterval { course.pickupTime }
    private var tumbleTime: TimeInterval { course.tumbleTime }
    private let timer = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()

    @State
    private var sprintArt: [String: UIImage] = [:]
    private let cream = Color(red: 1, green: 0.98, blue: 0.92)
    private let obstacles = ["run-rock-v2", "run-cactus-v2", "run-log-v2", "run-cone-v2"]
    private var runnerName: String { arcadeBuddy == "fox" ? "fox-runner" : "buddy-\(arcadeBuddy)-run" }
    private let trees = ["run-tree-v2", "run-palm-v2", "run-pine-v2"]

    var body: some View {
        ZStack {
            track.ignoresSafeArea(edges: [.top, .horizontal])
            ArcadeSlowGlow(on: power.slowing && course.running, reduceMotion: reduceMotion)
            VStack(spacing: 10) {
                header
                Spacer()
                if !course.started {
                    VStack(spacing: 4) {
                        Text("Sound Sprint")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .accessibilityAddTraits(.isHeader)
                        Text("Tap or swipe to dodge and catch stars!")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(cream, in: RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 3)
                    .allowsHitTesting(false)
                    Spacer()
                }
                laneButtons
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(SonaPalette.ink)
        .background(SonaPalette.teal.ignoresSafeArea())
        .task { await cues.prepare() }
        .task(id: arcadeBuddy) {
            let names = ["sprint-lane", runnerName] + obstacles + trees
            var images: [String: UIImage] = [:]
            for name in names {
                images[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(name).webp")
                guard !Task.isCancelled else { return }
            }
            sprintArt = images
        }
        .onAppear {
            if !prepared {
                course = SprintCourse(level: arcadeRound?.level ?? 1, hearts: startingHearts)
                prepared = true
            }
        }
        .onReceive(timer) { _ in advance() }
        .onChange(of: scenePhase) { _ in course.suspend() }
        .onChange(of: power.speed > 0) { _ in course.suspend() }
        .onDisappear { course.suspend() }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: course.running, hearts: course.lives.hearts, score: course.stars))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .frame(width: 46, height: 46)
                    .font(.system(size: 20, weight: .bold))
                    .background(cream, in: Circle())
            }
            .accessibilityLabel("Back to games")
            if onLifeLost != nil {
                NativeArcadeHearts(count: course.lives.hearts)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(cream, in: Capsule())
                    .allowsHitTesting(false)
            } else { Spacer(minLength: 0) }
            HStack(spacing: 5) {
                collectible.frame(width: 23, height: 23)
                    .accessibilityHidden(true)
                Text("\(course.stars)").monospacedDigit()
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .accessibilityLabel("\(course.stars) stars")
                    .accessibilityIdentifier("sprint-stars")
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(cream, in: RoundedRectangle(cornerRadius: 17))
            .allowsHitTesting(false)
        }
        .buttonStyle(SonaPressStyle())
        .shadow(color: .black.opacity(0.16), radius: 1, y: 3)
    }

    private var track: some View {
        GeometryReader { geometry in
            let width = geometry.size.width * 0.74 / 3
            let verge = geometry.size.width * 0.13
            let height = geometry.size.height
            let row = height * 0.76
            let playerX = verge + width * (CGFloat(lane) + 0.5)

            ZStack {
                courseSurface(size: geometry.size)

                ForEach(course.visibleRows) { marker in
                    let fraction = CGFloat(0.76 - (marker.arrival - progress) / 3.55)
                    let side = min(width * 0.54, reduceMotion ? 44 : 39 + 17 * fraction)
                    collectible
                        .frame(width: side, height: side)
                        .shadow(color: .white.opacity(0.85), radius: 3)
                        .shadow(color: .black.opacity(0.24), radius: 2, y: 3)
                        .position(x: verge + width * (CGFloat(marker.star) + 0.5), y: height * fraction)
                    if let hazard = marker.hazard {
                        roadBlock(marker.id, lane: hazard, side: side)
                            .position(x: verge + width * (CGFloat(hazard) + 0.5), y: height * fraction)
                    }
                    if let extra = marker.extraHazard {
                        roadBlock(marker.id, lane: extra, side: side)
                            .position(x: verge + width * (CGFloat(extra) + 0.5), y: height * fraction)
                    }
                }

                runner(laneWidth: width, height: height)
                    .position(x: playerX, y: row)

                burst(at: CGPoint(x: playerX, y: row))

                if progress - pickupTime < 0.48 || progress - tumbleTime < 0.48 {
                    let hit = tumbleTime > pickupTime
                    let elapsed = progress - max(tumbleTime, pickupTime)
                    Text(hit ? "Oops!" : course.stars.isMultiple(of: 10) ? "\(course.stars) stars!" : "+1")
                        .fixedSize()
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .foregroundStyle(hit ? .white : SonaPalette.yellow)
                        .shadow(color: .black.opacity(0.7), radius: 1, y: 2)
                        .position(x: playerX, y: row - min(76, height * 0.13) - (reduceMotion ? 0 : elapsed * 55))
                }
            }
            // Slightly larger while it shakes, so no edge shows.
            .scaleEffect(1 + 0.03 * jolt)
            .offset(x: 5 * jolt * CGFloat(sin(progress * 55)))
            .clipped()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                if abs(value.translation.width) > 28 && abs(value.translation.width) > abs(value.translation.height) {
                    chooseLane(lane + (value.translation.width > 0 ? 1 : -1))
                } else {
                    chooseLane(Int((value.location.x - verge) / max(1, width)))
                }
            })
            .accessibilityHidden(true)
        }
    }

    /// 1 at a tumble, 0 a third of a second later.
    private var jolt: CGFloat {
        reduceMotion ? 0 : CGFloat(max(0, 1 - (progress - tumbleTime) / 0.35))
    }

    /// Stars fly out of a catch, dust out of a tumble.
    @ViewBuilder private func burst(at point: CGPoint) -> some View {
        let hit = tumbleTime > pickupTime
        let part = CGFloat((progress - max(tumbleTime, pickupTime)) / 0.42)
        if !reduceMotion && part < 1 {
            ForEach(0..<6, id: \.self) { index in
                let angle = Double(index) * .pi / 3 + 0.3
                Image(hit ? "flying-cloud" : "flying-star").resizable().scaledToFit()
                    .frame(width: hit ? 38 : 20, height: hit ? 38 : 20)
                    .opacity(Double(1 - part))
                    .position(x: point.x + 66 * part * CGFloat(cos(angle)),
                              y: point.y + 66 * part * CGFloat(sin(angle)))
            }
        }
    }

    private func roadBlock(_ index: Int, lane: Int, side: CGFloat) -> some View {
        obstacle(index / 2 + lane)
            .frame(width: side, height: side)
            .background(Circle().fill(.red.opacity(0.28)).padding(-4))
            .shadow(color: .black.opacity(0.32), radius: 2, y: 3)
            .accessibilityHidden(true)
    }

    private func courseSurface(size: CGSize) -> some View {
        let width = size.width * 0.74 / 3
        let verge = size.width * 0.13
        let distance = reduceMotion ? 0 : CGFloat(progress) * size.height / 3.55
        return ZStack {
            SonaPalette.teal
            if let track = sprintArt["sprint-lane"] {
                Image(uiImage: track).resizable()
                    .frame(width: size.width, height: size.height)
            }
            LinearGradient(colors: [.white.opacity(0.03), .white.opacity(0.24)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width)
                .position(x: verge + (CGFloat(lane) + 0.5) * width, y: size.height / 2)
            Path { path in
                for index in 1...2 {
                    let x = verge + width * CGFloat(index)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
            }
            .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [26, 30], dashPhase: -distance))
            // A new landscape enters from the top one tree at a time.
            let rows = Int(size.height / 75) + 5
            let shift = distance.truncatingRemainder(dividingBy: 150)
            let pairs = Int(distance / 150)
            ForEach(0..<rows, id: \.self) { index in
                let zone = max(0, pairs - index / 2) / 18
                if let tree = sprintArt[trees[zone % trees.count]] {
                    let isLeft = index.isMultiple(of: 2)
                    let side = min(76, verge * 1.35)
                    Image(uiImage: tree).resizable().scaledToFit()
                        .frame(width: side, height: side)
                        .scaleEffect(x: isLeft ? -1 : 1, y: 1)
                        .shadow(color: .black.opacity(0.22), radius: 2, y: 3)
                        .position(x: isLeft ? verge * 0.58 : size.width - verge * 0.58,
                                  y: CGFloat(index) * 75 - 150 + shift)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private var collectible: some View {
        Image("flying-star").resizable().scaledToFit()
    }

    @ViewBuilder private func obstacle(_ index: Int) -> some View {
        if let obstacle = sprintArt[obstacles[index % obstacles.count]] ?? sprintArt["run-rock-v2"] {
            Image(uiImage: obstacle).resizable().scaledToFit()
        } else {
            Image(systemName: "octagon.fill").resizable().scaledToFit().foregroundStyle(SonaPalette.ink)
        }
    }

    @ViewBuilder private func runner(laneWidth: CGFloat, height: CGFloat) -> some View {
        let side = min(155, laneWidth * 1.6, height * 0.28)
        let stride = reduceMotion ? 0 : sin(progress * 23)
        let tumble = reduceMotion ? 0 : max(0, 1 - (progress - tumbleTime) / 0.47)
        if let runner = sprintArt[runnerName] ?? sprintArt["fox-runner"] {
            ZStack {
                Ellipse().fill(.black.opacity(0.19))
                    .frame(width: side * 0.37, height: side * 0.10)
                    .offset(y: side * 0.29)
                // Fox has transparent margins. The other poses are
                // already trimmed to the same centre portion of the image.
                let scale: CGFloat = sprintArt[runnerName] != nil && arcadeBuddy != "fox" ? 0.67 : 1
                Image(uiImage: runner).resizable().scaledToFit()
                    .frame(width: side * scale, height: side * scale)
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
                    .rotationEffect(.degrees(stride * 3 + tumble * 360))
                    .offset(y: -abs(stride) * 5 - sin(tumble * .pi) * 18)
            }
        } else {
            Image("buddy-\(arcadeBuddy)").resizable().scaledToFit()
                .frame(width: side * 0.52, height: side * 0.52)
                .clipShape(Circle().inset(by: 2))
        }
    }

    private var laneButtons: some View {
        HStack(spacing: 8) {
            ForEach(Array(["Left", "Middle", "Right"].enumerated()), id: \.offset) { index, title in
                Button { chooseLane(index) } label: {
                    Text(title)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(lane == index ? SonaPalette.teal : .white, in: RoundedRectangle(cornerRadius: 11))
                        .foregroundStyle(lane == index ? .white : SonaPalette.ink)
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityAddTraits(lane == index ? .isSelected : [])
                .accessibilityHint(course.running ? "Move to this lane" : "Run in this lane")
            }
        }
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func advance() {
        guard scenePhase == .active, course.running, power.speed > 0 else { return }
        switch course.advance(at: now, speed: power.speed) {
        case .star:
            _ = arcadeRound?.record?.recordStars()
            play(course.stars.isMultiple(of: 10) ? .cheer : .star((course.starRun - 1) % 5))
        case .lost:
            play(.bump)
            onLifeLost?()
        case .bump:
            play(.bump)
        case nil:
            break
        }
    }

    /// Resolve a contact that has already happened before changing lanes.
    /// The first gesture on the road or a lane button starts the same clock.
    private func chooseLane(_ index: Int) {
        guard scenePhase == .active, power.speed > 0 else { return }
        advance()
        let before = course.lane
        course.steer(index, at: now)
        if course.lane != before { play(.lane) }
    }

    private func play(_ cue: ArcadeCue) {
        cues.play(cue, volume: power.effectsVolume, allowed: mayPlayCue)
    }

    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }
}
