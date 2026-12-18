import SwiftUI

/// The same raised face for the primary action in setup, the store and play.
/// Keep the bright fill separate from the darker tint used on light paper.
public struct EchoAction: ViewModifier {
    @Environment(\.isEnabled) private var enabled

    public static let fill = color(0xbd450c)
    public static let edge = color(0x8c2e08)
    public static let ink = Color.white
    public static let accent = color(0xb6400b)
    public static let selection = color(0xffead4)
    public static let wash = color(0xfff8ef)

    private static func color(_ hex: UInt32) -> Color {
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
