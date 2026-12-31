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
    let hasGames: Bool
    let dailyStory: DailyStory?
    let dailyProgress: DailyStoryProgress
    var hasHomework = false
    let onHomework: () -> Void
    let storyAccess: Bool
    let onStory: () -> Void
    let onOpen: (Destination) -> Void
    let onGrownUps: () -> Void
    let onBuddy: () -> Void
    let onRewards: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dailyArcade) private var daily
    #if DEBUG || SONA_STUDIO
    @Environment(\.studioShelf) private var shelf
    #endif

    // A launch closure goes through the same parent check as Studio.
    private var create: (@MainActor () -> Void)? {
        #if DEBUG || SONA_STUDIO
        return shelf?.create?("game") ?? shelf?.create?("book")
        #else
        return nil
        #endif
    }

    var body: some View {
        GeometryReader { screen in
            TimelineView(.everyMinute) { tick in
                let streak = daily.map { ArcadeCalendar.streak($0.dates, on: ArcadeCalendar.day(tick.date)) } ?? 0
                let layout = HomeLayout(height: screen.size.height, large: typeSize > .large,
                                        story: dailyStory != nil, homework: hasHomework,
                                        streak: streak > 0, creation: create != nil)
                Group {
                    if layout.scrolls {
                        ScrollView { contents(layout, streak: streak) }
                    } else {
                        contents(layout, streak: streak)
                    }
                }.frame(width: screen.size.width, height: screen.size.height, alignment: .top)
            }
        }
        .background(SonaPalette.paper.ignoresSafeArea())
        .foregroundStyle(SonaPalette.ink)
    }

    private func contents(_ layout: HomeLayout, streak: Int) -> some View {
        VStack(spacing: layout.gap) {
            if typeSize.isAccessibilitySize {
                HStack { brand }
                adult
            } else {
                HStack(spacing: 8) {
                    brand
                    Spacer(minLength: 0)
                    adult
                }
            }
            if let dailyStory { today(dailyStory, layout: layout) }
            if hasHomework {
                Button(action: onHomework) {
                    HStack(spacing: 8) {
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "waveform").accessibilityHidden(true)
                        }
                        Text("Assigned practice").fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 17, weight: .bold))
                            .accessibilityHidden(true)
                    }
                    .font(.system(.headline, design: .rounded).bold())
                    .padding(.horizontal, 14).padding(.vertical, typeSize.isAccessibilitySize ? 10 : 0)
                    .frame(minHeight: 46)
                    .background(SonaPalette.mint, in: RoundedRectangle(cornerRadius: 16))
                }
                .accessibilityIdentifier("home-practice")
            }

            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) { tiles(layout) }
            } else {
                HStack(alignment: .top, spacing: 12) { tiles(layout) }
            }
            if streak > 0 {
                Button(action: onRewards) {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill").font(.system(size: 21)).foregroundStyle(.orange).accessibilityHidden(true)
                        Text(streak == 1 ? "1 day in a row" : "\(streak) days in a row")
                            .font(.system(.headline, design: .rounded).bold())
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).accessibilityHidden(true)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityHint("Open rewards")
                .accessibilityIdentifier("home-streak")
            }
            if let create {
                Button(action: create) {
                    Label("Make a game or book", systemImage: "pencil")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(SonaPalette.teal)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityHint("Opens the grown-ups check, then a blank idea in Studio.")
                .accessibilityIdentifier("home-make")
            }
        }
        .buttonStyle(SonaPressStyle())
        .padding(.horizontal, layout.tight ? 14 : 20)
        .padding(.vertical, layout.inset)
        .frame(maxWidth: 580).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var brand: some View {
        Button(action: onBuddy) {
            Image(buddy.asset).resizable().scaledToFit().padding(3)
                .frame(width: 48, height: 48)
                .background(SonaPalette.yellow, in: Circle())
        }
        .accessibilityLabel("Choose your buddy")
        .accessibilityValue(buddy.title)
        Text("Sona").font(.system(.title, design: .rounded).weight(.heavy))
            .accessibilityAddTraits(.isHeader)
    }

    private var adult: some View {
        Button(action: onGrownUps) {
            Label("Grown-ups", systemImage: "lock.fill")
                .font(.system(.subheadline, design: .rounded).bold())
                .padding(.horizontal, 14).padding(.vertical, typeSize.isAccessibilitySize ? 12 : 0)
                .frame(minHeight: 46)
                .background(.white, in: Capsule())
        }.accessibilityIdentifier("home-grownups")
    }

    private func today(_ story: DailyStory, layout: HomeLayout) -> some View {
        let next = dailyProgress.next(in: story)
        let complete = next == .finished
        // The story is read: its card becomes the game that comes after.
        let prize = next == .play ? story.game : nil
        let icon = complete ? "checkmark" : storyAccess ? "play.fill" : "lock.fill"
        let circle: CGFloat = layout.tight ? 54 : 68
        let heading = complete ? "Come back tomorrow!" : prize != nil ? "Story done! Now play" : "Today’s story"
        let title = prize?.title ?? story.book.title
        let action = Image(systemName: icon)
            .font(.system(size: circle * 0.42, weight: .bold))
            .padding(.leading, icon == "play.fill" ? 4 : 0)
            .frame(width: circle, height: circle)
            .foregroundStyle(.white)
            .background(complete ? SonaPalette.teal : EchoAction.fill, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 4))
            .shadow(color: .black.opacity(0.22), radius: 5, y: 3)
        return Button(action: onStory) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    SonaPalette.mint
                        .overlay {
                            if let prize { Image(prize.cover).resizable().scaledToFill() }
                            else { NativeHomeArtwork(paths: [story.book.cover]) }
                        }
                        .clipped()
                    if layout.scrolls {
                        action.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        LinearGradient(colors: [.clear, .black.opacity(0.82)],
                                       startPoint: UnitPoint(x: 0.5, y: layout.tight ? 0.25 : 0.50), endPoint: .bottom)
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(heading)
                                    .font(.system(complete ? .headline : .subheadline, design: .rounded).bold())
                                if !complete {
                                    Text(title)
                                        .font(.system(layout.tight ? .title3 : .title, design: .rounded).weight(.heavy))
                                        .lineLimit(2).minimumScaleFactor(0.76)
                                }
                            }.foregroundStyle(.white).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            action
                        }.padding(layout.tight ? 14 : 20)
                    }
                }.frame(height: layout.storyHeight)
                if layout.scrolls {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(heading).font(.headline)
                        if !complete { Text(title).font(.system(.title2, design: .rounded).weight(.heavy)) }
                    }.padding(14).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(.white).background(SonaPalette.teal)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .disabled(complete)
        .accessibilityLabel(complete ? heading : heading + ", " + title)
        .accessibilityValue(complete ? "" : !storyAccess ? "Sona Premium" : prize != nil ? "" : dailyProgress.page > 0 ? "Continue, page \(dailyProgress.page + 1)" : "Read, then play a game")
        .accessibilityIdentifier("home-story")
    }

    @ViewBuilder private func tiles(_ layout: HomeLayout) -> some View {
        if hasGames { tile("Games", image: "home-arcade", tint: SonaPalette.lavender, layout: layout, opening: .games) }
        tile("Books", image: "home-books", tint: SonaPalette.yellow, layout: layout, opening: .books)
    }

    private func tile(_ name: String, image: String, tint: Color, layout: HomeLayout, opening: Destination) -> some View {
        Button { onOpen(opening) } label: {
            VStack(spacing: 0) {
                tint.frame(height: layout.pictureHeight)
                    .overlay(Image(image).resizable().scaledToFill()).clipped()
                    .accessibilityHidden(true)
                Text(name).font(.system(.title3, design: .rounded).weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
                    .frame(maxWidth: .infinity, minHeight: layout.labelHeight)
            }.background(tint)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 20))
        }.accessibilityIdentifier(opening == .games ? "home-games" : "home-books")
    }
}

/// The tab host has already removed its safe areas. Reserve every tap target
/// before dividing the remaining height between the painted illustrations.
private struct HomeLayout {
    let tight, scrolls: Bool
    let gap, inset, labelHeight, pictureHeight, storyHeight: CGFloat

    init(height: CGFloat, large: Bool, story: Bool, homework: Bool, streak: Bool, creation: Bool) {
        tight = height < 600
        scrolls = large || height < 395
        gap = tight ? 6 : 12
        inset = tight ? 5 : 12
        labelHeight = tight ? 34 : 42
        let header: CGFloat = 48
        let extras: CGFloat = (homework ? 46 + gap : 0) + (streak ? 44 + gap : 0) + (creation ? 44 + gap : 0)
        let reserved = 2 * inset + header + extras + labelHeight + (story ? 2 : 1) * gap
        let space = max(150, height - reserved)
        let fraction: CGFloat = story ? 0.32 : 1
        pictureHeight = scrolls ? 128 : min(story ? 214 : 270, (space * fraction).rounded(.down))
        storyHeight = scrolls ? 240 : min(438, space - pictureHeight)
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
