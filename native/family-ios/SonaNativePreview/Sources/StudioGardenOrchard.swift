#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct GardenOrchardBoard: View {
    private struct Stroke {
        let tool: GardenOrchard.Tool
        let startingBed: Int?
        var location: CGPoint
    }

    let theme: GardenTheme
    let onReady: (Bool) -> Void
    @State private var game: GardenOrchard
    @State private var hint = false
    @Namespace private var harvest
    @GestureState private var stroke: Stroke?
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(theme: GardenTheme, game: GardenOrchard? = nil, onReady: @escaping (Bool) -> Void) {
        self.theme = theme
        self.onReady = onReady
        _game = State(initialValue: game ?? GardenOrchard(theme.plan))
    }

    private var title: String {
        if game.finished { return "A basket full of treats!" }
        switch game.tool {
        case .clear: return "Make room to grow"
        case .sow: return ["Grow an orchard", "Grow tropical fruit", "Grow a garden"][game.garden]
        case .water: return "Time for a drink!"
        case .pick: return "Harvest time!"
        }
    }

    private var instruction: String {
        switch game.tool {
        case .clear: return "Tap the rocks to clear the soil."
        case .sow: return "Tap the soil or swipe to plant seeds."
        case .water: return "Tap or swipe over each sprout."
        case .pick:
            if let bed = game.request {
                if game.ordered {
                    let name = game.crops[bed].rawValue
                    return hint ? "Find the \(name) in the garden." : "Tap or drag the \(name) to the basket."
                }
                return "Tap or drag the fruit to the basket."
            }
            return "You grew and picked every crop."
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            GardenHeading(theme: theme, title: title, instruction: instruction,
                          current: game.progress, total: game.crops.count * 3 + game.stoneCount)
            GeometryReader { box in
                let size = box.size
                let plots = GardenPlots(count: game.crops.count, layout: game.plan.layout, size: size)
                ZStack {
                    scenery(size)
                    ForEach(game.crops.indices, id: \.self) { i in
                        let active = stroke?.tool == .pick && stroke?.startingBed == i
                        plot(i, width: plots.width)
                            .opacity(active ? 0.52 : 1)
                            .gardenAction(label(i)) { tend(i, game.tool) }
                            .accessibilityHidden(!needsAttention(i))
                            .position(plots.centers[i])
                    }
                    if let stroke, !game.finished {
                        toolIcon(stroke.tool, bed: stroke.startingBed, stroke: true)
                            .frame(width: 68, height: 68)
                            .position(x: stroke.location.x, y: stroke.location.y - 16)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .frame(width: size.width, height: size.height)
                .overlay(touchSurface(plots).accessibilityHidden(true))
                .gardenFrame()
            }
            .frame(height: 310)
        }
        .onChange(of: game.finished) { if $0 { onReady(true) } }
    }

    private func scenery(_ size: CGSize) -> some View {
        let backdrop = ["customize-forest-v2", "customize-jungle-v2", "game/flower-bg"][game.garden]
        return ZStack {
            GardenBackdrop(theme: theme, artwork: backdrop, size: size)
            LinearGradient(colors: [.clear, .green.opacity(0.19), .black.opacity(0.22)],
                           startPoint: .top, endPoint: .bottom)
            GardenBenches(double: game.crops.count > 3)
            HStack(spacing: 4) {
                theme.buddy(game.finished ? "cheer" : nil)
                    .frame(width: min(79, size.width * 0.22), height: 82)
                if !game.finished {
                    toolIcon(game.tool, bed: game.ordered ? game.request : nil, stroke: false)
                        .frame(width: 58, height: 50)
                        .padding(5).background(SonaPalette.paper, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white, lineWidth: 2))
                        .shadow(color: .black.opacity(0.17), radius: 4, y: 3)
                }
                Spacer(minLength: 0)
                basket
            }
            .padding(.horizontal, 14)
            .frame(height: 84)
            .position(x: size.width/2, y: 54)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    @ViewBuilder private func toolIcon(_ tool: GardenOrchard.Tool, bed: Int?, stroke: Bool) -> some View {
        switch tool {
        case .clear:
            rock
        case .sow:
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .fill(LinearGradient(colors: [theme.light, theme.accent], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white, lineWidth: 2))
                GardenArt("game/flower-sprout").padding(4)
            }.aspectRatio(0.81, contentMode: .fit).rotationEffect(.degrees(stroke ? -40 : 12))
        case .water:
            GardenArt(stroke ? "game/flower-can" : "game/flower-can-dry-v1")
        case .pick:
            if let bed { GardenArt(game.crops[bed].art) }
            else { GardenArt("game/bubbles-basket") }
        }
    }

    private var rock: some View {
        GardenArt("game/space-rock-v1")
            .shadow(color: .black.opacity(0.30), radius: 3, y: 3)
    }

    private var basket: some View {
        ZStack {
            ForEach(game.collected.indices, id: \.self) { i in
                GardenArt(game.collected[i].art).frame(width: 36, height: 36)
                    .matchedGeometryEffect(id: game.collected[i], in: harvest)
                    .offset(x: CGFloat(i % 3 - 1) * 24 + (i > 2 ? 12 : 0), y: i > 2 ? -20 : -7)
            }
            GardenArt("game/bubbles-basket").frame(width: 106, height: 55).offset(y: 15)
            if game.collected.isEmpty {
                Text(theme.step.item).font(.system(size: 17))
                    .padding(5).background(.white.opacity(0.89), in: Circle()).offset(y: 16)
            }
        }
        .frame(width: 110, height: 80)
        .shadow(color: .black.opacity(0.23), radius: 4, y: 3)
        .scaleEffect(game.finished && !reduced ? 1.1 : 1)
    }

    private func plot(_ i: Int, width: CGFloat) -> some View {
        let bed = game.beds[i]
        let highlight = game.ordered && game.request == i && hint
        return ZStack {
            Ellipse().fill(.black.opacity(0.20)).blur(radius: 3).frame(width: width, height: 32)
                .offset(y: 31)
            Ellipse().fill(LinearGradient(colors: [.brown, Color(red: 0.37, green: 0.14, blue: 0.07)],
                                           startPoint: .top, endPoint: .bottom))
                .frame(width: width, height: 44).offset(y: 23)
            GardenArt("game/dino-soil", fill: true)
                .frame(width: width, height: 44)
                .overlay(Color.brown.opacity(0.31))
                .clipShape(Ellipse())
                .overlay(Ellipse().strokeBorder(Color(red: 0.87, green: 0.5, blue: 0.22), lineWidth: 5))
                .overlay(Ellipse().strokeBorder(highlight ? SonaPalette.yellow : .white.opacity(0.39), lineWidth: 2))
                .frame(width: width, height: 44).offset(y: 15)
            crop(i, bed: bed, width: width)
                .transition(reduced ? .opacity : .scale(scale: 0.15, anchor: .bottom).combined(with: .opacity))
                .id(bed)
        }
        .frame(width: width, height: 92)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func crop(_ i: Int, bed: GardenOrchard.Bed, width: CGFloat) -> some View {
        switch bed {
        case .soil:
            Ellipse().fill(.black.opacity(0.32)).frame(width: width * 0.52, height: 23).offset(y: 15)
            if game.rocks.contains(i) {
                rock.frame(width: 61, height: 60).offset(y: -1)
            } else if game.tool != .clear {
                Image(systemName: "plus").font(.system(size: 20, weight: .black))
                    .foregroundStyle(SonaPalette.yellow).offset(y: 14)
            }
        case .sprout:
            GardenArt("game/flower-sprout")
                .frame(width: width * 0.72, height: 57)
                .offset(y: -3)
            Image(systemName: "drop.fill").font(.system(size: 15))
                .foregroundStyle(.blue).padding(5).background(.white, in: Circle())
                .offset(x: width * 0.30, y: -28)
                .opacity(game.tool == .water ? 1 : 0)
        case .ripe:
            GardenArt("game/flower-sprout").frame(width: width * 0.82, height: 57).offset(y: -5)
            GardenArt(game.crops[i].art).frame(width: width * 0.73, height: 69)
                .matchedGeometryEffect(id: game.crops[i], in: harvest)
                .shadow(color: .black.opacity(0.26), radius: 3, y: 3)
                .rotationEffect(.degrees(game.crops[i] == .carrot ? -55 : 0))
                .offset(y: -11)
        case .picked:
            Image(systemName: "checkmark").font(.system(size: 22, weight: .black))
                .foregroundStyle(SonaPalette.yellow).offset(y: 16)
        }
    }

    private func label(_ bed: Int) -> String {
        switch game.tool {
        case .clear: return "Remove rock from patch \(bed+1)"
        case .sow: return "Plant seed in patch \(bed+1)"
        case .water: return "Water sprout \(bed+1)"
        case .pick: return "Pick \(game.crops[bed].rawValue)"
        }
    }

    private func needsAttention(_ bed: Int) -> Bool {
        switch (game.tool, game.beds[bed]) {
        case (.clear, .soil): return game.rocks.contains(bed)
        case (.sow, .soil), (.water, .sprout), (.pick, .ripe): return true
        default: return false
        }
    }

    @ViewBuilder private func touchSurface(_ plots: GardenPlots) -> some View {
        // Harvest is a separate gesture so releasing the last watering stroke
        // cannot accidentally pick a fruit. Canceled drags stay on the plant.
        if game.tool == .pick && !game.finished {
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($stroke) { value, state, _ in
                        guard let i = plots.bed(at: value.startLocation), needsAttention(i) else { return }
                        state = Stroke(tool: .pick, startingBed: i, location: value.location)
                    }
                    .onEnded { value in
                        if let i = plots.harvest(from: value.startLocation, to: value.location) {
                            tend(i, .pick)
                        }
                    })
        } else if !game.finished {
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($stroke) { value, state, _ in
                        if state == nil {
                            state = Stroke(tool: game.tool, startingBed: nil, location: value.location)
                        }
                        state?.location = value.location
                        if let tool = state?.tool, let i = plots.bed(at: value.location) {
                            tend(i, tool)
                        }
                    })
        }
    }

    private func tend(_ bed: Int, _ tool: GardenOrchard.Tool) {
        guard game.tool == tool && needsAttention(bed) else { return }
        withAnimation(reduced ? nil : .spring(response: 0.42, dampingFraction: 0.67)) {
            hint = !game.touch(bed, with: tool)
        }
    }
}
/// A raised bench grounds each row of planters against the outdoor scenery.
private struct GardenBenches: View {
    let double: Bool

    var body: some View {
        Canvas { context, size in
            let sills = double ? [89, 176, 277] : [89, 243]
            for (i, y) in sills.enumerated() {
                let y = CGFloat(y)
                let thickness: CGFloat = i == 0 ? 8 : 15
                let depth: CGFloat = i == 0 ? 6 : !double ? 59 : 19
                let inset: CGFloat = double && i == 1 ? 12 : -1
                let span = size.width - 2*inset
                let front = CGRect(x: inset, y: y, width: span, height: thickness)
                let surface = CGRect(x: inset, y: y-depth, width: span, height: depth + 1)
                let edge = Color(red: 0.50, green: 0.24, blue: 0.10)
                let wood = Color(red: 0.90, green: 0.58, blue: 0.26)
                let top = Path(roundedRect: surface, cornerRadius: 3)
                context.fill(top, with: .linearGradient(Gradient(colors: [wood, SonaPalette.yellow]),
                                                        startPoint: CGPoint(x: 0, y: y-depth),
                                                        endPoint: CGPoint(x: 0, y: y)))
                let plank = Path(roundedRect: front, cornerRadius: 2)
                context.fill(plank, with: .linearGradient(Gradient(colors: [wood, edge]),
                                                         startPoint: CGPoint(x: 0, y: y),
                                                         endPoint: CGPoint(x: 0, y: y+thickness)))
                for x in [inset+6, size.width-inset-10] {
                    let nail = CGRect(x: x, y: y + thickness/2 - 2, width: 4, height: 4)
                    context.fill(Path(ellipseIn: nail), with: .color(edge))
                }
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 4, y: 4)
    }
}
#endif
