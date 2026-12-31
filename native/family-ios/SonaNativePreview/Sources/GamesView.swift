import SwiftUI

enum NativeGame: String, CaseIterable, Identifiable {
    case slice, bubbles, peekaboo, tiles, stack, sprint, glide, rise, hoops, soccer, dino
    case feed, racecar, treasure, space
    case balloon, flower, rocket, snowman, train, stars, cake
    case robot, castle, pizza

    // Keep historical cases decodable for old saves. Only these titles can be
    // offered or routed into a new arcade run.
    static let featured: [NativeGame] = [.glide, .sprint, .tiles, .slice, .rise, .dino]

    var id: String { rawValue }
    var shippingID: String { self == .sprint ? "run" : rawValue }
    var cover: String { "game-\(rawValue)" }

    var guidedPracticeFile: String? {
        Self.featured.contains(self) ? "arcade-\(shippingID).html" : nil
    }

    var title: String {
        switch self {
        case .slice: "Fruit Slice"
        case .bubbles: "Bubble Pop"
        case .peekaboo: "Peekaboo"
        case .tiles: "Piano Tiles"
        case .stack: "Block Stacker"
        case .sprint: "Sound Sprint"
        case .glide: "Flappy Glide"
        case .rise: "Rise Up"
        case .hoops: "Hoops"
        case .soccer: "Soccer Goal"
        case .dino: "Dino Dig"
        case .feed: "Feed Echo"
        case .racecar: "Race Car"
        case .treasure: "Treasure Map"
        case .space: "Space Trip"
        case .balloon: "Balloon Party"
        case .flower: "Grow a Flower"
        case .rocket: "Rocket Blast"
        case .snowman: "Build a Snowman"
        case .train: "Choo-Choo Train"
        case .stars: "Bedtime Stars"
        case .cake: "Birthday Cake"
        case .robot: "Robot Builder"
        case .castle: "Castle Builder"
        case .pizza: "Pizza Chef"
        }
    }

    var instruction: String {
        switch self {
        case .slice: "Swipe through the fruit."
        case .bubbles: "Pop the bubbles."
        case .peekaboo: "Find the picture behind its door."
        case .tiles: "Tap each bright key to play a song."
        case .stack: "Drop the blocks to build a tower."
        case .sprint: "Switch lanes to catch stars."
        case .glide: "Tap to fly through the gaps."
        case .rise: "Tap or drag to protect your balloon."
        case .hoops: "Swipe the ball toward the hoop."
        case .soccer: "Swipe past the keeper to score."
        case .dino: "Brush away the sand to find bones."
        case .feed: "Find the matching picture."
        case .racecar: "Steer to each glowing gate."
        case .treasure: "Sail through the islands."
        case .space: "Guide your rocket to a landing pad."
        case .balloon: "Pump it up. Pull it into the ring."
        case .flower: "Hold the can over the glowing soil."
        case .rocket: "Pull the rocket back. Let it fly!"
        case .snowman: "Roll and stack snowballs."
        case .train: "Hold to drive. Let go at each station."
        case .stars: "Follow the glowing star with your finger."
        case .cake: "Stir the bowl, then decorate your cake."
        case .robot: "Turn the tiles to power your robot."
        case .castle: "Move the crane to build a castle."
        case .pizza: "Roll, spread and sprinkle."
        }
    }

    var gentle: Bool {
        switch self {
        case .bubbles, .peekaboo, .dino, .feed, .treasure, .space,
             .balloon, .flower, .rocket, .snowman, .stars, .cake, .robot, .castle, .pizza:
            return true
        default:
            return false
        }
    }
}

struct GamesView: View {
    let completed: Set<String>
    let access: FamilyLibraryAccess
    var preferredGameIDs: Set<String> = []
    var foundStories: [NativeAdventure] = []
    var onReplayStory: (NativeAdventure) -> Void = { _ in }
    var onWorld: (() -> Void)? = nil
    var unlocks = ArcadeUnlocks()
    var onRead: (() -> Void)? = nil
    let onPlay: (NativeGame) -> Void

    @Environment(\.arcadeGameCards) private var levelCards
    @State private var earning: NativeGame?
    @State private var quietGames = false
    @State private var showPowers = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass

    private var heading: some View {
        Text("Games")
            .font(.system(.largeTitle, design: .rounded).weight(.heavy))
            .accessibilityAddTraits(.isHeader)
    }

    private var canFilter: Bool {
        access.shows(.dino) && NativeGame.featured.contains { !$0.gentle && access.shows($0) }
    }

    private var quietOnly: Bool { quietGames && canFilter }

    private var games: [NativeGame] {
        let visible = NativeGame.featured.filter { access.shows($0) && (!quietOnly || $0.gentle) }
        guard !preferredGameIDs.isEmpty else { return visible }
        return visible.filter { preferredGameIDs.contains($0.shippingID) }
            + visible.filter { !preferredGameIDs.contains($0.shippingID) }
    }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : (widthClass == .regular ? 3 : 2)
        return Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if typeSize.isAccessibilitySize {
                    heading
                    if !games.isEmpty { VoicePowerToggle(showing: $showPowers) }
                } else {
                    HStack(spacing: 6) {
                        heading
                        Spacer(minLength: 0)
                        if !games.isEmpty { VoicePowerToggle(showing: $showPowers) }
                    }
                }

                if let onWorld {
                    Button(action: onWorld) {
                        HStack {
                            Label("My world", systemImage: "globe.americas.fill")
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                        .font(.system(.headline, design: .rounded).bold())
                        .padding(.horizontal).frame(minHeight: 50)
                        .background(SonaPalette.lavender, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(SonaPressStyle())
                    .accessibilityIdentifier("games-my-world")
                }
                DailyArcadeTile()
                if let next = unlocks.next(from: games.filter(access.allows)) { nextGame(next) }

                if showPowers && !games.isEmpty {
                    Text("Say your sound as you play to use your voice power.")
                        .font(.system(.body, design: .rounded).weight(.semibold))
                        .foregroundStyle(SonaPalette.teal)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    if canFilter {
                        filterButton("All games", showsGentle: false)
                        filterButton("No rush", showsGentle: true)
                    }
                }

                if games.isEmpty {
                    Text("Your assigned games aren’t available in this version. Ask your speech therapist to choose a new game.")
                        .font(.body)
                        .foregroundStyle(SonaPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(games) { game in
                        let allowed = access.allows(game)
                        let toEarn = allowed ? unlocks.left(game) : 0
                        let unlocked = allowed && toEarn == 0
                        Button {
                            if toEarn > 0 { earning = game } else { onPlay(game) }
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                // Size to the grid cell first. A wide cover must not dictate
                                // the column width or take touches from its neighbor.
                                Color.clear
                                    .frame(height: 110)
                                    .overlay(Image(game.cover).resizable().scaledToFill())
                                    .clipped()
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                                    .overlay { if toEarn > 0 { lock } }
                                    .overlay(alignment: .bottomTrailing) {
                                        if showPowers, unlocked, let power = VoicePower.guide[game.shippingID] {
                                            VoicePowerSeal(symbol: power.symbol, size: 34).padding(9)
                                        }
                                    }
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(alignment: .top) {
                                        Text(game.title)
                                            .font(.system(.headline, design: .rounded).weight(.heavy))
                                            .fixedSize(horizontal: false, vertical: true)
                                        if game == .dino && completed.contains(game.id) {
                                            Image(systemName: "star.fill")
                                                .font(.caption)
                                                .foregroundStyle(SonaPalette.teal)
                                                .accessibilityHidden(true)
                                        }
                                    }
                                    if unlocked { DailyAttemptsLabel(game: game) }
                                    if unlocked, let card = levelCards[game.shippingID], card.allowed {
                                        if card.info.pick > 1 { Text("Level \(card.info.pick)").font(.caption.bold()).foregroundStyle(SonaPalette.teal) }
                                        if card.best > 0 { Label("Best: \(card.best)", systemImage: "trophy.fill").font(.caption.bold()).foregroundStyle(SonaPalette.teal) }
                                    }
                                    if toEarn > 0 {
                                        earned(game)
                                    } else if showPowers, unlocked, let power = VoicePower.guide[game.shippingID] {
                                        VoicePowerDetails(power: power)
                                    } else {
                                        Text(unlocked ? game.instruction : "Premium")
                                            .font(.system(.footnote, design: .rounded))
                                            .foregroundStyle(SonaPalette.muted)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .background(.white, in: RoundedRectangle(cornerRadius: 20))
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(SonaPalette.ink.opacity(0.10)))
                        }
                        .buttonStyle(SonaPressStyle())
                        .disabled(!allowed && !access.offersLockedContent)
                        .opacity(allowed ? 1 : 0.60)
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(game == .dino && completed.contains(game.id) ? "Finished" : "")
                        .accessibilityIdentifier("play-\(game.id)")
                        #if DEBUG || SONA_STUDIO
                        .modifier(StudioCustomize(source: .game(game.shippingID), title: game.title))
                        #endif
                    }
                }

                #if DEBUG || SONA_STUDIO
                StudioShelf(kind: "game", quietOnly: quietOnly)
                #endif

                if access.allowsStory && !foundStories.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Found adventures").font(.system(.title3, design: .rounded).weight(.heavy))
                            .accessibilityAddTraits(.isHeader)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 11) {
                                ForEach(foundStories) { story in
                                    Button { onReplayStory(story) } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Image("daily-\(story.id)").resizable().scaledToFill().frame(width: 128, height: 70).clipped().allowsHitTesting(false)
                                                    .accessibilityHidden(true)
                                            Text(story.gameName).font(.system(.caption, design: .rounded).weight(.heavy))
                                                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 7)
                                            if showPowers, let power = VoicePower.guide[story.game] {
                                                VoicePowerDetails(power: power).padding(.horizontal, 7)
                                            }
                                        }
                                        .padding(.bottom, 8)
                                        .frame(width: 128, alignment: .leading)
                                        .background(.white, in: RoundedRectangle(cornerRadius: 15))
                                        .clipShape(RoundedRectangle(cornerRadius: 15))
                                        .contentShape(RoundedRectangle(cornerRadius: 15))
                                    }
                                    .buttonStyle(SonaPressStyle())
                                    .accessibilityIdentifier("replay-story-\(story.id)")
                                    #if DEBUG || SONA_STUDIO
                                    .modifier(StudioCustomize(source: .adventure(story.game), title: story.gameName))
                                    .frame(width: 128)
                                    #endif
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 760)
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(SonaPalette.ink)
        .background(SonaPalette.paper.ignoresSafeArea())
        .alert(earning.map { "\($0.title) opens at \(ArcadeUnlocks.goals[$0] ?? 0) reps" } ?? "",
               isPresented: Binding(get: { earning != nil }, set: { if !$0 { earning = nil } }), presenting: earning) { _ in
            if let onRead { Button("Read a book") { onRead() } }
            Button("Pick another game", role: .cancel) { }
        } message: { game in
            Text("Say your sound \(unlocks.left(game)) more times in a book or a game to open it.")
        }
    }

    private var lock: some View {
        ZStack {
            SonaPalette.ink.opacity(0.45)
            Image(systemName: "lock.fill")
                .font(.system(size: 24, weight: .bold)).foregroundStyle(SonaPalette.ink)
                .frame(width: 54, height: 54).background(SonaPalette.yellow, in: Circle())
        }
        .accessibilityHidden(true)
    }

    private func earned(_ game: NativeGame) -> some View {
        let goal = ArcadeUnlocks.goals[game] ?? 1, done = goal - unlocks.left(game)
        return VStack(alignment: .leading, spacing: 5) {
            ProgressView(value: Double(done), total: Double(goal)).tint(SonaPalette.teal)
            Text("\(done) of \(goal) reps").font(.system(.footnote, design: .rounded).weight(.bold))
                .monospacedDigit().foregroundStyle(SonaPalette.teal)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Locked. \(done) of \(goal) reps")
    }

    private func nextGame(_ game: NativeGame) -> some View {
        let left = unlocks.left(game)
        return Button { earning = game } label: {
            HStack(spacing: 12) {
                Image(systemName: "lock.open.fill").font(.title3.bold())
                    .frame(width: 44, height: 44).background(.white, in: Circle())
                    .accessibilityHidden(true)
                Text("\(left) more \(left == 1 ? "rep" : "reps") to open \(game.title)")
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(SonaPalette.yellow, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityIdentifier("games-next-unlock")
    }

    private func filterButton(_ title: String, showsGentle: Bool) -> some View {
        Button { quietGames = showsGentle } label: {
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(quietOnly == showsGentle ? SonaPalette.mint : .white, in: Capsule())
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityAddTraits(quietOnly == showsGentle ? .isSelected : [])
    }
}
