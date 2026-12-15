import Combine
import SwiftUI
import UIKit

struct SprintView: View {
    let onRoundFinished: () -> Void
    var stage: Int = 0
    var onLifeLost: (() -> Void)?
    @Environment(\.guidedReplay) private var guidedReplay
    @Environment(\.guidedArcadeExit) private var guidedArcadeExit
    @Environment(\.guidedArcadeRestoredLives) private var restoredLives
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.arcadeStartingHearts) private var startingHearts

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arcadeBuddy) private var arcadeBuddy
    @State private var running = false
    @State private var motion = NativeArcadeMotionClock()
    @State private var lives = NativeArcadeLives()
    @State private var preparedHearts = false
    @State private var progress: TimeInterval = 0
    @State private var lane = 1
    @State private var nextItem = 0
    @State private var attracted: Int?
    @State private var nextRock = 0
    @State private var stars = 0
    @State private var pickupTime: TimeInterval = -1
    @State private var tumbleTime: TimeInterval = -1
    @State private var helpUntil: TimeInterval = 0
    @State private var finished = false

    private static let courses = [
        [1, 0, 2, 1, 2, 0, 0, 2, 1, 2, 1, 0],
        [0, 1, 2, 2, 0, 1, 0, 2, 1, 1, 0, 2],
        [2, 1, 0, 2, 2, 1, 0, 0, 2, 1, 0, 1]
    ]
    private var rhythm: [Int] { Self.courses[stage] }
    private var level: Int { arcadeRound?.level ?? 1 }
    private var runningSpeed: Double {
        power.speed * NativeArcadeDifficulty.sprintSpeed(level: progress < helpUntil ? 1 : level, stage: stage)
    }
    private let rockAfter = [0, 3, 6, 9]
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    @State
    private var sprintArt: [String: UIImage] = [:]
    private let cream = Color(red: 1, green: 0.98, blue: 0.92)
    private let obstacles = ["run-rock-v2", "run-cactus-v2", "run-log-v2", "run-cone-v2"]
    private var runnerName: String { arcadeBuddy == "fox" ? "fox-runner" : "buddy-\(arcadeBuddy)-run" }
    private var landscape: String { ["Park", "Beach", "Forest"][stage] }
    private var treeName: String { ["run-tree-v2", "run-palm-v2", "run-pine-v2"][stage] }

    var body: some View {
        ZStack {
            track.ignoresSafeArea(edges: [.top, .horizontal])
            if finished {
                ScrollView {
                    VStack(spacing: 18) {
                        Image("echo-cheer")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 150)
                            .accessibilityHidden(true)
                        Text("You caught \(stars) stars!")
                            .font(.system(.title, design: .rounded).weight(.heavy))
                        Button("Play again") {
                            if let guidedReplay { guidedReplay() }
                            else { launch() }
                        }
                            .buttonStyle(RoundActionStyle())
                        Button("Back to games", action: close)
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .frame(minHeight: 48)
                    }
                    .padding(20)
                    .background(cream, in: RoundedRectangle(cornerRadius: 24))
                    .padding(24)
                }
            } else {
                VStack(spacing: 10) {
                    header
                    // Leave the first coin fully visible on short screens.
                    if !running { Spacer() }
                    if !running || power.earnedBoost {
                        VStack(spacing: 4) {
                            if !running {
                                Text("Sound Sprint")
                                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                                    .accessibilityAddTraits(.isHeader)
                            }
                            Text(running ? "Pull stars from the next lane!" :
                                    "Tap a lane or swipe to catch stars!")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(cream, in: RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.18), radius: 2, y: 3)
                        .allowsHitTesting(false)
                    }
                    Spacer()
                    if lives.hearts > 0 { laneButtons }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(SonaPalette.ink)
        .background(SonaPalette.teal.ignoresSafeArea())
        .task(id: "\(stage)-\(arcadeBuddy)") {
            // Load the original painted roadside, runner, tokens and finish
            // once. Keep taps live even while the pictures are decoding.
            let names = ["sprint-lane", runnerName, "run-coin-v2", treeName, "finish-banner"] + obstacles
            var images: [String: UIImage] = [:]
            for name in names {
                let path = name == "finish-banner" ? "game/finish-banner" : name
                images[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(path).webp")
                guard !Task.isCancelled else { return }
            }
            sprintArt = images
        }
        .onAppear {
            if !preparedHearts {
                lives = NativeArcadeLives(startingHearts: startingHearts)
                // Each stretch remounts the board. Keep the stars already
                // caught this run, without importing an earlier personal best.
                stars = arcadeRound?.record?.currentCount ?? 0
                preparedHearts = true
            }
        }
        .onReceive(timer) { _ in advance() }
        .onChange(of: scenePhase) { phase in
            if phase != .active { pause() }
        }
        .onChange(of: runningSpeed) { if running { motion.setSpeed($0, at: now) } }
        .onChange(of: restoredLives) { _ in
            guard lives.hearts == 0 else { return }
            lives.restore(at: now)
            resume()
        }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: running && !finished,
            secondsLeft: max(0, ((arrival(at: rhythm.count - 1) - progress) * 4).rounded() / 4),
            hearts: lives.hearts))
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
                NativeArcadeHearts(count: lives.hearts)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(cream, in: Capsule())
                    .allowsHitTesting(false)
            } else { Spacer(minLength: 0) }
            HStack(spacing: 5) {
                collectible.frame(width: 23, height: 23)
                    .accessibilityHidden(true)
                Text("\(stars)").monospacedDigit()
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .accessibilityLabel("\(stars) stars")
                    .accessibilityIdentifier("sprint-stars")
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(cream, in: RoundedRectangle(cornerRadius: 17))
            .allowsHitTesting(false)
            VStack(spacing: 3) {
                Text(landscape)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                ProgressView(value: min(progress / arrival(at: rhythm.count - 1), 1))
                    .tint(SonaPalette.teal)
                    .accessibilityLabel("Course progress")
            }
            .frame(minWidth: 54, maxWidth: 86)
            .padding(.horizontal, 11)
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

                if stage == 2, let arch = sprintArt["finish-banner"] {
                    let remaining = arrival(at: rhythm.count - 1) - progress
                    let span = min(650, width * 4.05)
                    if remaining < 2.8 {
                        Image(uiImage: arch).resizable().scaledToFit()
                            .frame(width: span, height: span * 0.728)
                            .position(x: geometry.size.width / 2 - span * 0.04,
                                      y: row - CGFloat(remaining) * height / 3.55 - span * 0.19)
                    }
                }

                if running && power.earnedBoost {
                    let reach = min(width * 2.48, height * 1.65)
                    Ellipse()
                        .fill(SonaPalette.yellow.opacity(0.24))
                        .overlay(Ellipse().strokeBorder(.white.opacity(0.88),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 6])))
                        .frame(width: reach, height: min(width * 0.84, height * 0.27))
                        .position(x: playerX, y: row)
                }
                ForEach(rhythm.indices.filter { $0 >= nextItem }, id: \.self) { index in
                    let distance = arrival(at: index) - progress
                    if (0...2.6).contains(distance) {
                        star(index: index, distance: distance, width: width, height: height, verge: verge)
                    }
                }

                if onLifeLost != nil {
                    ForEach(rockAfter.indices.filter { $0 >= nextRock }, id: \.self) { index in
                        let distance = rockArrival(index) - progress
                        if (0...2.6).contains(distance) {
                            let fraction = CGFloat(0.76 - distance / 3.55)
                            let side = min(width * 0.50, reduceMotion ? 40 : 36 + 14 * fraction)
                            obstacle(index)
                                .frame(width: side, height: side)
                                .shadow(color: .black.opacity(0.32), radius: 2, y: 3)
                                .position(x: verge + width * (CGFloat(rockLane(index)) + 0.5), y: height * fraction)
                        }
                    }
                }

                runner(laneWidth: width, height: height)
                    .position(x: playerX, y: row)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: lane)

                if progress - pickupTime < 0.48 || progress - tumbleTime < 0.48 {
                    let hit = tumbleTime > pickupTime
                    let elapsed = progress - max(tumbleTime, pickupTime)
                    Text(hit ? "Whooa!" : "+1")
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .foregroundStyle(hit ? .white : SonaPalette.yellow)
                        .shadow(color: .black.opacity(0.7), radius: 1, y: 2)
                        .position(x: playerX, y: row - min(76, height * 0.13) - (reduceMotion ? 0 : elapsed * 55))
                }
            }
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

    private func star(index: Int, distance: Double, width: CGFloat, height: CGFloat, verge: CGFloat) -> some View {
        let fraction = CGFloat(0.76 - distance / 3.55)
        let side = min(width * 0.55, reduceMotion ? 44 : 40 + 18 * fraction)
        let caught = attracted == index
        let travel = caught && !reduceMotion ? CGFloat(max(0, 1 - distance / magnetTime)) : 0
        let x = CGFloat(rhythm[index]) + CGFloat(lane - rhythm[index]) * travel * travel
        return collectible
            .frame(width: side, height: side)
            .background {
                if caught {
                    Circle().fill(SonaPalette.yellow.opacity(0.52))
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
            }
            .shadow(color: .white.opacity(0.85), radius: 3)
            .shadow(color: .black.opacity(0.24), radius: 2, y: 3)
            .position(x: verge + width * (x + 0.5), y: height * fraction)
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
            if stage != 0 {
                HStack(spacing: 0) {
                    let tint = stage == 1 ? Color.yellow.opacity(0.33) : Color.green.opacity(0.24)
                    tint.frame(width: verge)
                    Spacer(minLength: 0)
                    tint.frame(width: verge)
                }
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
            if let tree = sprintArt[treeName] {
                let rows = Int(size.height / 75) + 5
                let shift = distance.truncatingRemainder(dividingBy: 150)
                ForEach(0..<rows, id: \.self) { index in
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

    @ViewBuilder private var collectible: some View {
        if let star = sprintArt["run-coin-v2"] ?? sprintArt["star"] {
            Image(uiImage: star).resizable().scaledToFit()
        } else {
            Image(systemName: "star.fill").resizable().scaledToFit().foregroundStyle(.yellow)
        }
    }

    @ViewBuilder private func obstacle(_ index: Int) -> some View {
        if let obstacle = sprintArt[obstacles[(index + stage) % obstacles.count]] ?? sprintArt["run-rock-v2"] {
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
                .accessibilityHint(running ? "Move to this lane" : "Run in this lane")
            }
        }
    }

    private func arrival(at index: Int) -> TimeInterval { 1.75 + Double(index) * 1.18 }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private func rockArrival(_ index: Int) -> TimeInterval {
        let gap = [0.56, 0.47, 0.39][level - 1]
        return arrival(at: rockAfter[index]) + (progress < helpUntil ? 0.56 : gap)
    }
    private func rockLane(_ index: Int) -> Int { (rhythm[rockAfter[index]] + 1) % 3 }

    private var magnetTime: TimeInterval { 0.6 }
    private func advance() {
        guard running else { return }
        let time = now
        progress = motion.position(at: time)
        if let onLifeLost {
            while rockAfter.indices.contains(nextRock), progress >= rockArrival(nextRock) {
                let collision = lane == rockLane(nextRock)
                nextRock += 1
                if collision && lives.miss(at: time, protected: power.protectsHearts) {
                    tumbleTime = progress
                    helpUntil = progress + 4.7
                    motion.setSpeed(runningSpeed, at: time)
                    if lives.hearts == 0 {
                        pause()
                        onLifeLost()
                        return
                    }
                }
            }
        }
        while rhythm.indices.contains(nextItem) {
            let distance = arrival(at: nextItem) - progress
            // A star already pulled into the field follows lane changes and
            // finishes its arc at normal arrival, even if the boost runs out.
            if attracted == nil, power.earnedBoost, distance <= magnetTime, abs(lane - rhythm[nextItem]) == 1 {
                attracted = nextItem
            }
            guard distance <= 0 else { break }
            if lane == rhythm[nextItem] || attracted == nextItem {
                pickupTime = progress
                stars += 1
                _ = arcadeRound?.record?.recordStars()
            }
            attracted = nil
            nextItem += 1
        }
        if nextItem == rhythm.count {
            pause()
            finished = true
            onRoundFinished()
        }
    }

    /// Rest safely until the child steers. The first move also starts the
    /// course clock, whether it came from the road or a lane button.
    private func chooseLane(_ index: Int) {
        guard scenePhase == .active, !finished, lives.hearts > 0 else { return }
        lane = min(2, max(0, index))
        if !running { resume() }
    }

    private func resume() { motion.setSpeed(runningSpeed, at: now); running = true }
    private func pause() { motion.setSpeed(0, at: now); running = false }
    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }

    private func launch() {
        stars = 0
        pickupTime = -1
        tumbleTime = -1
        helpUntil = 0
        nextItem = 0
        attracted = nil
        nextRock = 0
        lane = 1
        progress = 0
        motion.restart(at: now, speed: 0)
        lives = NativeArcadeLives()
        finished = false
        resume()
    }
}
