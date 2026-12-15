#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct GardenKitchenBoard: View {
    let theme: GardenTheme
    let onReady: (Bool) -> Void
    @State private var game: GardenKitchen
    @State private var missed = false
    @GestureState private var lastAngle: Double?
    @GestureState private var ovenDrag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var table
    @Namespace private var flight

    init(theme: GardenTheme, game: GardenKitchen? = nil, onReady: @escaping (Bool) -> Void) {
        self.theme = theme
        self.onReady = onReady
        _game = State(initialValue: game ?? GardenKitchen(theme.plan))
    }

    private var instruction: String {
        switch game.phase {
        case .collect:
            let next = game.next?.rawValue ?? ""
            if missed { return "Look for the \(next) on the tray." }
            if game.style == .pizza { return "Tap or drag the \(next) onto the pizza." }
            return "Tap or drag the \(next) into the bowl."
        case .mix: return game.style == .pizza ? "Swirl the sauce or tap Spread." : "Draw circles in the bowl or tap Stir."
        case .bake: return "Drag your pizza to the oven or tap Bake."
        case .serve: return "Time to share your treat!"
        case .done: return "You made \(game.dish) for your friend!"
        }
    }

    private var title: String {
        switch game.phase {
        case .collect: return "Make \(game.dish)"
        case .mix: return game.style == .pizza ? "Spread the pizza sauce" : "Stir it up!"
        case .bake: return "Into the oven!"
        case .serve: return game.style == .pizza ? "Freshly baked!" : "All mixed!"
        case .done: return "Yum!"
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            GardenHeading(theme: theme, title: title, instruction: instruction,
                          current: game.progress, total: game.total)
            GeometryReader { box in
                let size = CGSize(width: box.size.width, height: 244)
                let diameter = min(177, size.width * 0.55)
                let center = CGPoint(x: size.width * 0.39, y: 149)
                let bowl = CGRect(x: center.x - diameter/2, y: center.y - diameter/2,
                                  width: diameter, height: diameter)
                VStack(spacing: 10) {
                    ZStack {
                        GardenBackdrop(theme: theme, artwork: "game/pizza-kitchen-v1", size: size)
                        Color.brown.opacity(0.10)
                        ticket.position(x: size.width/2, y: 34)
                        if game.phase == .bake {
                            GardenArt("game/pizza-oven-v1")
                                .frame(width: size.width * 0.32, height: 125)
                                .shadow(color: .black.opacity(0.26), radius: 5, y: 4)
                                .position(x: size.width * 0.82, y: 151)
                        } else {
                            customer(size)
                        }
                        bowlView(diameter)
                            .scaleEffect(ovenDrag == .zero || reduced ? 1 : 0.70)
                            .offset(ovenDrag)
                            .position(center)
                    }
                    .frame(width: size.width, height: size.height)
                    .overlay {
                        if game.phase == .bake {
                            Color.clear.contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance: 4)
                                    .updating($ovenDrag) { value, offset, _ in
                                        if bowl.contains(value.startLocation) { offset = value.translation }
                                    }
                                    .onEnded { value in
                                        let oven = CGRect(x: size.width * 0.63, y: 72,
                                                          width: size.width * 0.37, height: 165)
                                        if bowl.contains(value.startLocation) && oven.contains(value.location) {
                                            bake()
                                        }
                                    })
                                .accessibilityHidden(true)
                        }
                    }
                    .gardenFrame()
                    controls(width: size.width, destination: bowl.insetBy(dx: -15, dy: -15))
                        .frame(width: size.width, height: 64)
                }
                .coordinateSpace(name: table)
            }
            .frame(height: 318)
        }
        .onChange(of: game.finished) { if $0 { onReady(true) } }
    }

    private var ticket: some View {
        HStack(spacing: 4) {
            ForEach(game.order.indices, id: \.self) { i in
                ZStack {
                    let selected = i == game.added && game.phase == .collect
                    Circle().fill(selected ? SonaPalette.yellow : .white.opacity(0.65))
                        .overlay(Circle().strokeBorder(selected ? theme.ink : .clear, lineWidth: 2.5))
                    if game.plan.obstacle == "fog" && i > game.added {
                        Image(systemName: "cloud.fill").foregroundStyle(theme.ink.opacity(0.42))
                    } else {
                        GardenArt(game.order[i].art).padding(4).opacity(i < game.added ? 0.30 : 1)
                    }
                    if i < game.added {
                        Image(systemName: "checkmark").font(.system(size: 20, weight: .black))
                            .foregroundStyle(SonaPalette.teal)
                    }
                }
                .frame(width: 36, height: 36)
                if i + 1 < game.order.count {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .black))
                        .foregroundStyle(theme.ink.opacity(0.42))
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(SonaPalette.paper, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 4, y: 3)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recipe. " + game.order.map(\.rawValue).joined(separator: ", "))
    }

    private func customer(_ size: CGSize) -> some View {
        let width = min(116, size.width * 0.29)
        return ZStack {
            Ellipse().fill(.black.opacity(0.17))
                .frame(width: width * 0.90, height: 13)
                .blur(radius: 3).offset(y: width * 0.52)
            theme.buddy(game.finished ? "cheer" : nil)
                .frame(width: width, height: width * 1.16)
                .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
                .rotationEffect(.degrees(reduced || game.finished ? 0 : game.added.isMultiple(of: 2) ? -3 : 4))
            if game.finished {
                Image(systemName: "heart.fill").font(.system(size: 26)).foregroundStyle(.pink)
                    .shadow(color: .white, radius: 1).offset(y: -width * 0.73).transition(.scale)
            } else {
                Text(theme.step.item).font(.system(size: 20))
                    .frame(width: 38, height: 34)
                    .background(.white.opacity(0.95), in: Capsule())
                    .offset(y: -width * 0.62)
            }
        }
        .position(x: size.width * 0.82, y: 162)
        .accessibilityHidden(true)
    }

    private var filling: Color {
        switch game.style {
        case .pizza, .soup: return Color(red: 0.92, green: 0.27, blue: 0.06)
        case .jam: return Color(red: 0.87, green: 0.13, blue: 0.35)
        case .punch: return Color(red: 0.98, green: 0.60, blue: 0.07)
        case .sundae: return Color(red: 1, green: 0.72, blue: 0.85)
        }
    }

    private func bowlView(_ side: CGFloat) -> some View {
        ZStack {
            if game.style == .pizza {
                pizza(side)
            } else {
                GardenArt("game/cake-bowl-v1").shadow(color: .black.opacity(0.25), radius: 4, y: 5)
            }
            if game.style != .pizza && game.added > 0 {
                Circle().fill(RadialGradient(colors: [filling.opacity(0.64), filling, .brown],
                                              center: .center, startRadius: 5, endRadius: side/2))
                    .frame(width: side * 0.805)
                Circle().trim(from: 0.59, to: 0.75)
                    .stroke(.white.opacity(0.48), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: side * 0.74)
                if game.style == .sundae { scoops(side) }
                contents(side)
            } else if game.style != .pizza {
                Image(systemName: "arrow.down").font(.system(size: 35, weight: .heavy))
                    .foregroundStyle(.brown.opacity(0.58))
            }

            if game.phase == .mix {
                Circle().trim(from: 0, to: game.rotation/game.targetRotation)
                    .stroke(SonaPalette.teal, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                GardenArt(game.style == .pizza ? "game/pizza-spoon-v1" : "game/cake-spoon-v1")
                    .frame(width: side * 0.84)
                    .shadow(color: .black.opacity(0.22), radius: 3, y: 3)
                    .offset(x: side * 0.24, y: side * 0.12)
                    .rotationEffect(.radians(reduced ? 0 : game.rotation - 1.55))
            }
            if game.style != .pizza && (game.phase == .serve || game.finished) {
                GardenArt("game/star").frame(width: side * 0.30)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
                    .transition(.scale)
            }
        }
        .frame(width: side, height: side)
        .contentShape(Circle())
        .gesture(stirGesture(side), including: game.phase == .mix ? .gesture : .none)
        .accessibilityHidden(true)
    }

    private func bake() {
        withAnimation(reduced ? nil : .spring(response: 0.4)) { _ = game.bake() }
    }

    private func pizza(_ side: CGFloat) -> some View {
        let amount = game.rotation / game.targetRotation
        return ZStack {
            GardenArt("game/pizza-base-v1").shadow(color: .black.opacity(0.3), radius: 4, y: 4)
            GardenSauce().fill(RadialGradient(colors: [.orange, filling, Color(red: 0.70, green: 0.12, blue: 0.02)],
                                               center: .center, startRadius: 0, endRadius: side * 0.4))
                .aspectRatio(1, contentMode: .fit)
                .frame(width: side * (0.19 + amount * 0.61))
            if game.added > 0 {
                GardenSauce().fill(RadialGradient(colors: [SonaPalette.yellow,
                                                            game.baked ? .orange : SonaPalette.yellow.opacity(0.74)],
                                                    center: .center, startRadius: side * 0.16, endRadius: side * 0.37))
                    .aspectRatio(1, contentMode: .fit)
                    .frame(width: side * 0.74).rotationEffect(.degrees(42))
                ForEach(0..<7, id: \.self) { i in
                    GardenArt("game/pizza-cheese-v1")
                        .frame(width: side * 0.27, height: side * 0.27)
                        .offset(y: i == 0 ? 0 : side * 0.22)
                        .rotationEffect(.degrees(Double(i)*60))
                }
                ForEach(1..<game.added, id: \.self) { i in
                    ForEach(0..<3, id: \.self) { copy in
                        let a = Double(i * 30 + copy * 120) * .pi/180
                        let r = side * (i.isMultiple(of: 2) ? 0.15 : 0.29)
                        topping(game.order[i])
                            .frame(width: side * 0.17, height: side * 0.17)
                            .rotationEffect(.radians(a)).offset(x: cos(a)*r, y: sin(a)*r)
                            .shadow(color: .black.opacity(0.21), radius: 1, y: 1)
                    }
                }
            }
            if game.baked {
                Circle().fill(.orange.opacity(0.13)).frame(width: side * 0.84)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func topping(_ item: GardenFood) -> some View {
        if item == .pineapple {
            HStack(spacing: 1) {
                ForEach(0..<2, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                        .aspectRatio(0.78, contentMode: .fit).rotationEffect(.degrees(i == 0 ? 15 : -20))
                        .offset(y: i == 0 ? 5 : -4)
                }
            }
        } else {
            GardenArt(item.art)
        }
    }

    private func scoops(_ side: CGFloat) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let color = [Color.pink, .brown, .yellow][i]
                Circle().fill(RadialGradient(colors: [.white, color],
                                              center: .topLeading, startRadius: 4, endRadius: side * 0.40))
                    .frame(width: side * 0.43)
                    .offset(x: side * [0.14, -0.14, 0.0][i], y: side * [-0.09, -0.09, 0.12][i])
                    .shadow(color: .brown.opacity(0.23), radius: 2, y: 2)
            }
        }
    }

    private func contents(_ side: CGFloat) -> some View {
        ZStack {
            ForEach(0..<game.added, id: \.self) { index in
                let span = 2 * Double.pi * Double(index) / Double(game.order.count)
                let angle = span + (reduced ? 0 : game.rotation)
                GardenArt(game.order[index].art)
                    .frame(width: side * 0.26, height: side * 0.26)
                    .matchedGeometryEffect(id: game.order[index], in: flight)
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 2)
                    .rotationEffect(.radians(angle/2))
                    .offset(x: cos(angle) * side * 0.24, y: sin(angle) * side * 0.24)
                    .transition(reduced ? .opacity : .scale.combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
    }

    private func stirGesture(_ side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .updating($lastAngle) { value, previous, _ in
                let dx = value.location.x - side/2, dy = value.location.y - side/2
                let radius = hypot(dx, dy)
                guard radius > side * 0.10 && radius < side * 0.67 else {
                    previous = nil
                    return
                }
                let next = atan2(dy, dx)
                if let prior = previous { game.stir(from: prior, to: next) }
                previous = next
            }
    }

    @ViewBuilder
    private func controls(width: CGFloat, destination: CGRect) -> some View {
        switch game.phase {
        case .collect:
            let side = max(44, min(62, (width - 8 * CGFloat(game.tray.count - 1)) / CGFloat(game.tray.count)))
            HStack(spacing: 8) {
                ForEach(game.tray, id: \.self) { food in
                    let used = game.order.prefix(game.added).contains(food)
                    GardenChoice(label: "Add \(food.rawValue)", side: side, space: table, destination: destination,
                                 highlighted: (missed || game.plan.easy) && food == game.next,
                                 action: {
                        withAnimation(reduced ? nil : .spring(response: 0.32, dampingFraction: 0.74)) {
                            missed = !game.add(food)
                        }
                    }) {
                        if used { GardenArt(food.art) }
                        else { GardenArt(food.art).matchedGeometryEffect(id: food, in: flight) }
                    }
                    .opacity(used ? 0.29 : 1)
                    .disabled(used).accessibilityHidden(used)
                }
            }
        case .mix:
            GardenButton(text: game.style == .pizza ? "Spread" : "Stir", icon: "arrow.clockwise") {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.24)) {
                    _ = game.stirTap()
                }
            }
        case .bake:
            GardenButton(text: "Bake", icon: "flame.fill") { bake() }
        case .serve:
            GardenButton(text: "Serve", icon: "fork.knife") {
                withAnimation(reduced ? nil : .spring(response: 0.4)) {
                    _ = game.serve()
                }
            }
        case .done:
            theme.picture().frame(width: 74, height: 55)
        }
    }
}
/// A hand-spread edge keeps the sauce and melted cheese from looking like
/// concentric rings. The shape scales with the progress of the spoon.
private struct GardenSauce: Shape {
    func path(in rect: CGRect) -> Path {
        var sauce = Path()
        for i in 0...90 {
            let angle = Double(i) * .pi / 45
            let wave = 0.96 + 0.026 * cos(8 * angle) + 0.014 * sin(13 * angle)
            let x = rect.midX + rect.width * 0.5 * wave * cos(angle)
            let y = rect.midY + rect.height * 0.5 * wave * sin(angle)
            if i == 0 { sauce.move(to: CGPoint(x: x, y: y)) }
            else { sauce.addLine(to: CGPoint(x: x, y: y)) }
        }
        sauce.closeSubpath()
        return sauce
    }
}
#endif
