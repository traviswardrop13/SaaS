#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct GardenSalonBoard: View {
    private struct Stroke {
        let tool: GardenSalon.Tool
        var point: CGPoint
    }
    let theme: GardenTheme
    let onReady: (Bool) -> Void
    @State private var game: GardenSalon
    @State private var hint = false
    @GestureState private var stroke: Stroke?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var studio

    init(theme: GardenTheme, game: GardenSalon? = nil, onReady: @escaping (Bool) -> Void) {
        self.theme = theme
        self.onReady = onReady
        _game = State(initialValue: game ?? GardenSalon(theme.plan))
    }

    private var buddyName: String { game.client == .buddy ? theme.activity.buddy : "pet" }

    private var title: String {
        if game.finished { return "Looking good!" }
        if game.fed { return "Pick a new look" }
        switch game.tool {
        case .sponge: return "Bubble bath"
        case .rinse: return "Rinse the bubbles"
        case .comb: return "Brush out the leaves"
        case nil: return "Snack time!"
        }
    }
    private var instruction: String {
        if game.finished { return "Your friend is ready to play." }
        if game.fed { return "Drag or tap a favorite accessory." }
        switch game.tool {
        case .sponge: return "Rub or tap each muddy spot."
        case .rinse: return "Swipe or tap to pop the bubbles."
        case .comb: return "Swipe or tap each little leaf."
        case nil:
            let fruit = game.snack.rawValue
            return hint ? "Your friend wants the \(fruit)." : "Tap the \(fruit) or drag it to your friend."
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            GardenHeading(theme: theme, title: title, instruction: instruction,
                          current: game.progress, total: game.total)
            GeometryReader { box in
                let size = CGSize(width: box.size.width, height: 248)
                let side: CGFloat = 197
                let face = CGRect(x: (size.width - side)/2, y: 38, width: side, height: side)
                let centers = game.spots(in: face, buddy: buddyName)
                VStack(spacing: 9) {
                    field(size, face: face, centers: centers)
                    options(destination: face.insetBy(dx: -14, dy: -28))
                        .frame(width: size.width, height: 64)
                }
                .coordinateSpace(name: studio)
                .overlay {
                    if game.tool != nil {
                        Color.clear.contentShape(Rectangle())
                            .gesture(wash(centers))
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(height: 321)
        }
        .onChange(of: game.finished) { if $0 { onReady(true) } }
    }

    private func field(_ size: CGSize, face: CGRect, centers: [CGPoint]) -> some View {
        let backdrop = game.plan.variant == 0 ? "game/puppy-bg" : "game/monster-salon-v1"
        let flip = theme.scene.layout.isMultiple(of: 2)
        return ZStack {
            GardenBackdrop(theme: theme, artwork: backdrop, size: size)
            RadialGradient(colors: [.white.opacity(0.64), theme.light.opacity(0.08)],
                           center: .center, startRadius: 18, endRadius: 190)
            Ellipse().fill(.black.opacity(0.21)).blur(radius: 5)
                .frame(width: 130, height: 18).position(x: size.width/2, y: 227)
            client
                .frame(width: face.width, height: face.height)
                .rotationEffect(.degrees(reduced || game.finished || game.clean.isEmpty ? 0 :
                                         game.clean.count.isMultiple(of: 2) ? 2 : -2))
                .position(x: face.midX, y: face.midY)
            if let tool = game.tool {
                ForEach(centers.indices, id: \.self) { i in
                    if !game.clean.contains(i) {
                        GardenPatch(tool: tool, index: i)
                            .frame(width: 51, height: 51)
                            .contentShape(Circle())
                            .gardenAction("\(tool.action) spot \(i+1)") { clean(i, with: tool) }
                            .position(centers[i])
                            .transition(reduced ? .opacity : .scale.combined(with: .opacity))
                    } else if tool == .sponge {
                        GardenPatch(tool: .rinse, index: i)
                            .frame(width: 39, height: 39)
                            .opacity(0.78).position(centers[i]).accessibilityHidden(true)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                            .shadow(color: .orange.opacity(0.9), radius: 2)
                            .position(centers[i]).accessibilityHidden(true)
                    }
                }
                if let stroke {
                    GardenArt(stroke.tool.art).frame(width: 69, height: 68)
                        .rotationEffect(.degrees(reduced ? 0 : 14 * sin(stroke.point.x * 0.09)))
                        .position(x: stroke.point.x + 12, y: stroke.point.y - 16)
                }
            }
            if let hat = game.hat { accessory(hat, face: face) }
            if game.fed {
                ForEach(0..<3, id: \.self) { i in
                    let x = size.width * [0.15, 0.84, 0.89][i]
                    let y = [0.35, 0.28, 0.55][i] * size.height
                    Image(systemName: "heart.fill").font(.system(size: i == 1 ? 31 : 20))
                        .foregroundStyle(i == 2 ? theme.primary : .pink)
                        .shadow(color: .white, radius: 2)
                        .rotationEffect(.degrees(i == 0 ? -20 : 20))
                        .position(x: x, y: y)
                        .transition(reduced ? .opacity : .scale)
                        .accessibilityHidden(true)
                }
            } else if game.tool == nil {
                GardenArt(game.snack.art).frame(width: 49, height: 49).padding(9)
                    .background(.white, in: Circle())
                    .shadow(color: .black.opacity(0.17), radius: 4, y: 2)
                    .position(x: flip ? size.width - 47 : 47, y: 51)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gardenFrame()
    }

    @ViewBuilder private var client: some View {
        switch game.client {
        case .puppy: GardenArt("game/puppy-body-clean-v1")
        case .bear: GardenArt("game/bo-bear")
        case .monster: GardenArt("game/monster-base-v1")
        case .buddy: theme.buddy(game.finished ? "cheer" : "rest")
        }
    }

    private func accessory(_ hat: GardenSalon.Hat, face: CGRect) -> some View {
        let buddy = buddyName
        let hairline: CGFloat = buddy == "bunny" ? 0.30 :
            ["bee", "cat", "dino", "dragon", "unicorn", "fox"].contains(buddy) ? 0.16 : 0.09
        let clip = hat == .bow || hat == .starclip
        let size: CGFloat = clip ? 51 : hat == .sunhat ? 105 : 78
        let offset: CGFloat = clip ? 14 : -12
        return GardenArt("hat-" + hat.rawValue)
            .frame(width: size, height: min(71, size))
            .rotationEffect(.degrees(clip ? 26 : -7))
            .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
            .position(x: face.midX + (clip ? 38 : 0), y: face.minY + face.height * hairline + offset)
            .transition(reduced ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    @ViewBuilder private func options(destination: CGRect) -> some View {
        if let tool = game.tool {
            HStack(spacing: 10) {
                GardenArt(tool.art).frame(width: 66, height: 59)
                ForEach(game.points.indices, id: \.self) { i in
                    Image(systemName: i < game.clean.count ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(i < game.clean.count ? SonaPalette.teal : theme.ink.opacity(0.32))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(game.clean.count) of \(game.points.count) spots clean")
        } else if !game.fed {
            HStack(spacing: 10) {
                ForEach(game.choices, id: \.self) { item in
                    GardenChoice(label: "Feed \(item.rawValue)", side: 60, space: studio, destination: destination,
                                 highlighted: hint && game.snack == item, action: {
                        withAnimation(reduced ? nil : .spring(response: 0.36)) { hint = !game.feed(item) }
                    }) { GardenArt(item.art) }
                }
            }
        } else if !game.finished {
            HStack(spacing: 13) {
                ForEach(game.hats, id: \.self) { hat in
                    GardenChoice(label: "Wear \(hat.rawValue)", side: 62, space: studio, destination: destination,
                                 action: {
                        withAnimation(reduced ? nil : .spring(response: 0.44, dampingFraction: 0.69)) {
                            _ = game.dress(hat)
                        }
                    }) { GardenArt("hat-" + hat.rawValue) }
                }
            }
        } else {
            HStack(spacing: 10) {
                Text(theme.step.item).font(.system(size: 28))
                theme.picture().frame(width: 74, height: 54)
                Text(theme.reward).font(.system(size: 28))
            }
            .accessibilityHidden(true)
        }
    }

    private func wash(_ centers: [CGPoint]) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($stroke) { value, state, _ in
                guard let tool = game.tool else { return }
                if state == nil { state = Stroke(tool: tool, point: value.location) }
                guard tool == state?.tool else { return }
                state?.point = value.location
                if let i = GardenTouch.nearest(value.location, in: centers, radius: 31) {
                    clean(i, with: tool)
                }
            }
    }

    private func clean(_ i: Int, with tool: GardenSalon.Tool) {
        if game.clean.contains(i) { return }
        withAnimation(reduced ? nil : .spring(response: 0.34, dampingFraction: 0.72)) {
            _ = game.clean(i, with: tool)
        }
    }
}

private extension GardenSalon.Tool {
    var art: String {
        switch self {
        case .sponge: return "game/puppy-sponge"
        case .rinse: return "game/monster-shower-v1"
        case .comb: return "game/monster-comb-v1"
        }
    }
    var action: String {
        switch self {
        case .sponge: return "Scrub"
        case .rinse: return "Rinse"
        case .comb: return "Brush"
        }
    }
}

private struct GardenPatch: View {
    let tool: GardenSalon.Tool
    let index: Int
    var body: some View {
        GeometryReader { box in
            let side = box.size.width
            ZStack {
                switch tool {
                case .sponge:
                    ZStack {
                        ForEach(0..<8, id: \.self) { i in
                            let angle = Double(i) * .pi / 4
                            let diameter = (i.isMultiple(of: 3) ? 0.36 : 0.26) * side
                            Circle().fill(Color(red: 0.38, green: 0.20, blue: 0.09))
                                .frame(width: diameter, height: diameter)
                                .offset(x: cos(angle) * side * 0.25, y: sin(angle) * side * 0.24)
                        }
                        Circle().fill(LinearGradient(colors: [.brown, Color(red: 0.38, green: 0.20, blue: 0.09)],
                                                       startPoint: .topLeading, endPoint: .bottom))
                            .frame(width: side * 0.62)
                        Capsule().fill(.white.opacity(0.50)).frame(width: side * 0.24, height: 4)
                            .rotationEffect(.degrees(-35)).offset(x: -6, y: -7)
                    }
                    .rotationEffect(.degrees(Double(index) * 17))
                    .shadow(color: .white.opacity(0.92), radius: 1.2)
                case .rinse:
                    Circle().fill(.cyan.opacity(0.32))
                    GardenArt("game/bubble")
                    Circle().fill(.white.opacity(0.90)).frame(width: side * 0.18).offset(x: -7, y: -8)
                    GardenArt("game/bubble").frame(width: side * 0.38).offset(x: side * 0.34, y: side * 0.33)
                case .comb:
                    Image(systemName: "leaf.fill").font(.system(size: side * 0.75))
                        .foregroundStyle(LinearGradient(colors: [.yellow, .green, SonaPalette.teal],
                                                       startPoint: .top, endPoint: .bottom))
                        .rotationEffect(.degrees(index.isMultiple(of: 2) ? 24 : -53))
                        .shadow(color: .white, radius: 1.5)
                }
            }
            .frame(width: side, height: side)
        }
    }
}
#endif
