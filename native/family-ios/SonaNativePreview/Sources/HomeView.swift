import SwiftUI
import UIKit

enum SonaPalette {
    static let paper = Color(red: 1, green: 0.972, blue: 0.927)
    static let ink = Color(red: 0.12, green: 0.20, blue: 0.20)
    static let muted = Color(red: 0.31, green: 0.37, blue: 0.34)
    static let teal = Color(red: 0.01, green: 0.38, blue: 0.38)
    static let mint = Color(red: 0.81, green: 0.91, blue: 0.82)
    static let lavender = Color(red: 0.90, green: 0.86, blue: 0.99)
    static let yellow = Color(red: 1, green: 0.88, blue: 0.56)
}

extension Color {
    var tileGradient: LinearGradient {
        LinearGradient(colors: [opacity(0.76), self], startPoint: .top, endPoint: .bottom)
    }
}

struct SonaPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.83 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
    }
}

struct HomeView: View {
    let buddy: PreviewBuddy
    let targetSound: String
    let completedGames: Set<String>
    var goal: NativePracticeSummary.Goal?
    let dailyStory: NativeAdventure?
    var dailyGame: NativeGame?
    var recentGame: NativeGame?
    var hasHomework = false
    let onReplay: (NativeGame) -> Void
    let onHomework: () -> Void
    var adventureDone = false
    var home: NativeHomePresentation? = nil
    let storyAccess: Bool
    let onAdventure: () -> Void
    let onOpen: (Destination) -> Void
    let onGrownUps: () -> Void
    let onBuddy: () -> Void
    let onCollection: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { screen in
            let compact = screen.size.height < 670
            homeLayout(compact: compact, height: screen.size.height)
                .frame(width: screen.size.width, height: screen.size.height, alignment: .top)
        }
        .background(SonaPalette.paper.ignoresSafeArea())
        .foregroundStyle(SonaPalette.ink)
    }

    @ViewBuilder
    private func homeLayout(compact: Bool, height: CGFloat) -> some View {
        if typeSize.isAccessibilitySize {
            ScrollView { contents(compact: compact, expandedAdventure: false) }
        } else if #available(iOS 16, *) {
            ViewThatFits(in: .vertical) {
                contents(compact: compact, expandedAdventure: true)
                contents(compact: compact, expandedAdventure: false)
                ScrollView { contents(compact: compact, expandedAdventure: false) }
            }
        } else {
            ScrollView {
                contents(compact: compact, expandedAdventure: !compact)
                    .frame(minHeight: height, alignment: .top)
            }
        }
    }

    private func contents(compact: Bool, expandedAdventure: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            header

            if !targetSound.isEmpty || goal != nil {
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 5) { practiceStatus }
                    } else {
                        HStack(spacing: 12) { practiceStatus }
                    }
                }
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(SonaPalette.teal)
            }

            gameHero(compact: compact)

            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { paintedLinks(compact: true) }
            } else {
                HStack(alignment: .top, spacing: 10) { paintedLinks(compact: compact) }
            }
            if recentGame != nil, hasHomework {
                Button(action: onHomework) {
                    HStack {
                        Label("Assigned practice", systemImage: "waveform")
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .padding(.horizontal, 15).padding(.vertical, 6)
                    .frame(minHeight: 44)
                    .background(SonaPalette.mint, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityIdentifier("home-practice")
            }

            if let home {
                if let card = home.card {
                    adventureCard(card.title, artwork: "echo-welcome", open: !card.locked, expanded: expandedAdventure, card: card)
                }
            } else if let dailyStory {
                adventureCard(dailyStory.title, artwork: "daily-\(dailyStory.id)", open: storyAccess, expanded: expandedAdventure)
            } else if let dailyGame {
                adventureCard(dailyGame.title, artwork: dailyGame.cover, open: true, expanded: expandedAdventure)
            }
        }
        .padding(.horizontal, compact ? 16 : 20)
        .padding(.top, compact ? 6 : 10)
        .padding(.bottom, compact ? 10 : 16)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var practiceStatus: some View {
        if !targetSound.isEmpty {
            Label("Your sound · \(targetSound == "THV" ? "TH (v)" : targetSound)", systemImage: "waveform")
                .accessibilityIdentifier("home-target-sound")
        }
        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
        if let goal, goal.goal > 0 {
            Label(goal.done ? "Goal reached" : "\(goal.n) / \(goal.goal)",
                  systemImage: goal.done ? "checkmark.circle.fill" : "target")
                .accessibilityLabel("Today’s goal, \(goal.n) of \(goal.goal) reps")
                .accessibilityIdentifier("home-daily-goal")
        }
    }

    private func gameHero(compact: Bool) -> some View {
        Button {
            if let recentGame { onReplay(recentGame) } else { onOpen(.games) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: compact ? 96 : 132)
                    .overlay(Image(recentGame?.cover ?? "home-arcade").resizable().scaledToFill())
                    .clipped().accessibilityHidden(true)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        if recentGame != nil {
                            Text("Play again").font(.system(.subheadline, design: .rounded).weight(.semibold))
                        }
                        Text(recentGame?.title ?? "Pick a game")
                            .font(.system(.title, design: .rounded).weight(.heavy))
                    }
                    Spacer()
                    Image(systemName: recentGame == nil ? "arrow.right" : "play.fill")
                        .frame(width: 44, height: 44).background(.white.opacity(0.18), in: Circle())
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 17).padding(.vertical, 10)
                .foregroundStyle(.white).background(SonaPalette.teal)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityLabel(recentGame.map { "Play again, " + $0.title } ?? "Pick a game")
        .accessibilityIdentifier(recentGame == nil ? "home-games" : "home-play-again")
    }

    @ViewBuilder
    private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { brand }
                HStack(spacing: 8) { headerActions }
            }
        } else {
            HStack(spacing: 8) {
                brand
                Spacer(minLength: 2)
                headerActions
            }
        }
    }

    @ViewBuilder
    private var brand: some View {
        Button(action: onBuddy) {
            Image(buddy.asset)
                .resizable()
                .scaledToFit()
                .padding(4)
                .frame(width: 48, height: 48)
                .background(SonaPalette.yellow, in: Circle())
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityLabel("Choose your buddy")
        .accessibilityValue(buddy.title)

        Text("Sona")
            .font(.system(.title, design: .rounded).weight(.heavy))
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var headerActions: some View {
        Button(action: onCollection) {
            Image("road-chest")
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .frame(width: 46, height: 46)
                .background(.white.opacity(0.72), in: Circle())
                .overlay(alignment: .topTrailing) {
                    if !completedGames.isEmpty {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(SonaPalette.teal, SonaPalette.yellow)
                    }
                }
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityLabel("Play collection")
        .accessibilityIdentifier("home-collection")

        Button(action: onGrownUps) {
            Label("Grown-ups", systemImage: "lock.fill")
                .font(.system(.caption, design: .rounded).weight(.bold))
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(.white.opacity(0.72), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityIdentifier("home-grownups")
    }

    private func adventureCard(_ title: String, artwork: String, open: Bool, expanded: Bool,
                               card: NativeHomePresentation.Card? = nil) -> some View {
        let done = card?.done ?? adventureDone
        let picture = Group {
            if let card { NativeHomeArtwork(paths: card.imagePaths) }
            else { Image(artwork).resizable().scaledToFill() }
        }
        let details = VStack(alignment: .leading, spacing: 3) {
            Text(card?.label ?? "Today’s adventure").font(.caption.weight(.semibold))
            Text(title).font(.system(expanded ? .title3 : .headline, design: .rounded).weight(.heavy))
            if let hook = card?.hook, !hook.isEmpty {
                Text(hook).font(.footnote)
                    .accessibilityIdentifier("home-adventure-hook")
            }
            Text(done ? "Come back tomorrow!" : card?.actionLabel ?? (open ? "Start today" : "Premium"))
                .font(.footnote.weight(.bold)).foregroundStyle(SonaPalette.teal)
                .accessibilityIdentifier("home-adventure-action")
        }
        .fixedSize(horizontal: false, vertical: true)
        let icon = Image(systemName: done ? "checkmark.circle.fill" : open ? "chevron.right" : "lock.fill")
            .foregroundStyle(SonaPalette.teal).accessibilityHidden(true)

        return Button {
            guard !done else { return }
            onAdventure()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                if expanded {
                    // The story illustration takes the space left above the tab bar.
                    Color.clear.frame(minHeight: 72, idealHeight: 85, maxHeight: .infinity)
                        .overlay(picture).clipped().accessibilityHidden(true)
                }
                HStack(spacing: 12) {
                    if !expanded && !typeSize.isAccessibilitySize {
                        Color.clear.frame(width: 64, height: 68)
                            .overlay(picture)
                            .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                    }
                    details
                    Spacer(minLength: 0)
                    icon
                }
                .padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 19))
            .contentShape(RoundedRectangle(cornerRadius: 19))
        }
        .buttonStyle(SonaPressStyle()).disabled(done).accessibilityIdentifier("home-adventure")
    }

    @ViewBuilder
    private func paintedLinks(compact: Bool) -> some View {
        if recentGame != nil {
            paintedLink("Games", image: "home-arcade", accent: SonaPalette.lavender, compact: compact,
                        identifier: "home-games") { onOpen(.games) }
        }
        paintedLink("Books", image: "home-books", accent: SonaPalette.yellow, tag: home?.booksTag,
                    compact: compact, identifier: "home-books") { onOpen(.books) }
        if recentGame == nil, hasHomework {
            paintedLink("Assigned practice", image: "echo-talk", accent: SonaPalette.mint, compact: compact,
                        fitsArtwork: true, identifier: "home-practice", action: onHomework)
        }
    }

    private func paintedLink(_ title: String, image: String, accent: Color, tag: String? = nil,
                             compact: Bool, fitsArtwork: Bool = false, identifier: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                // Size the buttons from their available width, not the artwork's intrinsic width.
                accent.frame(height: compact ? 58 : 82)
                    .overlay {
                        Image(image).resizable().aspectRatio(contentMode: fitsArtwork ? .fit : .fill)
                    }
                    .clipped()
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(title)
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    if let tag, !tag.isEmpty {
                        Text(tag)
                            .font(.caption.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("home-books-tag")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(accent)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityIdentifier(identifier)
    }

}

/// Uses the same fixed source paths and bounded local artwork loader as Books.
private struct NativeHomeArtwork: View {
    let paths: [String]
    @State private var image: UIImage?
    private var requestID: String { paths.joined(separator: "|") }
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { Image("echo-welcome").resizable().scaledToFit() }
        }
        .task(id: requestID) {
            image = nil
            for path in paths {
                do {
                    let loaded = try await NativeArtworkLoader.shared.image(path: path)
                    guard !Task.isCancelled else { return }
                    image = loaded
                    return
                } catch is CancellationError { return }
                catch { if Task.isCancelled { return } }
            }
        }
    }
}

struct HomeBuddySheet: View {
    @Binding var buddy: PreviewBuddy
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SonaNavigation {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(PreviewBuddy.allCases) { option in
                        Button {
                            buddy = option
                            dismiss()
                        } label: {
                            HStack(spacing: 16) {
                                Image(option.asset)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 65, height: 65)
                                    .accessibilityHidden(true)
                                Text(option.title)
                                    .font(.system(.title3, design: .rounded).weight(.heavy))
                                Spacer()
                                if option == buddy {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(SonaPalette.teal)
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(10)
                            .padding(.horizontal, 6)
                            .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        }
                        .buttonStyle(SonaPressStyle())
                        .accessibilityAddTraits(option == buddy ? .isSelected : [])
                    }
                }
                .padding(20)
            }
            .background(SonaPalette.paper)
            .foregroundStyle(SonaPalette.ink)
            .navigationTitle("Choose your buddy")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct PlayCollectionView: View {
    let completedGames: Set<String>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SonaNavigation {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    NavigationLink {
                        TrophyRoadPreviewView()
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image("road-chest").resizable().scaledToFit().frame(width: 42, height: 42)
                                .accessibilityHidden(true)
                            Text("Trophy Road").font(.system(.headline, design: .rounded).weight(.heavy))
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                        .foregroundStyle(SonaPalette.ink)
                        .padding(12)
                        .background(SonaPalette.yellow, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityIdentifier("collection-trophy-road")

                    if completedGames.isEmpty {
                        Label("Finish a game to add it here.", systemImage: "star")
                            .font(.system(.body, design: .rounded))
                            .padding(16)
                    } else {
                        ForEach(NativeGame.allCases.filter { completedGames.contains($0.id) }) { game in
                            Label(game.title, systemImage: "star.circle.fill")
                                .font(.system(.headline, design: .rounded).weight(.bold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                }
                .padding(20)
            }
            .background(SonaPalette.paper)
            .navigationTitle("Play collection")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
