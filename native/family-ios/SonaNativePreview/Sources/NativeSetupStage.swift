#if canImport(UIKit)
import SwiftUI
import UIKit
import CoreText

/// The loud look of the App Store pictures (Travis, 2 Jan 2027): one solid
/// colour a page, a wave along the bottom, a big Echo and white rounded words.
enum SonaDisplayFont {
    static let name = "Baloo2-ExtraBold"
    /// Registers the font once. A phone that refuses it draws its own instead.
    static let register: Void = {
        let found = Bundle.main.url(forResource: name, withExtension: "ttf")
            ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Resources/Fonts")
        if let found { CTFontManagerRegisterFontsForURL(found as CFURL, .process, nil) }
    }()
    static func font(_ size: CGFloat, _ zoom: CGFloat = 1) -> Font {
        _ = register
        // The larger text size an iPad page asks for already grows a title by 1.21.
        return .custom(name, size: size * max(1, zoom / 1.21), relativeTo: .title)
    }
}

/// An iPad held upright has room to spare, so the same page is drawn bigger
/// instead of leaving a phone-sized column in the middle. 1 everywhere else.
enum SetupZoom {
    static func fit(_ size: CGSize) -> CGFloat {
        guard size.width >= 700, size.height >= 1_000 else { return 1 }
        return max(1, min(1.5, size.width / 580, size.height / 840))
    }
}
private struct SetupZoomKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues {
    var setupZoom: CGFloat {
        get { self[SetupZoomKey.self] }
        set { self[SetupZoomKey.self] = newValue }
    }
}

enum SetupStage {
    static func color(_ hex: UInt32) -> Color { NativeSetupArtworkStyle.color(hex) }
    static let ink = color(0x2f2a4a), sun = color(0xffcf4d), sound = color(0xd94414), muted = color(0x6b6485)

    struct Look {
        let back, wave, button: UInt32
        var dark = false
        var text: Color { dark ? SetupStage.ink : .white }
    }
    static func look(_ step: NativeSetupDraft.Step) -> Look {
        switch step {
        case .welcome, .hard: return Look(back: 0xf25a34, wave: 0xd9431f, button: 0xc93a17)
        case .name, .demo: return Look(back: 0x0b84c6, wave: 0x0872b0, button: 0x0872b0)
        case .sounds, .reminder: return Look(back: 0x6a45d9, wave: 0x5230bd, button: 0x5230bd)
        case .rachel: return Look(back: 0xffcf4d, wave: 0xf7b32b, button: 0x7a4b00, dark: true)
        case .ready: return Look(back: 0x17935a, wave: 0x0f7a49, button: 0x0f7a49)
        }
    }
}

struct SetupWave: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.width * x, y: rect.height * y) }
        var path = Path()
        path.move(to: at(0, 0.3))
        path.addCurve(to: at(0.58, 0.22), control1: at(0.23, 0), control2: at(0.4, 0))
        path.addCurve(to: at(1, 0.3), control1: at(0.74, 0.44), control2: at(0.86, 0.5))
        path.addLine(to: at(1, 1)); path.addLine(to: at(0, 1)); path.closeSubpath()
        return path
    }
}

/// The colour changes under the pages while they slide, so no page cuts.
struct SetupBackdrop: View {
    let step: NativeSetupDraft.Step
    var body: some View {
        let look = SetupStage.look(step)
        GeometryReader { area in
            ZStack(alignment: .bottom) {
                SetupStage.color(look.back)
                SetupWave().fill(SetupStage.color(look.wave))
                    .frame(height: area.size.height * (step == .welcome ? 0.36 : 0.26))
                if step == .demo {
                    Image("fruit-slice-coast").resizable().scaledToFill()
                        .frame(width: area.size.width, height: area.size.height).clipped()
                        .overlay(LinearGradient(colors: [SetupStage.color(0x0b64a8).opacity(0.8), .clear],
                                                startPoint: .top, endPoint: .center))
                        .transition(.opacity)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// A page's big words. The font leaves a lot of air between lines, so each line
/// is its own text, pulled together, and a long name shrinks only its own line.
struct SetupTitle: View {
    let text: String
    var compact = false
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1
    @Environment(\.setupZoom) private var zoom
    var body: some View {
        let plain: CGFloat = compact ? 33 : 41
        let size = plain * max(1, zoom / 1.21)
        VStack(spacing: -size * 0.5 * scale) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                Text(line).font(SonaDisplayFont.font(size))
                    .lineLimit(1).minimumScaleFactor(0.45)
            }
        }
        .padding(.vertical, -size * 0.14)
        .frame(maxWidth: .infinity)
        .privacySensitive()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// What a child says, in the bubble from the App Store pictures.
struct SetupBubble: View {
    let text: String
    var size: CGFloat = 60
    var tailLeading = true
    @Environment(\.setupZoom) private var zoom
    var body: some View {
        let size = self.size * zoom
        return Text(text).font(SonaDisplayFont.font(self.size, zoom)).foregroundColor(SetupStage.sound)
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(height: size * 1.1)
            .padding(.horizontal, size * 0.44).padding(.top, size * 0.16).padding(.bottom, size * 0.06)
            .background(alignment: tailLeading ? .bottomLeading : .bottomTrailing) {
                Tail().fill(Color.white).frame(width: 34 * zoom, height: 32 * zoom)
                    .scaleEffect(x: tailLeading ? 1 : -1)
                    .offset(x: (tailLeading ? 26 : -26) * zoom, y: 20 * zoom)
            }
            .background(RoundedRectangle(cornerRadius: size * 0.62, style: .continuous).fill(Color.white))
            .compositingGroup() // one shadow for the whole bubble, none behind the letters
            .shadow(color: SetupStage.ink.opacity(0.22), radius: 9, y: 7)
    }
    private struct Tail: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: rect.width, y: 0))
            path.addLine(to: CGPoint(x: rect.width * 0.1, y: rect.height))
            path.closeSubpath()
            return path
        }
    }
}

struct SetupButtonLabel: View {
    let title: String
    let color: UInt32
    var compact = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.setupZoom) private var zoom
    var body: some View {
        Text(title).font(SonaDisplayFont.font(compact ? 22 : 24, zoom))
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundColor(SetupStage.color(color))
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: zoom * (compact ? 54 : 62))
            .background(Capsule().fill(Color.white).shadow(color: Color.black.opacity(0.17), radius: 0, y: 5))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.55)
    }
}

/// A picture that takes the room that is left, and no more.
struct SetupPicture: View {
    let name: String
    var body: some View {
        Image(name).resizable().scaledToFit()
            .shadow(color: SetupStage.ink.opacity(0.25), radius: 9, y: 8)
            .accessibilityHidden(true)
    }
}
#endif
