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
    private var landscape: String { ["Park", "Beach", "Forest"][stage] }
    private var treeName: String { ["run-tree-v2", "run-palm-v2", "run-pine-v2"][stage] }

    var body: some View {
        VStack(spacing: 14) {
            header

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
                }
            } else {
                Text(running && power.earnedBoost ? "Pull stars from the next lane!" :
                        running ? "Tap a lane or swipe to switch." :
                        onLifeLost == nil ? "Catch the stars in your lane." : "Catch stars and dodge rocks.")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.center)

                track
                    .frame(minHeight: 140)

                if !running && lives.hearts > 0 {
                    Button(nextItem == 0 ? "Start run" : "Continue run") { resume() }
                        .buttonStyle(RoundActionStyle())
                        .accessibilityIdentifier("sprint-start")
                } else if running {
                    laneButtons
                }
            }
        }
        .padding(18)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(SonaPalette.ink)
        .background(SonaPalette.paper.ignoresSafeArea())
        .task(id: stage) {
            // Decode the local art once, off the frame clock. Every lane
            // stays playable during loading and if an image is unavailable.
            let names = ["fox-runner", "run-rock-v2", "star", treeName, "sprint-lane"]
            var images: [String: UIImage] = [:]
            for name in names {
                let path = name == "star" ? "game/star" : name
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
        HStack {
            Button(action: close) {
                Image(systemName: "xmark")
                    .frame(width: 48, height: 48)
                    .font(.system(size: 20, weight: .bold))
                    .background(.white, in: Circle())
            }
            .accessibilityLabel("Back to games")
            Spacer()
            VStack(spacing: 1) {
                Text("Sound Sprint")
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 4) {
                    if let tree = sprintArt[treeName] {
                        Image(uiImage: tree).resizable().scaledToFit().frame(width: 19, height: 19)
                            .accessibilityHidden(true)
                    }
                    Text(landscape)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundStyle(SonaPalette.teal)
                }
                .frame(minHeight: 19)
            }
            Spacer()
            VStack(spacing: 4) {
                Label("\(stars)", systemImage: "star.fill")
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .accessibilityLabel("\(stars) stars")
                    .accessibilityIdentifier("sprint-stars")
                if onLifeLost != nil && !finished { NativeArcadeHearts(count: lives.hearts) }
            }
            .padding(8)
            .background(SonaPalette.yellow, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(SonaPressStyle())
    }

    private var track: some View {
        GeometryReader { geometry in
            let width = geometry.size.width / 3
            let height = geometry.size.height

            ZStack {
                courseSurface(size: geometry.size)

                if running && power.earnedBoost {
                    let reach = min(width * 2.48, height * 1.65)
                    Ellipse()
                        .fill(SonaPalette.yellow.opacity(0.24))
                        .overlay(Ellipse().strokeBorder(.white.opacity(0.88),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 6])))
                        .frame(width: reach, height: min(width * 0.84, height * 0.27))
                        .position(x: width * (CGFloat(lane) + 0.5), y: height * 0.83)
                }
                ForEach(rhythm.indices.filter { $0 >= nextItem }, id: \.self) { index in
                    let distance = arrival(at: index) - progress
                    if (0...2.6).contains(distance) {
                        star(index: index, distance: distance, width: width, height: height)
                    }
                }

                if onLifeLost != nil {
                    ForEach(rockAfter.indices.filter { $0 >= nextRock }, id: \.self) { index in
                        let distance = rockArrival(index) - progress
                        if (0...2.6).contains(distance) {
                            let fraction = CGFloat(max(0.07, 0.81 - distance / 3.55))
                            let side = min(width * 0.50, reduceMotion ? 40 : 36 + 14 * fraction)
                            boulder
                                .frame(width: side, height: side)
                                .shadow(color: .black.opacity(0.32), radius: 2, y: 3)
                                .position(x: width * (CGFloat(rockLane(index)) + 0.5), y: height * fraction)
                        }
                    }
                }

                runner(laneWidth: width, height: height)
                    .position(x: width * (CGFloat(lane) + 0.5), y: height * 0.83)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                guard running else { return }
                if abs(value.translation.width) > 25 {
                    lane = min(2, max(0, lane + (value.translation.width > 0 ? 1 : -1)))
                } else {
                    lane = min(2, max(0, Int(value.location.x / max(1, width))))
                }
            })
            .accessibilityHidden(true)
        }
    }

    private func star(index: Int, distance: Double, width: CGFloat, height: CGFloat) -> some View {
        let fraction = CGFloat(max(0.07, 0.81 - distance / 3.55))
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
            .position(x: width * (x + 0.5), y: height * fraction)
    }

    private func courseSurface(size: CGSize) -> some View {
        let width = size.width / 3
        let verge = width * (stage == 0 ? 0.13 : 0.18)
        let dash = reduceMotion ? 0 : -CGFloat(progress) * size.height / 3.55
        return ZStack {
            SonaPalette.teal
            if let track = sprintArt["sprint-lane"] {
                // Crop the illustrated verges to leave all three tap targets clear.
                Image(uiImage: track).resizable()
                    .frame(width: size.width * (stage == 0 ? 1.22 : 1.5), height: size.height)
                    .frame(width: size.width)
            }
            if stage != 0 {
                let beach = stage == 1
                LinearGradient(colors: beach
                    ? [Color(red: 0.92, green: 0.73, blue: 0.48), Color(red: 0.90, green: 0.64, blue: 0.38)]
                    : [Color(red: 0.30, green: 0.63, blue: 0.54), Color(red: 0.17, green: 0.49, blue: 0.45)],
                    startPoint: .top, endPoint: .bottom)
                    .opacity(0.86)
                sceneryEdges(size: size, verge: verge, beach: beach)
            }
            LinearGradient(colors: [.white.opacity(0.17), .white.opacity(0.43)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width)
                .position(x: (CGFloat(lane) + 0.5) * width, y: size.height / 2)
                .mask(Rectangle().padding(.horizontal, verge))
            Path { path in
                for index in 1...2 {
                    let x = width * CGFloat(index)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
            }
            .stroke(.white.opacity(0.88), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [12, 17], dashPhase: dash))
            if stage != 0, let tree = sprintArt[treeName] {
                ForEach(0..<6) { index in
                    let isLeft = index.isMultiple(of: 2)
                    let side = min(58, width * (index % 3 == 1 ? 0.40 : 0.47))
                    Image(uiImage: tree).resizable().scaledToFit()
                        .frame(width: side, height: side)
                        .scaleEffect(x: isLeft ? -1 : 1, y: 1)
                        .shadow(color: .black.opacity(0.22), radius: 2, y: 3)
                        .position(x: isLeft ? 4 : size.width - 4,
                                  y: size.height * (0.10 + CGFloat(index) * 0.16))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func sceneryEdges(size: CGSize, verge: CGFloat, beach: Bool) -> some View {
        // Keep the shoreline and the edge of the woods outside the travel lanes.
        ForEach(0..<2) { side in
            let edge = Path { path in
                let spacing = size.height * 0.16
                path.move(to: CGPoint(x: -4, y: -spacing))
                var previous = verge
                for row in 0..<8 {
                    let y = CGFloat(row) * spacing
                    let treeSide = row % 2 != side
                    let inset = treeSide == beach ? verge * (beach ? 0.20 : 0.48) : verge
                    path.addCurve(to: CGPoint(x: inset, y: y),
                                  control1: CGPoint(x: previous, y: y - spacing * 0.60),
                                  control2: CGPoint(x: inset, y: y - spacing * 0.40))
                    previous = inset
                }
                path.addLine(to: CGPoint(x: -4, y: 7 * spacing))
                path.closeSubpath()
            }
            ZStack {
                edge.fill(beach
                    ? LinearGradient(colors: [.cyan, .mint], startPoint: .top, endPoint: .bottom)
                    : LinearGradient(colors: [SonaPalette.teal, SonaPalette.ink], startPoint: .top, endPoint: .bottom))
                edge.stroke(.white.opacity(beach ? 0.65 : 0.14), lineWidth: 3)
            }
            .frame(width: size.width, height: size.height)
            .scaleEffect(x: side == 0 ? 1 : -1, y: 1)
        }
    }

    @ViewBuilder private var collectible: some View {
        if let star = sprintArt["star"] {
            // The original star sits above transparent space in its sprite.
            Image(uiImage: star).resizable().scaledToFit().scaleEffect(1.1).offset(y: 4)
        } else {
            Image(systemName: "star.fill").resizable().scaledToFit().foregroundStyle(.yellow)
        }
    }

    @ViewBuilder private var boulder: some View {
        if let rock = sprintArt["run-rock-v2"] {
            Image(uiImage: rock).resizable().scaledToFit()
        } else {
            Image(systemName: "octagon.fill").resizable().scaledToFit().foregroundStyle(SonaPalette.ink)
        }
    }

    @ViewBuilder private func runner(laneWidth: CGFloat, height: CGFloat) -> some View {
        // The transparent runner sprite has generous padding on all sides.
        let side = min(155, laneWidth * 1.28, height * 0.39)
        if let fox = sprintArt["fox-runner"] {
            ZStack {
                Ellipse().fill(.black.opacity(0.18)).frame(width: side * 0.37, height: side * 0.10)
                    .offset(y: side * 0.28)
                Image(uiImage: fox).resizable().scaledToFit().frame(width: side, height: side)
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
            }
        } else {
            Image("buddy-fox").resizable().scaledToFit()
                .frame(width: side * 0.52, height: side * 0.52)
                .clipShape(Circle().inset(by: 2))
        }
    }

    private var laneButtons: some View {
        HStack(spacing: 8) {
            ForEach(Array(["Left", "Middle", "Right"].enumerated()), id: \.offset) { index, title in
                Button { lane = index } label: {
                    Text(title)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(lane == index ? SonaPalette.teal : .white, in: RoundedRectangle(cornerRadius: 11))
                        .foregroundStyle(lane == index ? .white : SonaPalette.ink)
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityAddTraits(lane == index ? .isSelected : [])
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

    private func resume() { motion.setSpeed(runningSpeed, at: now); running = true }
    private func pause() { motion.setSpeed(0, at: now); running = false }
    private func close() { if let guidedArcadeExit { guidedArcadeExit() } else { dismiss() } }

    private func launch() {
        stars = 0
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
