#if DEBUG || SONA_STUDIO
import SwiftUI

/// The enclosing World turn handles speech, navigation, and persistence.
/// Each game owns exactly one local challenge.
@MainActor struct StudioGardenBoard: View {
    let activity: StudioActivity
    let level: StudioLevel
    let index: Int
    let simple: Bool
    let paints: [String:Int]
    let onReady: (Bool) -> Void

    var body: some View {
        let theme = GardenTheme(activity: activity, level: level, index: index,
                                simple: simple, paints: paints)
        Group {
            switch level.engine {
            case "cook": GardenKitchenBoard(theme: theme, onReady: onReady)
            case "farm": GardenOrchardBoard(theme: theme, onReady: onReady)
            case "pet": GardenSalonBoard(theme: theme, onReady: onReady)
            case "fish": GardenLagoonBoard(theme: theme, onReady: onReady)
            case "bake": GardenPastryBoard(theme: theme, onReady: onReady)
            default: EmptyView()
            }
        }
        .id("\(activity.id)-\(index)-\(level.seed)")
        .buttonStyle(.plain)
        .frame(maxWidth: 500)
    }
}

struct GardenTheme {
    let activity: StudioActivity
    let level: StudioLevel
    let index: Int
    let simple: Bool
    let paints: [String:Int]

    var scene: StudioScene { level.scene }
    var step: StudioStep { activity.steps[index] }
    var palette: [String] { activity.worldDesign.colors }
    var primary: Color { StudioArt.color(palette, 0) }
    var accent: Color { StudioArt.color(palette, 1) }
    var light: Color { StudioArt.color(palette, 4) }
    var ink: Color { StudioArt.color(palette, 6) }
    var plan: GardenPlan {
        // The selected interest and original scene key carry through remixes.
        let signature = step.item.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        return GardenPlan(goal: level.goal, variant: level.variant,
                          seed: level.seed &+ scene.key &* 37 &+ signature,
                          layout: scene.layout, obstacle: level.obstacle,
                          difficulty: activity.worldDesign.difficulty, simple: simple,
                          interests: activity.interests, hero: activity.worldDesign.hero)
    }
    var reward: String {
        ["gem":"💎", "egg":"🥚", "badge":"🏅", "seed":"🌱", "shell":"🐚"][level.reward] ?? "⭐️"
    }

    @MainActor func picture(_ id: String? = nil) -> some View {
        StudioVehicle(picture: id ?? scene.motif, paints: paints, palette: palette, filled: true)
            .accessibilityHidden(true)
    }

    @MainActor func buddy(_ pose: String? = nil) -> some View {
        let buddy = activity.buddy
        let requested = pose ?? scene.pose
        let available = buddy == "fox" && requested != "cheer" ? "rest" : requested
        return GardenArt("buddy-\(buddy)-\(available)")
    }
}

struct GardenArt: View {
    let name: String
    var fill: Bool
    init(_ name: String, fill: Bool = false) {
        self.name = name
        self.fill = fill
    }
    var body: some View {
        NativeSetupArtworkImage(path: "/assets/crafted/" + name + ".webp",
                                contentMode: fill ? .fill : .fit)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct GardenHeading: View {
    let theme: GardenTheme
    let title: String
    let instruction: String
    let current: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(theme.ink)
                Text(instruction).font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(SonaPalette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                Circle().fill(.white)
                Circle().stroke(theme.ink.opacity(0.13), lineWidth: 4)
                Circle().trim(from: 0, to: CGFloat(current)/CGFloat(total))
                    .stroke(SonaPalette.teal, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if current == total {
                    Text(theme.reward).font(.system(size: 25)).transition(.scale)
                } else {
                    theme.picture().frame(width: 40, height: 30)
                }
            }
            .frame(width: 44, height: 44)
            .animation(reduced ? nil : .easeInOut(duration: 0.25), value: current)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(current == total ? "You earned a \(theme.level.reward)" : "\(current) of \(total)")
    }
}

/// The scene fills a known play area and clips independently of the gesture
/// layer. A moving ingredient, for example, can fly in from outside the board.
struct GardenBackdrop: View {
    let theme: GardenTheme
    let artwork: String
    let size: CGSize

    private var sky: Color {
        switch theme.scene.weather {
        case "sunset": return .orange.opacity(0.22)
        case "stars": return .indigo.opacity(0.36)
        case "rain": return .blue.opacity(0.15)
        case "snow", "mist": return .white.opacity(0.25)
        default: return .clear
        }
    }

    var body: some View {
        ZStack {
            GardenArt(artwork, fill: true).frame(width: size.width, height: size.height)
            LinearGradient(colors: [sky, .clear], startPoint: .top, endPoint: .bottom)
            if ["rain", "snow", "stars"].contains(theme.scene.weather) {
                Canvas { context, size in
                    let seed = theme.scene.key
                    for i in 0..<20 {
                        let x = size.width * CGFloat((seed + i * 73) % 101) / 100
                        let y = size.height * CGFloat((seed + i * 37) % 59) / 100
                        let radius: CGFloat = i.isMultiple(of: 2) ? 1.8 : 2.7
                        if theme.scene.weather == "rain" {
                            var drop = Path()
                            drop.move(to: CGPoint(x: x, y: y))
                            drop.addLine(to: CGPoint(x: x - 3, y: y + 8))
                            context.stroke(drop, with: .color(.white.opacity(0.45)), lineWidth: 2)
                        } else {
                            let dot = CGRect(x: x, y: y, width: radius*2, height: radius*2)
                            context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.76)))
                        }
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View {
    func gardenFrame() -> some View {
        let border = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return self.clipShape(border)
            .overlay(border.strokeBorder(.white, lineWidth: 3).allowsHitTesting(false))
            .shadow(color: Color.black.opacity(0.13), radius: 4, y: 3)
    }

    func gardenAction(_ label: String, perform action: @escaping () -> Void) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }
}

/// One control for finger-drag, touch-up nearby (tap), and VoiceOver. Canceled
/// touches reset via GestureState and never commit a partial drop.
struct GardenChoice<Content: View>: View {
    let label: String
    let side: CGFloat
    let space: Namespace.ID
    let destination: CGRect
    var highlighted = false
    var action: () -> Void
    @ViewBuilder var content: () -> Content
    @GestureState private var offset: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var moving: Bool { hypot(offset.width, offset.height) > 6 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.30, style: .continuous)
        ZStack {
            shape.fill(highlighted ? SonaPalette.yellow : Color.white)
                .shadow(color: .black.opacity(0.13), radius: 0.5, y: 3)
                .overlay(shape.strokeBorder(highlighted ? SonaPalette.teal : .black.opacity(0.09),
                                            lineWidth: highlighted ? 2.5 : 1.5))
            content().padding(4)
                .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
                .scaleEffect(moving && !reduced ? 1.25 : 1)
                .offset(offset)
                .allowsHitTesting(false)
        }
        .frame(width: side, height: side)
        .zIndex(moving ? 10 : 0)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
            .updating($offset) { value, state, _ in state = value.translation }
            .onEnded { value in
                if GardenTouch.dropped(from: value.startLocation, to: value.location, inside: destination) {
                    action()
                }
            })
        .gardenAction(label, perform: action)
    }
}

struct GardenButton: View {
    let text: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(text, systemImage: icon)
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .foregroundStyle(SonaPalette.ink)
                .padding(.horizontal, 20)
                .frame(minWidth: 158, minHeight: 48)
                .background(SonaPalette.yellow, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 2))
                .compositingGroup()
                .shadow(color: Color.orange.opacity(0.7), radius: 0, y: 3)
        }
    }
}
#endif
