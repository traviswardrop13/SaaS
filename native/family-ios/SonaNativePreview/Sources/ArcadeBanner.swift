import SwiftUI

private struct ArcadeBannerKey: EnvironmentKey {
    static let defaultValue: AnyView? = nil
}
private struct ArcadePauseKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}
extension EnvironmentValues {
    /// One line about the child's voice. Every board shows it under its hearts.
    var arcadeBanner: AnyView? {
        get { self[ArcadeBannerKey.self] }
        set { self[ArcadeBannerKey.self] = newValue }
    }
    var arcadePause: (() -> Void)? {
        get { self[ArcadePauseKey.self] }
        set { self[ArcadePauseKey.self] = newValue }
    }
}

struct ArcadeBannerSlot: View {
    @Environment(\.arcadeBanner) private var banner
    var body: some View { banner }
}

/// The button at the top left of a board. In a run that can pause it pauses,
/// and the pause card has the way out, so one stray tap never ends a game.
struct ArcadeLeaveButton: View {
    var fill = Color.white
    var identifier = "arcade-close"
    let close: () -> Void
    @Environment(\.arcadePause) private var pause

    var body: some View {
        Button { if let pause { pause() } else { close() } } label: {
            Image(systemName: pause == nil ? "xmark" : "pause.fill")
                .font(.system(size: 20, weight: .bold))
                .frame(width: 46, height: 46)
                .background(fill, in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(pause == nil ? "Back to games" : "Pause game")
        .accessibilityIdentifier(identifier)
    }
}

enum ArcadeBannerPalette {
    static let ink = Color(red: 0.16, green: 0.12, blue: 0.32)
    static let cream = Color(red: 1, green: 0.98, blue: 0.92)
    static let gold = Color(red: 1, green: 0.86, blue: 0.35)
}

/// Small and see-through to a finger, so it never costs the child a tap.
struct ArcadeBannerPill: View {
    let text: String
    var symbol: String? = nil
    var bright = false
    /// 1 to 0 while a slowdown runs out.
    var remaining: Double? = nil

    var body: some View {
        HStack(spacing: 7) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(text).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
        }
        .font(.system(.subheadline, design: .rounded).weight(.heavy))
        .foregroundStyle(ArcadeBannerPalette.ink)
        .padding(.horizontal, 15).padding(.top, 8).padding(.bottom, remaining == nil ? 8 : 11)
        .background(bright ? ArcadeBannerPalette.gold : ArcadeBannerPalette.cream)
        .overlay(alignment: .bottomLeading) {
            if let remaining {
                GeometryReader { area in
                    Rectangle().fill(ArcadeBannerPalette.ink)
                        .frame(width: area.size.width * CGFloat(min(1, max(0, remaining))))
                }
                .frame(height: 4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .compositingGroup()
        .shadow(color: .black.opacity(0.16), radius: 1, y: 3)
    }
}

/// The break screen, in the same cream, ink and purple as the rest of Sona.
struct ArcadePauseCard: View {
    let title: String
    let reps: Int
    let exitLabel: String
    let resume: () -> Void
    let exit: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [ArcadeBannerPalette.ink.opacity(0.62), ArcadeBannerPalette.ink.opacity(0.84)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            GeometryReader { area in
                ScrollView {
                    card.frame(maxWidth: .infinity, minHeight: area.size.height)
                }
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.76)) { shown = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("arcade-paused")
    }

    private var card: some View {
        VStack(spacing: 0) {
            Image("echo-welcome").resizable().scaledToFit().frame(height: 132)
                .padding(.top, 20).padding(.bottom, 10)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [SonaPalette.lavender, SonaPalette.paper],
                                           startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Taking a break")
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Text(title).font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(SonaPalette.muted)
            }
            .multilineTextAlignment(.center).padding(.horizontal, 22).padding(.top, 14)
            Label("\(reps) \(reps == 1 ? "rep" : "reps") so far", systemImage: "star.fill")
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .foregroundStyle(SonaPalette.teal)
                .padding(.horizontal, 18).frame(minHeight: 42)
                .background(SonaPalette.mint, in: Capsule())
                .padding(.vertical, 20)
            Button(action: resume) { Label("Keep playing", systemImage: "play.fill") }
                .buttonStyle(RoundActionStyle())
                .padding(.horizontal, 22)
                .accessibilityIdentifier("arcade-resume")
            Button(exitLabel, action: exit)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(SonaPalette.muted)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(Rectangle())
                .padding(.top, 8)
                .buttonStyle(SonaPressStyle())
        }
        .padding(.bottom, 14)
        .background(SonaPalette.paper)
        .foregroundStyle(SonaPalette.ink)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(.white, lineWidth: 3))
        // One shape first, or every word and button inside casts its own shadow.
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 24, y: 12)
        .frame(maxWidth: 350)
        .padding(22)
        .scaleEffect(shown || reduceMotion ? 1 : 0.88)
        .opacity(shown || reduceMotion ? 1 : 0)
    }
}

#if DEBUG
/// "--picture play:glide" and "--picture pause:glide" hold a game still for
/// the review pictures `.github/workflows/ios.yml` takes.
enum ArcadePicture {
    private static let wanted: String = {
        let args = ProcessInfo.processInfo.arguments
        guard let at = args.firstIndex(of: "--picture"), args.indices.contains(at + 1) else { return "" }
        return args[at + 1]
    }()
    static let paused = wanted.hasPrefix("pause:")
    static let posing = paused || wanted.hasPrefix("play:")
}
#endif
