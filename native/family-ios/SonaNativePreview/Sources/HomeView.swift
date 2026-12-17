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

    @State private var showOptions = false

    var body: some View {
        GeometryReader { screen in
            let height = screen.size.height
            let compact = height < 640
            Group {
                if #available(iOS 16, *), !typeSize.isAccessibilitySize {
                    ViewThatFits(in: .vertical) {
                        contents(height: height, compact: compact)
                        contents(height: height, compact: true)
                        scrollingContents(height: height)
                    }
                } else {
                    scrollingContents(height: height)
                }
            }
            .frame(width: screen.size.width, height: height, alignment: .top)
        }
        .background(SonaPalette.paper.ignoresSafeArea())
        .foregroundStyle(SonaPalette.ink)
    }

    private func scrollingContents(height: CGFloat) -> some View {
        ScrollView {
            contents(height: height, compact: true).frame(minHeight: height)
        }
    }

    private func contents(height: CGFloat, compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 16) {
            header
            Spacer(minLength: 0)
            #if DEBUG || SONA_STUDIO
            if let shelf, let create = shelf.create?("game"),
               !StudioCatalogIdeas.suggestions(kind: "game", sound: targetSound.uppercased()).isEmpty {
                creator(shelf, open: create, compact: compact, height: height)
                Spacer(minLength: 0)
                if let dailyStory { adventureLink(dailyStory) }
            } else {
                dailyFeature(compact: compact, height: height)
            }
            #else
            dailyFeature(compact: compact, height: height)
            #endif

            if hasHomework {
                Button(action: onHomework) {
                    Label("Assigned practice", systemImage: "waveform")
                        .font(.system(.headline, design: .rounded).bold())
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .modifier(EchoAction())
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityIdentifier("home-practice")
            }
        }
        .padding(.horizontal, compact ? 16 : 22)
        .padding(.top, compact ? 4 : 10)
        .padding(.bottom, compact ? 12 : 22)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Sona")
                .font(.system(.title, design: .rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            DailyArcadeTile(streakOnly: true)
            Button { showOptions = true } label: {
                Image(systemName: "gearshape")
                    .font(.title2.weight(.semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(SonaPressStyle())
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("home-settings")
            .confirmationDialog("Settings", isPresented: $showOptions, titleVisibility: .visible) {
                Button("Parent settings", action: onGrownUps).accessibilityIdentifier("home-grownups")
                if hasGames {
                    Button("Game levels", action: onCollection).accessibilityIdentifier("home-levels")
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func buddyButton(size: CGFloat) -> some View {
        Button(action: onBuddy) {
            Image(buddy.asset).resizable().scaledToFit()
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityLabel("Choose your buddy")
        .accessibilityValue(buddy.title)
    }

    private var practiceStatus: some View {
        let sound = targetSound == "THV" ? "TH (v)" : targetSound
        let progress = goal.flatMap { goal -> String? in
            guard goal.goal > 0 else { return nil }
            return goal.done ? "Goal reached" : "\(goal.n) of \(goal.goal) reps today"
        }
        let parts = [sound.isEmpty ? nil : "Practicing \(sound)", progress].compactMap { $0 }
        return Group {
            if !parts.isEmpty {
                Text(parts.joined(separator: "  ·  "))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(SonaPalette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home-practice-status")
            }
        }
    }

    @ViewBuilder
    private func dailyFeature(compact: Bool, height: CGFloat) -> some View {
        buddyButton(size: compact ? 72 : 110)
        practiceStatus
        if let dailyStory {
            adventureCard(dailyStory, height: compact ? 96 : min(270, height * 0.28))
        } else if hasGames {
            gameHero(compact: compact)
        } else {
            Button("Open Books") { onOpen(.books) }.buttonStyle(EchoAction.Style())
        }
        Spacer(minLength: 0)
    }

    #if DEBUG || SONA_STUDIO
    // Only the existing parent gate can open an editable prompt or dictation.
    private func creator(_ shelf: StudioShelfItems, open: @escaping @MainActor () -> Void,
                         compact: Bool, height: CGFloat) -> some View {
        let canDictate = StudioDictation.canDictate
        return VStack(spacing: compact ? 14 : 24) {
            VStack(spacing: compact ? 6 : 10) {
                buddyButton(size: compact ? 100 : min(198, height * 0.22))
                Text("What should we make?")
                    .font(.system(compact ? .title2 : .title, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                practiceStatus
            }
            VStack(spacing: compact ? 6 : 12) {
                Button(action: open) {
                    HStack(spacing: 8) {
                        Text(canDictate ? "Type or speak an idea" : "Type your own idea")
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .foregroundStyle(SonaPalette.muted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: canDictate ? "mic.fill" : "pencil")
                            .font(.title3.bold()).foregroundStyle(EchoAction.ink)
                            .frame(width: 44, height: 44)
                            .background(EchoAction.fill, in: Circle())
                    }
                    .padding(.leading, 20).padding(.trailing, 8).padding(.vertical, 8)
                    .background(.white, in: RoundedRectangle(cornerRadius: 30))
                    .overlay(RoundedRectangle(cornerRadius: 30).stroke(EchoAction.accent.opacity(0.18)))
                    .shadow(color: SonaPalette.ink.opacity(0.07), radius: 7, y: 3)
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityHint("Open the parent check to create a game or storybook.")
                .accessibilityIdentifier("home-studio-idea")
                suggestions(shelf)
            }
        }
    }

    @ViewBuilder
    private func suggestions(_ shelf: StudioShelfItems) -> some View {
        let sound = targetSound.uppercased()
        let games = StudioCatalogIdeas.suggestions(kind: "game", sound: sound)
        let books = StudioCatalogIdeas.suggestions(kind: "book", sound: sound)
        let buttons = Group {
            ForEach(["game", "book"], id: \.self) { kind in
                let ideas = kind == "book" ? books : games
                if ideas.indices.contains(starterIndex), let choose = shelf.starter?(kind, starterIndex) {
                    let idea = ideas[starterIndex]
                    Button(action: choose) {
                        HStack(spacing: 5) {
                            Image(systemName: kind == "book" ? "book.fill" : "gamecontroller.fill")
                            Text(idea.title).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.system(.footnote, design: .rounded).bold())
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(EchoAction.accent.opacity(0.07), in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(idea.prompt)
                    .accessibilityHint("Open this idea in the parent editor. You can change it first.")
                    .accessibilityIdentifier("home-studio-" + kind)
                }
            }
            if games.count > 1 {
                Button { starterIndex = (starterIndex + 1) % games.count } label: {
                    Image(systemName: "shuffle").font(.headline)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Show more ideas")
                .accessibilityIdentifier("home-studio-shuffle")
            }
        }
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 4) { buttons }
            } else {
                HStack(spacing: 5) { buttons }
            }
        }
        .foregroundStyle(EchoAction.accent)
        .buttonStyle(SonaPressStyle())
    }

    private func adventureLink(_ story: DailyStory) -> some View {
        let complete = dailyProgress.next == .finished
        return Button(action: onAdventure) {
            HStack(spacing: 12) {
                Image(story.game.cover).resizable().scaledToFill().frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 14)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Daily Adventure").font(.system(.headline, design: .rounded).bold())
                    Text(complete ? "Completed today" : dailyProgress.pagesRead > 0 ? dailyProgress.shortcut : story.title)
                        .font(.subheadline).foregroundStyle(SonaPalette.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: complete ? "checkmark.circle.fill" : storyAccess ? "chevron.right" : "lock.fill")
                    .foregroundStyle(SonaPalette.muted)
            }
            .padding(.vertical, 8).padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(SonaPressStyle()).disabled(complete)
        .accessibilityIdentifier("home-adventure")
    }
    #endif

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
