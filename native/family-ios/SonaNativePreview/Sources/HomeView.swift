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
    let hasGames: Bool
    var goal: NativePracticeSummary.Goal?
    let dailyStory: DailyStory?
    let dailyProgress: DailyStoryProgress
    var recentGame: NativeGame?
    var hasHomework = false
    let onReplay: (NativeGame) -> Void
    let onHomework: () -> Void
    var home: NativeHomePresentation? = nil
    let storyAccess: Bool
    let onAdventure: () -> Void
    let onOpen: (Destination) -> Void
    let onGrownUps: () -> Void
    let onBuddy: () -> Void
    let onCollection: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    #if DEBUG || SONA_STUDIO
    @Environment(\.studioShelf) private var shelf
    @State private var starterIndex = 0
    #endif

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
        // Reserve room for the controls before cropping the illustration.
        let available = height - (compact ? 438 : 500) - (hasHomework ? 60 : 0)
        let cover = min(310, max(106, available))
        if typeSize.isAccessibilitySize {
            ScrollView { contents(compact: compact, artHeight: 92) }
        } else if #available(iOS 16, *) {
            ViewThatFits(in: .vertical) {
                contents(compact: compact, artHeight: cover)
                contents(compact: compact, artHeight: min(cover, 146))
                contents(compact: true, artHeight: 92)
                ScrollView { contents(compact: compact, artHeight: 92) }
            }
        } else {
            ScrollView {
                contents(compact: compact, artHeight: cover)
                    .frame(minHeight: height, alignment: .top)
            }
        }
    }

    private func contents(compact: Bool, artHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 14) {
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

            #if DEBUG || SONA_STUDIO
            if let shelf, let create = shelf.create?("game"),
               !StudioCatalogIdeas.starters(kind: "game", sound: targetSound.uppercased()).isEmpty {
                createCard(shelf, open: create, compact: compact)
                if let dailyStory {
                    adventureLink(dailyStory, compact: compact)
                } else if hasGames, recentGame == nil {
                    paintedLink("Games", image: "home-arcade", accent: SonaPalette.lavender,
                                compact: true, identifier: "home-games") { onOpen(.games) }
                }
                DailyArcadeTile(compact: compact)
            } else {
                dailyFeature(compact: compact, artHeight: artHeight)
            }
            #else
            dailyFeature(compact: compact, artHeight: artHeight)
            #endif

            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { paintedLinks(compact: true) }
            } else {
                HStack(alignment: .top, spacing: 10) { paintedLinks(compact: compact) }
            }
            if (recentGame != nil || dailyStory != nil), hasHomework {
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

        }
        .padding(.horizontal, compact ? 16 : 20)
        .padding(.top, compact ? 6 : 10)
        .padding(.bottom, compact ? 10 : 16)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func dailyFeature(compact: Bool, artHeight: CGFloat) -> some View {
        DailyArcadeTile()
        if let dailyStory {
            adventureCard(dailyStory, height: artHeight)
        } else if hasGames {
            gameHero(compact: compact)
        }
    }

    #if DEBUG || SONA_STUDIO
    // Home exposes fictional prompts only. Free text and voice input stay
    // behind the same parent check and Premium gate as the shelf editor.
    private func createCard(_ shelf: StudioShelfItems, open: @escaping @MainActor () -> Void, compact: Bool) -> some View {
        let sound = targetSound.uppercased()
        let count = StudioCatalogIdeas.starters(kind: "game", sound: sound).count
        let canDictate = StudioDictation.canDictate
        return VStack(alignment: .leading, spacing: compact ? 5 : 10) {
            HStack(spacing: 8) {
                Image("echo-cheer").resizable().scaledToFit()
                    .frame(width: compact ? 46 : 58, height: compact ? 46 : 58).accessibilityHidden(true)
                Text("What should we make?")
                    .font(.system(compact ? .headline : .title3, design: .rounded).weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button {
                    starterIndex = (starterIndex + 1) % max(1, count)
                } label: {
                    Image(systemName: "shuffle").font(.headline).frame(width: 44, height: 44)
                        .background(.white.opacity(0.7), in: Circle())
                }.buttonStyle(SonaPressStyle()).accessibilityLabel("Show more ideas")
                    .accessibilityIdentifier("home-studio-shuffle")
            }
            Button(action: open) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(SonaPalette.teal)
                    Text(canDictate ? "Type or speak an idea" : "Type your own idea")
                        .font(.system(.body, design: .rounded).weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: canDictate ? "mic.fill" : "pencil")
                        .foregroundStyle(.white).frame(width: 34, height: 34)
                        .background(SonaPalette.teal, in: Circle())
                }
                .padding(.leading, 14).padding(.trailing, 7).padding(.vertical, 7)
                .background(.white, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(SonaPalette.teal.opacity(0.27)))
            }
            .buttonStyle(SonaPressStyle()).accessibilityHint("Open the parent check to create a game or storybook.")
            .accessibilityIdentifier("home-studio-idea")
            ForEach(["game", "book"], id: \.self) { kind in
                let ideas = StudioCatalogIdeas.starters(kind: kind, sound: sound)
                if ideas.indices.contains(starterIndex), let choose = shelf.starter?(kind, starterIndex) {
                    Button(action: choose) {
                        HStack(spacing: 10) {
                            Image(systemName: kind == "book" ? "book.fill" : "gamecontroller.fill")
                                .font(.body).frame(width: 34, height: 34)
                                .background(kind == "book" ? SonaPalette.yellow : SonaPalette.lavender, in: Circle())
                                .accessibilityHidden(true)
                            Text(ideas[starterIndex]).font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.left").font(.footnote.bold()).foregroundStyle(SonaPalette.teal)
                        }
                        .padding(.horizontal, 10).padding(.vertical, compact ? 6 : 9)
                        .frame(minHeight: 44).background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 17))
                    }.buttonStyle(SonaPressStyle())
                        .accessibilityHint("Open this idea in the parent editor. You can change it first.")
                        .accessibilityIdentifier("home-studio-" + kind)
                }
            }
        }
        .padding(compact ? 9 : 15)
        .background(LinearGradient(colors: [Color(red: 0.71, green: 0.92, blue: 1), SonaPalette.mint],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26))
    }

    private func adventureLink(_ story: DailyStory, compact: Bool) -> some View {
        let complete = dailyProgress.next == .finished
        return Button(action: onAdventure) {
            HStack(spacing: 12) {
                Image(story.game.cover).resizable().scaledToFill().frame(width: compact ? 34 : 44, height: compact ? 34 : 44)
                    .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily Adventure").font(.system(.subheadline, design: .rounded).bold())
                    Text(complete ? "Completed today" : dailyProgress.pagesRead > 0 ? dailyProgress.shortcut : story.title)
                        .font(.footnote).foregroundStyle(SonaPalette.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: complete ? "checkmark.circle.fill" : storyAccess ? "chevron.right" : "lock.fill")
                    .foregroundStyle(SonaPalette.teal)
            }.padding(.leading, 8).padding(.trailing, 16).padding(.vertical, compact ? 5 : 7)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(SonaPressStyle()).disabled(complete)
            .accessibilityIdentifier("home-adventure")
    }
    #endif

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
                .foregroundStyle(EchoAction.ink).background(EchoAction.fill)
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
        if hasGames {
            Button(action: onCollection) {
                Image(systemName: "slider.horizontal.3")
                    .font(.title3.bold())
                    .frame(width: 46, height: 46)
                    .background(.white.opacity(0.72), in: Circle())
            }
            .buttonStyle(SonaPressStyle())
            .accessibilityLabel("Game levels")
            .accessibilityIdentifier("home-levels")
        }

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

    private func adventureCard(_ story: DailyStory, height: CGFloat) -> some View {
        let complete = dailyProgress.next == .finished
        let title = storyAccess ? dailyProgress.shortcut : "Sona Premium"
        return Button(action: onAdventure) {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: height)
                    .overlay(Image(story.game.cover).resizable().scaledToFill())
                    .clipped()
                    .overlay {
                        if let art = story.pages.first?.art {
                            NativeHomeArtwork(paths: [art])
                                .offset(y: height < 150 ? -22 : 0)
                        }
                    }
                    .clipped()
                    .accessibilityHidden(true)
                    .overlay(alignment: .topTrailing) {
                        Label("Daily Adventure", systemImage: "book.fill")
                            .font(.system(.caption, design: .rounded).bold())
                            .padding(.horizontal, 11).padding(.vertical, 7)
                            .foregroundStyle(SonaPalette.ink).background(SonaPalette.paper, in: Capsule())
                            .padding(11)
                    }
                VStack(alignment: .leading, spacing: 7) {
                    Text(story.title).font(.system(.title2, design: .rounded).weight(.heavy))
                    Text(story.mission).font(.subheadline)
                        .accessibilityIdentifier("home-adventure-hook")
                    HStack(spacing: 5) {
                        ForEach(0..<12, id: \.self) { i in
                            if i == DailyStory.gameBreak {
                                Image(systemName: "gamecontroller.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(dailyProgress.won ? SonaPalette.teal : Color.secondary)
                            }
                            Capsule().fill(i < dailyProgress.pagesRead ? SonaPalette.teal : SonaPalette.mint)
                                .frame(height: 6)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(dailyProgress.pagesRead) of 12 pages complete")
                    HStack {
                        Text(title).font(.system(.headline, design: .rounded).bold())
                            .accessibilityIdentifier("home-adventure-action")
                        Spacer(minLength: 3)
                        Image(systemName: complete ? "checkmark.circle.fill" : storyAccess ? "arrow.right.circle.fill" : "lock.fill")
                            .font(.title3)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .modifier(EchoAction()).padding(.top, 3)
                }
                .padding(.horizontal, 16).padding(.vertical, 13)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.white, in: RoundedRectangle(cornerRadius: 23))
            .clipShape(RoundedRectangle(cornerRadius: 23))
            .contentShape(RoundedRectangle(cornerRadius: 23))
        }
        .buttonStyle(SonaPressStyle()).disabled(complete)
        .accessibilityIdentifier("home-adventure")
    }

    @ViewBuilder
    private func paintedLinks(compact: Bool) -> some View {
        if hasGames && (recentGame != nil || dailyStory != nil) {
            paintedLink("Games", image: "home-arcade", accent: SonaPalette.lavender, compact: compact,
                        identifier: "home-games") { onOpen(.games) }
        }
        paintedLink("Books", image: "home-books", accent: SonaPalette.yellow, tag: home?.booksTag,
                    compact: compact, identifier: "home-books") { onOpen(.books) }
        if recentGame == nil, dailyStory == nil, hasHomework {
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
                accent.frame(height: compact ? 46 : 82)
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
