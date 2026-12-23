import SwiftUI

/// Shared layout and interaction styles for the adult screens.
enum GrownUpsPalette {
    static let paper = Color(red: 0.977, green: 0.975, blue: 0.948)
    static let ink = Color(red: 0.095, green: 0.193, blue: 0.213)
    static let muted = Color(red: 0.316, green: 0.387, blue: 0.418)
    static let teal = Color(red: 0.015, green: 0.39, blue: 0.38)
    static let mint = Color(red: 0.853, green: 0.949, blue: 0.911)
    static let line = ink.opacity(0.12)
    static let field = Color(red: 0.961, green: 0.971, blue: 0.967)
    static let purple = Color(red: 0.36, green: 0.27, blue: 0.66)
    static let blue = Color(red: 0.15, green: 0.36, blue: 0.68)
    static let copper = Color(red: 0.59, green: 0.33, blue: 0.06)
    static let danger = Color(red: 0.66, green: 0.16, blue: 0.15)
}

struct FamilySettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(.headline, design: .rounded).bold())
                    .foregroundStyle(GrownUpsPalette.ink)
                    .padding(.leading, 5)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .strokeBorder(GrownUpsPalette.line, lineWidth: 0.75).allowsHitTesting(false))
                .shadow(color: GrownUpsPalette.ink.opacity(0.035), radius: 4, y: 2)
        }
    }
}

struct FamilySettingsRow: View {
    let title: String
    let symbol: String
    var tint: Color = GrownUpsPalette.teal
    var subtitle: String?
    var value: String?
    var locked = false
    var accessory: String? = "chevron.right"
    var destructive = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(destructive ? GrownUpsPalette.danger : GrownUpsPalette.ink)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                }
                if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if locked {
                            Image(systemName: "lock.fill").font(.caption).accessibilityLabel("Assigned by the speech therapist")
                        }
                        Text(value)
                    }
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(tint)
                }
            }
            Spacer(minLength: 0)
            if let accessory {
                Image(systemName: accessory)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(GrownUpsPalette.muted)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10)
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct FamilySettingsPress: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? GrownUpsPalette.mint : Color.clear)
            .opacity(enabled ? (configuration.isPressed ? 0.77 : 1) : 0.53)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct FamilySettingsButton: ButtonStyle {
    var secondary = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.system(.body, design: .rounded).bold())
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 15).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
        return Group {
            if secondary {
                label
                    .foregroundStyle(enabled ? GrownUpsPalette.teal : GrownUpsPalette.muted)
                    .background(enabled ? GrownUpsPalette.mint : GrownUpsPalette.ink.opacity(0.09),
                                in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            } else {
                label.modifier(EchoAction())
            }
        }
        .opacity(configuration.isPressed ? 0.82 : 1)
        .scaleEffect(!reduceMotion && configuration.isPressed ? 0.98 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
    }
}

extension View {
    func familySettingsContent() -> some View {
        padding(.vertical, 16).padding(.horizontal, 16)
            .frame(maxWidth: 570, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
    }

    func familySettingsField(focused: Bool, invalid: Bool = false) -> some View {
        padding(.horizontal, 13).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(GrownUpsPalette.field, in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(invalid ? GrownUpsPalette.danger : focused ? GrownUpsPalette.teal : GrownUpsPalette.line,
                                  lineWidth: focused || invalid ? 2 : 1)
                    .allowsHitTesting(false)
            }
    }
}
