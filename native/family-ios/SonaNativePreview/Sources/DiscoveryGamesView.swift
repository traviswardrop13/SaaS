import Combine
import UIKit
import SwiftUI

enum DiscoveryGame {
    case bubbles, peekaboo, dino

    fileprivate var title: String {
        switch self {
        case .bubbles: return "Bubble Pop"
        case .peekaboo: return "Peekaboo"
        case .dino: return "Dino Dig"
        }
    }

    fileprivate var instruction: String {
        switch self {
        case .bubbles: return "A sky full of bubbles. Pop them all!"
        case .peekaboo: return "Watch the fox. Where will it hide?"
        case .dino: return "Brush the sand to find hidden bones."
        }
    }

    fileprivate var identifier: String {
        switch self {
        case .bubbles: return "bubbles"
        case .peekaboo: return "peekaboo"
        case .dino: return "dino"
        }
    }
}

/// Native boards; the voice host owns each move's speaking turn.
struct DiscoveryGamesView: View {
    let game: DiscoveryGame
    let onRoundFinished: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.guidedReplay) private var guidedReplay
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var minimumBoardHeight: CGFloat = 400
    @State private var discoveryArt: [String: UIImage] = [:]
    @State private var roundID = UUID()
    @State private var finished = false
    @State private var dinoCompletion: NativeDinoCompletion?

    var body: some View {
        GeometryReader { geometry in
            Group {
                if typeSize >= .xxLarge || geometry.size.height < 490 {
                    ScrollView {
                        content(boardHeight: max(minimumBoardHeight, geometry.size.height - 112))
                    }
                } else {
                    content(boardHeight: nil)
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background {
            background.overlay {
                if let image = discoveryArt[assets[0]] {
                    GeometryReader { geo in
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                            .scaleEffect(game == .peekaboo ? 1.8 : 1, anchor: .bottom)
                            .blur(radius: game == .dino ? 4 : 0)
                            .clipped()
                    }
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .task(id: game) {
            var images: [String: UIImage] = [:]
            for name in assets {
                images[name] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(name).webp")
                guard !Task.isCancelled else { return }
            }
            discoveryArt = images
        }
        .foregroundStyle(DiscoveryPalette.ink)
        .preferredColorScheme(.light)
        .overlay {
            if finished { finishCard }
        }
        .accessibilityIdentifier("discovery-\(game.identifier)")
    }

    private var assets: [String] {
        switch game {
        case .bubbles: return ["bubbles-sky", "bubble", "bubbles-wand"]
        case .peekaboo: return ["peekaboo-bg", "peekaboo-door", "peekaboo-door-open"]
        case .dino: return ["dino-site"]
        }
    }

    private var background: Color {
        switch game {
        case .bubbles: return Color(red: 0.90, green: 0.96, blue: 1)
        case .peekaboo: return Color(red: 0.96, green: 0.93, blue: 1)
        case .dino: return Color(red: 1, green: 0.96, blue: 0.87)
        }
    }

    private func content(boardHeight: CGFloat?) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.bold))
                        .frame(width: 46, height: 46)
                        .background(.white.opacity(0.9), in: Circle())
                }
                .accessibilityLabel("Back to games")
                .accessibilityIdentifier("discovery-close")
                VStack(spacing: 3) {
                    Text(game.title)
                        .font(.system(.title, design: .rounded).weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text(game.instruction)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(DiscoveryPalette.muted)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .background(DiscoveryPalette.paper, in: RoundedRectangle(cornerRadius: 22))
            }

            Group {
                switch game {
                case .bubbles: BubblePopRound(artwork: discoveryArt, onComplete: complete)
                case .peekaboo: PeekabooRound(artwork: discoveryArt, onComplete: complete)
                case .dino:
                    NativeDinoDigRound(onFound: { dinoCompletion = $0 }, onComplete: complete)
                        .tint(DiscoveryPalette.teal)
                        .padding(10)
                        .background(DiscoveryPalette.paper, in: RoundedRectangle(cornerRadius: 24))
                }
            }
            .id(roundID)
            .frame(height: boardHeight)
            .disabled(finished)
            .accessibilityHidden(finished)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private var finishCard: some View {
        ZStack {
            Color.black.opacity(0.25)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            GeometryReader { screen in
                ScrollView {
                    prize
                        .frame(maxWidth: .infinity, minHeight: screen.size.height)
                }
            }
        }
    }

    private var prize: some View {
            VStack(spacing: 18) {
                Image(systemName: "sparkles")
                    .font(.system(size: 45, weight: .semibold))
                    .foregroundStyle(DiscoveryPalette.teal)
                    .accessibilityHidden(true)
                Text(dinoCompletion.map { "You found \($0.dino.a) \($0.dino.name)!" } ?? "You did it!")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let dinoCompletion {
                    NativeDinoPicture(dino: dinoCompletion.dino, found: true).frame(height: 125)
                    NativeDinoCollectionRow(catalog: (try? NativeDinoCatalog.load()) ?? NativeDinoCatalog(dinos: [dinoCompletion.dino]), collection: dinoCompletion.collection).frame(height: 64)
                }
                Text(game == .dino ? "Eight words, eight bones. What a digger!" : "\(game.title) round finished.")
                    .font(.body)
                    .foregroundStyle(DiscoveryPalette.muted)
                    .multilineTextAlignment(.center)
                DiscoveryAction(title: "Play again", systemImage: "arrow.clockwise") {
                    if let guidedReplay { guidedReplay() }
                    else { finished = false; dinoCompletion = nil; roundID = UUID() }
                }
                .accessibilityIdentifier("discovery-replay")
                Button("Back to games") { dismiss() }
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("discovery-finish-close")
            }
            .padding(28)
            .frame(maxWidth: 370)
            .background(.white, in: RoundedRectangle(cornerRadius: 30))
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier("discovery-finished")
    }

    private func complete() {
        guard !finished else { return }
        finished = true
        onRoundFinished()
    }
}

private struct BubblePopRound: View {
    let artwork: [String: UIImage]
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @State private var wave = 0
    @State private var popped: Set<Int> = []
    @State private var completedPops = 0
    @State private var bonus = false
    @State private var giant = false
    private let colors: [Color] = [.cyan, .pink, .purple, .orange, .teal, .blue]
    private var waves: Int { speechGameProgress?.count ?? 5 }
    private var level: Int { arcadeRound?.level ?? 1 }
    private var bubbles: Int { bonus ? 3 : NativeArcadeDifficulty.bubbleCount(level: level, wave: wave) }
    /// One complete row per spoken wave. Its two bubble IDs are also the
    /// receipt, so neither another tap nor a resume can restore the link.
    private var twinPair: Range<Int>? {
        guard scenePhase == .active, speechGameProgress?.hasVoicePower == true,
              !bonus, !giant, bubbles >= 2 else { return nil }
        let start = 2 * (wave % (bubbles / 2))
        let pair = start..<(start + 2)
        return popped.isDisjoint(with: pair) ? pair : nil
    }
    private var total: Int {
        (0..<waves).map { NativeArcadeDifficulty.bubbleCount(level: level, wave: $0) }.reduce(0, +)
            + (level == 3 ? max(0, waves - 1) * 3 : 0) + 1
    }

    var body: some View {
        VStack(spacing: 12) {
            DiscoveryProgress(value: completedPops, total: total, label: "bubbles popped")
                .accessibilityIdentifier("bubbles-progress")
            if giant {
                Button { finishGiant() } label: {
                    Image("echo-cheer").resizable().scaledToFit()
                        .padding(20)
                        .background(.cyan.opacity(0.21), in: Circle())
                        .overlay { bubbleRim(.cyan) }
                        .frame(width: 190, height: 190)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Pop the big bubble")
                .accessibilityIdentifier("bubbles-giant")
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active)) { timeline in
                GeometryReader { geometry in
                    let rows = max(1, (bubbles + 1) / 2)
                    let rowHeight = geometry.size.height / CGFloat(rows)
                    let size = max(44, min(96, geometry.size.width * 0.29, rowHeight - 10))
                    let bob = min(8, max(0, (rowHeight - size - 2) / 2))
                    let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                    let pair = twinPair
                    let displayedWave = wave, displayedBonus = bonus
                    ZStack {
                        if let pair {
                            twinLink(width: geometry.size.width * 0.46)
                                .position(x: geometry.size.width / 2, y: rowHeight * (CGFloat(pair.lowerBound / 2) + 0.5))
                        }
                        ForEach(0..<bubbles, id: \.self) { index in
                            let twin = pair?.contains(index) == true
                            let x = geometry.size.width * (index % 2 == 0 ? 0.27 : 0.73)
                            let y = geometry.size.height * (CGFloat(index / 2) + 0.5) / CGFloat(rows)
                            if popped.contains(index) {
                                Image(systemName: "sparkle")
                                    .font(.title)
                                    .foregroundStyle(.white)
                                    .shadow(color: colors[index % colors.count], radius: 4)
                                    .position(x: x, y: y)
                                    .accessibilityHidden(true)
                            } else {
                                Button {
                                    guard displayedWave == wave, displayedBonus == bonus else { return }
                                    pop(index)
                                } label: {
                                    Circle()
                                        .fill(RadialGradient(colors: [.white.opacity(0.8), colors[index % colors.count].opacity(0.8)],
                                                             center: .center, startRadius: 0, endRadius: size / 2))
                                        .overlay { bubbleRim(colors[index % colors.count]) }
                                        .overlay {
                                            if twin {
                                                Circle().strokeBorder(.white, lineWidth: 5)
                                                Circle().strokeBorder(.orange, lineWidth: 2)
                                                Image(systemName: "sparkle").font(.system(size: size * 0.38, weight: .heavy))
                                                    .foregroundStyle(.white).shadow(color: .orange, radius: 2)
                                            }
                                        }
                                        .frame(width: size, height: size)
                                        .shadow(color: colors[index % colors.count].opacity(0.13), radius: 8, y: 5)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(twin ? "Pop both linked bubbles" : "Pop bubble \(index + 1)")
                                .accessibilityIdentifier("bubble-\(index)")
                                .position(
                                    x: x + (reduceMotion || twin ? 0 : sin(time * 0.9 + Double(index)) * 5),
                                    y: y + (reduceMotion || twin ? 0 : cos(time * 1.15 + Double(index) * 1.7) * bob)
                                )
                            }
                        }
                    }
                }
            }
            }
            HStack {
                if let wand = artwork["bubbles-wand"] {
                    Image(uiImage: wand).resizable().scaledToFit().frame(width: 32, height: 32)
                        .accessibilityHidden(true)
                }
                Text(twinPair != nil ? "Tap a twin to pop both!" : giant ? "Pop the big bubble!" : bonus ? "Pop the bonus bubbles!" : "Pop this bunch…")
                    .font(.system(.headline, design: .rounded).weight(.bold))
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .background(DiscoveryPalette.paper, in: Capsule())
        }
    }

    private func twinLink(width: CGFloat) -> some View {
        ZStack {
            Capsule().fill(.orange).frame(width: width, height: 9)
            Capsule().fill(.yellow).frame(width: width, height: 5)
            Image(systemName: "link").font(.system(size: 14, weight: .bold))
                .frame(width: 28, height: 28).background(.yellow, in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
        }
        .shadow(color: .black.opacity(0.24), radius: 2, y: 2)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    @ViewBuilder private func bubbleRim(_ color: Color) -> some View {
        if let image = artwork["bubble"] {
            Image(uiImage: image).resizable().scaledToFit()
                .accessibilityHidden(true)
        }
        Circle().strokeBorder(color.opacity(0.7), lineWidth: 2)
    }

    private func pop(_ index: Int) {
        guard scenePhase == .active, !giant, (0..<bubbles).contains(index),
              speechGameProgress?.isMoveActive != false, !popped.contains(index) else { return }
        if let pair = twinPair, pair.contains(index) {
            popped.formUnion(pair)
            completedPops += pair.count
        } else {
            popped.insert(index)
            completedPops += 1
        }
        guard popped.count == bubbles else { return }
        if wave == waves - 1 { giant = true }
        else if level == 3 && !bonus { bonus = true; popped = [] }
        else {
            wave += 1; popped = []; bonus = false
            speechGameProgress?.advance()
        }
    }

    private func finishGiant() {
        guard scenePhase == .active, giant, speechGameProgress?.isMoveActive != false else { return }
        giant = false
        completedPops += 1
        speechGameProgress?.advance()
        onComplete()
    }
}

private struct PeekabooRound: View {
    let artwork: [String: UIImage]
    private enum Phase: Equatable { case watch, shuffling, guess, found }
    let onComplete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.speechGameProgress) private var speechGameProgress
    @State private var phase: Phase = .watch
    @State private var order = [0, 1, 2]
    @State private var hidingDoor = Int.random(in: 0..<3)
    @State private var wrongDoor: Int?
    @State private var finds = 0
    @State private var clue = false
    private let colors: [Color] = [Color(red: 0.96, green: 0.66, blue: 0.61), Color(red: 0.58, green: 0.80, blue: 0.85), Color(red: 0.97, green: 0.82, blue: 0.43)]
    private var goal: Int { speechGameProgress?.count ?? 3 }
    /// Pawprints narrow the search to two doors. Echo's optional clue still
    /// points out the exact door. IDs move with the artwork during a shuffle.
    private var excludedDoor: Int? {
        guard scenePhase == .active, speechGameProgress?.hasVoicePower == true,
              phase != .found, !clue, wrongDoor == nil else { return nil }
        return (hidingDoor + 1 + finds % 2) % 3
    }

    var body: some View {
        VStack(spacing: 14) {
            DiscoveryProgress(value: finds, total: goal, label: "foxes found")
                .accessibilityIdentifier("peekaboo-progress")
            Text(status)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center)
                .frame(minHeight: 50)
                .padding(.horizontal, 18)
                .background(DiscoveryPalette.paper, in: Capsule())
                .accessibilityIdentifier("peekaboo-status")
            GeometryReader { geometry in
                let width = min(140, (geometry.size.width - 24) / 3)
                let height = min(195, geometry.size.height - 12)
                ZStack {
                    ForEach(0..<3) { door in
                        let open = ((phase == .watch || phase == .found) && door == hidingDoor) || wrongDoor == door
                        Button { guess(door) } label: {
                            doorFace(door, open: open, width: min(width, max(90, height) * 0.7))
                                .frame(width: width, height: max(90, height))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(DoorPressStyle())
                        .disabled(phase != .guess || wrongDoor == door || excludedDoor == door)
                        .accessibilityLabel("Door \((order.firstIndex(of: door) ?? 0) + 1)")
                        .accessibilityHint(doorHint(door))
                        .accessibilityIdentifier("peekaboo-door-\(door)")
                        .position(x: geometry.size.width * (CGFloat(order.firstIndex(of: door) ?? 0) + 0.5) / 3, y: geometry.size.height / 2)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.38), value: order)
            }
            .frame(minHeight: 130)
            Group {
                switch phase {
                case .watch:
                    DiscoveryAction(title: "Ready to shuffle", systemImage: "arrow.left.arrow.right") { phase = .shuffling }
                        .accessibilityIdentifier("peekaboo-shuffle")
                case .found:
                    DiscoveryAction(title: "Find it again", systemImage: "arrow.right") { nextFind() }
                        .accessibilityIdentifier("peekaboo-next")
                case .guess:
                    doorPrompt(excludedDoor == nil ? "Tap a door." : "Choose a door with a paw print.")
                case .shuffling:
                    doorPrompt("Keep watching…")
                }
            }
            if phase == .guess, !clue, let requestHelp = speechGameProgress?.requestHelp {
                Button("Echo's clue") { _ = requestHelp { earned in if earned { clue = true } } }
                    .buttonStyle(.borderedProminent).tint(DiscoveryPalette.teal).frame(minHeight: 44)
                    .accessibilityIdentifier("peekaboo-help")
            }
        }
        .task(id: phase) {
            guard phase == .shuffling else { return }
            for _ in 0..<3 {
                do { try await Task.sleep(nanoseconds: 540_000_000) } catch { return }
                guard !Task.isCancelled, phase == .shuffling, scenePhase == .active else { return }
                let a = Int.random(in: 0..<3)
                let b = (a + Int.random(in: 1...2)) % 3
                order.swapAt(a, b)
            }
            do { try await Task.sleep(nanoseconds: 420_000_000) } catch { return }
            guard !Task.isCancelled, scenePhase == .active else { return }
            phase = .guess
        }
        .onChange(of: scenePhase) { state in
            if state != .active && phase == .shuffling { phase = .watch }
        }
    }

    private func doorPrompt(_ text: String) -> some View {
        Text(text).font(.body.weight(.semibold))
            .padding(.horizontal, 16).frame(minHeight: 50)
            .background(DiscoveryPalette.paper, in: Capsule())
    }

    private func doorHint(_ door: Int) -> String {
        if let excludedDoor { return excludedDoor == door ? "No tracks here." : "The fox left a paw print." }
        if clue && door == hidingDoor { return "This door is glowing." }
        return phase == .guess ? "Look for the fox." : "Watch the fox before the doors shuffle."
    }

    // The colored emblem follows the same door before and after each shuffle.
    private func doorFace(_ door: Int, open: Bool, width: CGFloat) -> some View {
        let glowing = clue && door == hidingDoor
        return ZStack {
            if open, let doorImage = artwork["peekaboo-door-open"] {
                Image(uiImage: doorImage).resizable().scaledToFit()
                    .scaleEffect(1.15)
            } else if !open, let doorImage = artwork["peekaboo-door"] {
                Image(uiImage: doorImage).resizable().scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 22).fill(colors[door].tileGradient)
            }
            if open {
                if door == hidingDoor {
                    Image("buddy-fox").resizable().scaledToFit().clipShape(Circle())
                        .frame(width: width * 0.7).offset(y: width * 0.16)
                } else {
                    Image(systemName: "leaf.fill").font(.largeTitle)
                        .foregroundStyle(DiscoveryPalette.teal)
                }
            }
        }
        .frame(width: width, height: width * 1.28)
        .shadow(color: .black.opacity(0.32), radius: 5, y: 5)
        .overlay(alignment: .top) {
            Image(systemName: ["heart.fill", "moon.fill", "star.fill"][door])
                .font(.system(size: width * 0.2))
                .frame(width: width * 0.4, height: width * 0.4)
                .background(colors[door], in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .offset(y: -width * 0.12)
        }
        .overlay {
            if glowing {
                RoundedRectangle(cornerRadius: 20).strokeBorder(.yellow, lineWidth: 6)
                    .shadow(color: .yellow, radius: 8)
            }
        }
        .opacity(excludedDoor == door ? 0.58 : 1)
        .overlay(alignment: .bottom) {
            if let excludedDoor, excludedDoor != door {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: width * 0.20, weight: .bold))
                    .foregroundStyle(DiscoveryPalette.ink)
                    .frame(width: width * 0.36, height: width * 0.36)
                    .background(.yellow, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                    .offset(y: width * 0.09)
                    .accessibilityHidden(true)
            }
        }
    }

    // During the watch phase the doors are disabled, but their colors still matter.
    private struct DoorPressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
        }
    }

    private var status: String {
        switch phase {
        case .watch: return "There’s the fox!"
        case .shuffling: return "Follow its door…"
        case .guess: return clue ? "Look for the glowing door." : wrongDoor == nil ? "Where is the fox?" : "Try another door."
        case .found: return "Found it!"
        }
    }

    private func guess(_ door: Int) {
        guard scenePhase == .active, phase == .guess, speechGameProgress?.isMoveActive != false,
              excludedDoor != door, wrongDoor != door, order.contains(door) else { return }
        if door == hidingDoor {
            finds += 1
            phase = .found
            speechGameProgress?.advance()
            if finds == goal { onComplete() }
        } else {
            wrongDoor = door
            clue = true
        }
    }

    private func nextFind() {
        wrongDoor = nil
        clue = false
        hidingDoor = Int.random(in: 0..<3)
        order = [0, 1, 2]
        phase = .watch
    }
}

private struct DiscoveryProgress: View {
    let value: Int
    let total: Int
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            Text("\(value) / \(total)")
                .font(.system(.headline, design: .rounded))
                .monospacedDigit()
            ProgressView(value: Double(value), total: Double(total))
                .tint(DiscoveryPalette.teal)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(DiscoveryPalette.paper, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) of \(total) \(label)")
    }
}

private struct DiscoveryAction: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 12)
                .foregroundStyle(.white)
                .background(DiscoveryPalette.teal, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}

private enum DiscoveryPalette {
    static let paper = Color(red: 1, green: 0.98, blue: 0.94).opacity(0.97)
    static let ink = Color(red: 0.153, green: 0.137, blue: 0.216)
    static let muted = Color(red: 0.40, green: 0.36, blue: 0.46)
    static let teal = Color(red: 0.067, green: 0.498, blue: 0.518)
}
