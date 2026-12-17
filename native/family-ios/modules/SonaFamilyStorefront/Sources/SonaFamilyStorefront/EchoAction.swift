import SwiftUI

/// The same raised face for the primary action in setup, the store and play.
/// Keep the bright fill separate from the darker tint used on light paper.
public struct EchoAction: ViewModifier {
    @Environment(\.isEnabled) private var enabled

    public enum Palette { case lagoon, sky, wing }
    public static let palette: Palette = .lagoon
    public static var fill: Color { color(0x49e2c2, 0x45d2fa, 0x0874a7) }
    public static var edge: Color { color(0x10ac99, 0x169fce, 0x07507e) }
    public static var ink: Color { color(0x073d46, 0x093755, 0xffffff) }
    public static var accent: Color { color(0x006d67, 0x006696, 0x0b5e91) }
    public static var selection: Color { color(0xe3fbf5, 0xe4f8ff, 0xe7f2ff) }
    public static var wash: Color { color(0xcdf9ee, 0xcdf4ff, 0xd3ebff) }

    private static func color(_ lagoon: UInt32, _ sky: UInt32, _ wing: UInt32) -> Color {
        let hex = palette == .lagoon ? lagoon : (palette == .sky ? sky : wing)
        return Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                     blue: Double(hex & 255) / 255)
    }

    public init() {}
    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content.foregroundStyle(enabled ? Self.ink : Color(red: 0.31, green: 0.37, blue: 0.42))
            .background(shape.fill(enabled ? Self.fill : Color(red: 0.87, green: 0.90, blue: 0.91))
                .shadow(color: enabled ? Self.edge : .clear, radius: 0, y: 4))
            .contentShape(shape)
    }

    public struct Style: ButtonStyle {
        public init() {}
        public func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(.headline, design: .rounded).weight(.bold))
                .padding(.horizontal, 14).frame(minHeight: 48)
                .modifier(EchoAction())
                .opacity(configuration.isPressed ? 0.82 : 1)
        }
    }
}
