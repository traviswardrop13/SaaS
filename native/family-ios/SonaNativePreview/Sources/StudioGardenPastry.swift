#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct GardenPastryBoard: View {
    let theme: GardenTheme
    let onReady: (Bool) -> Void
    @State private var game: GardenPastry
    @State private var hint: String?
    @GestureState private var bag: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var bakery

    init(theme: GardenTheme, game: GardenPastry? = nil, onReady: @escaping (Bool) -> Void) {
        self.theme = theme
        self.onReady = onReady
        _game = State(initialValue: game ?? GardenPastry(theme.plan))
    }

    private var title: String {
        switch game.phase {
        case .shape: return "Cut a \(game.mold.rawValue) cookie"
        case .pipe: return "Pipe the frosting"
        case .stamp: return "Make it yours!"
        case .done: return "Fresh from your bakery!"
        }
    }

    private var instruction: String {
        if let hint { return hint }
        switch game.phase {
        case .shape: return "Drag or tap the matching cutter."
        case .pipe: return "Pick a flavor. Tap or swipe its dots."
        case .stamp: return "Drag for sprinkles. Tap a stamp to finish."
        case .done: return "A special cookie for your friend."
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            GardenHeading(theme: theme, title: title, instruction: instruction,
                          current: game.dots.count + (game.phase == .shape ? 0 : game.finished ? 2 : 1),
                          total: game.pattern.count + 2)
            GeometryReader { box in
                let size = CGSize(width: box.size.width, height: 246)
                let plate = CGRect(x: size.width/2 - 114, y: 9, width: 228, height: 228)
                VStack(spacing: 9) {
                    ZStack {
                        GardenBackdrop(theme: theme, artwork: "customize-candy-v2", size: size)
                        Color.brown.opacity(0.13)
                        cookie.position(x: plate.midX, y: plate.midY)
                    }
                    .frame(width: size.width, height: size.height).gardenFrame()
                    controls(plate: plate)
                        .frame(width: size.width, height: 69)
                }
                .coordinateSpace(name: bakery)
            }
            .frame(height: 324)
        }
        .onChange(of: game.finished) { if $0 { onReady(true) } }
    }

    private var cookie: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [.white, theme.light, .white],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(.white.opacity(0.94), lineWidth: 4))
                .shadow(color: .black.opacity(0.24), radius: 7, y: 4)
            Circle().fill(.white.opacity(0.86)).overlay(Circle().strokeBorder(theme.ink.opacity(0.11), lineWidth: 2))
                .padding(9)
            GardenDough(mold: game.phase == .shape ? nil : game.mold, seed: theme.scene.key)
                .frame(width: 195, height: 195)
            if game.phase == .shape {
                GardenCutter(mold: game.mold)
                    .stroke(theme.ink.opacity(0.79), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [6,7]))
                    .frame(width: 162, height: 162)
            } else {
                decorations
                ForEach(game.pattern.indices, id: \.self) { i in
                    let flavor = game.pattern[i]
                    let filled = game.dots.contains(i)
                    GardenFrosting(flavor: flavor, filled: filled,
                                   active: game.phase == .pipe && game.flavor == flavor)
                        .frame(width: 44, height: 44)
                        .gardenAction("Pipe \(flavor.rawValue) frosting on dot \(i+1)") { pipe(i) }
                        .accessibilityHidden(filled)
                        .position(game.dotsAt[i])
                }
                if let stamp = game.decoration {
                    topping(stamp).frame(width: 52, height: 52)
                        .background(SonaPalette.paper, in: Circle())
                        .shadow(color: .brown.opacity(0.48), radius: 2, y: 2)
                        .transition(reduced ? .opacity : .scale)
                } else if game.phase == .stamp {
                    Circle().strokeBorder(.white, style: StrokeStyle(lineWidth: 3, dash: [4,4]))
                        .frame(width: 54, height: 54)
                    Image(systemName: "plus").font(.system(size: 21, weight: .black)).foregroundStyle(.white)
                }
                if let point = bag, game.phase == .pipe {
                    GardenArt("game/cake-piping-v1").frame(width: 76, height: 72)
                        .position(x: point.x + 26, y: point.y - 25)
                }
            }
        }
        .frame(width: 228, height: 228)
        .contentShape(Circle())
        .overlay {
            if game.phase == .pipe {
                Color.clear.contentShape(Circle()).gesture(decorate).accessibilityHidden(true)
            } else if game.phase == .stamp {
                Color.clear.contentShape(Circle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        _ = game.sprinkle(at: value.location)
                    })
                    .gardenAction("Add sprinkles") {
                        let n = game.sprinkles.count
                        let angle = Double(n) * 2.4 + .pi / 8
                        let radius = 35 + Double(n % 5) * 4
                        _ = game.sprinkle(at: CGPoint(x: 114 + cos(angle)*radius, y: 114 + sin(angle)*radius))
                    }
            }
        }
    }

    private var decorations: some View {
        Canvas { context, size in
            let tray = CGRect(x: 16.5, y: 16.5, width: 195, height: 195)
            context.clip(to: GardenCutter(mold: game.mold).path(in: tray))
            let colors = theme.palette
            for (i, point) in game.sprinkles.enumerated() {
                var piece = context
                piece.translateBy(x: point.x, y: point.y)
                piece.rotate(by: .radians(Double(i) * 2.4))
                let stick = Path(roundedRect: CGRect(x: -5, y: -2, width: 10, height: 4), cornerRadius: 2)
                piece.stroke(stick, with: .color(.white.opacity(0.8)), lineWidth: 1.3)
                piece.fill(stick, with: .color(StudioArt.color(colors, i % 5)))
            }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }

    @ViewBuilder private func controls(plate: CGRect) -> some View {
        switch game.phase {
        case .shape:
            HStack(spacing: 11) {
                ForEach(GardenMold.allCases, id: \.self) { mold in
                    GardenChoice(label: "Cut a \(mold.rawValue)", side: 63, space: bakery, destination: plate,
                                 highlighted: (hint != nil || game.plan.easy) && mold == game.mold,
                                 action: {
                        withAnimation(reduced ? nil : .spring(response: 0.36)) {
                            hint = game.cut(mold) ? nil : "Look for the \(game.mold.rawValue) cutter."
                        }
                    }) {
                        ZStack {
                            GardenCutter(mold: mold).fill(.white)
                            GardenCutter(mold: mold).stroke(theme.ink.opacity(0.71), lineWidth: 5).offset(y: 3)
                            GardenCutter(mold: mold).stroke(theme.accent, lineWidth: 4)
                        }.padding(3)
                    }
                }
            }
        case .pipe:
            HStack(spacing: 8) {
                ForEach(GardenGlaze.allCases, id: \.self) { flavor in
                    let selected = game.flavor == flavor
                    Button {
                        choose(flavor)
                    } label: {
                        VStack(spacing: 2) {
                            GardenFrosting(flavor: flavor, filled: false, active: false).frame(width: 33, height: 33)
                            Text(flavor.rawValue.capitalized)
                                .font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(theme.ink)
                        }
                        .frame(width: 82, height: 64)
                        .background(selected ? SonaPalette.yellow : Color.white, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18)
                            .strokeBorder(selected ? SonaPalette.teal : .black.opacity(0.1), lineWidth: selected ? 3 : 1.5))
                    }
                    .accessibilityLabel("Choose \(flavor.rawValue) frosting")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        case .stamp:
            HStack(spacing: 8) {
                if !game.sprinkles.isEmpty {
                    Button { game.clearSprinkles() } label: {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.ink).frame(width: 47, height: 54)
                            .background(.white, in: RoundedRectangle(cornerRadius: 17))
                    }
                    .accessibilityLabel("Clear sprinkles")
                }
                ForEach(GardenStamp.allCases, id: \.self) { stamp in
                    GardenChoice(label: "Decorate with \(stamp.rawValue)", side: 64,
                                 space: bakery, destination: plate, action: {
                        withAnimation(reduced ? nil : .spring(response: 0.41, dampingFraction: 0.69)) {
                            _ = game.stamp(stamp)
                        }
                    }) { topping(stamp) }
                }
            }
        case .done:
            theme.buddy("cheer").frame(width: 67, height: 67)
        }
    }

    @ViewBuilder private func topping(_ stamp: GardenStamp) -> some View {
        switch stamp {
        case .buddy: theme.buddy("rest").padding(3)
        case .picture: theme.picture().padding(2)
        case .treasure: Text(theme.step.item).font(.system(size: 29))
        }
    }

    private var decorate: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($bag) { value, bag, _ in
                bag = value.location
                guard game.phase == .pipe else { return }
                if let nearest = GardenTouch.nearest(value.location, in: game.dotsAt, radius: 25) {
                    pipe(nearest)
                }
            }
    }

    private func choose(_ flavor: GardenGlaze) {
        game.choose(flavor)
        hint = nil
    }

    private func pipe(_ i: Int) {
        guard game.phase == .pipe && !game.dots.contains(i) else { return }
        withAnimation(reduced ? nil : .spring(response: 0.27)) {
            if game.pipe(i) {
                hint = nil
                if game.phase == .pipe, !game.pattern.indices.contains(where: {
                    !game.dots.contains($0) && game.pattern[$0] == game.flavor
                }), let next = game.pattern.indices.first(where: { !game.dots.contains($0) }) {
                    hint = "Choose \(game.pattern[next].rawValue) frosting next."
                }
            } else {
                hint = "Try \(game.pattern[i].rawValue) on that dot."
            }
        }
    }
}

private struct GardenCutter: Shape {
    let mold: GardenMold?
    func path(in rect: CGRect) -> Path {
        guard let mold else { return Path(ellipseIn: rect) }
        let r = min(rect.width, rect.height)/2
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + r*x, y: rect.midY + r*y)
        }
        var path = Path()
        switch mold {
        case .heart:
            path.move(to: point(0, 0.98))
            path.addCurve(to: point(-0.95, -0.40), control1: point(-0.51, 0.54), control2: point(-0.95, 0.18))
            path.addCurve(to: point(0, -0.70), control1: point(-0.95, -0.97), control2: point(-0.33, -1.10))
            path.addCurve(to: point(0.95, -0.40), control1: point(0.33, -1.10), control2: point(0.95, -0.97))
            path.addCurve(to: point(0, 0.98), control1: point(0.95, 0.18), control2: point(0.51, 0.54))
        case .flower:
            for i in 0...120 {
                let a = Double(i) * .pi / 60
                let distance = 0.91 + 0.08 * cos(7*a)
                let p = point(cos(a) * distance, sin(a) * distance)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
        case .star:
            let corners = (0..<10).map { i -> CGPoint in
                let a = Double(i) * .pi / 5 - .pi/2
                let distance: Double = i.isMultiple(of: 2) ? 1.07 : 0.69
                return point(cos(a) * distance, sin(a) * distance)
            }
            for i in 0...10 {
                let p = corners[i % 10], q = corners[(i + 1) % 10]
                let mid = CGPoint(x: (p.x + q.x)/2, y: (p.y + q.y)/2)
                if i == 0 { path.move(to: mid) } else { path.addQuadCurve(to: mid, control: p) }
            }
        }
        path.closeSubpath()
        return path
    }
}

private struct GardenDough: View {
    let mold: GardenMold?
    let seed: Int

    var body: some View {
        let shape = GardenCutter(mold: mold)
        ZStack {
            shape.fill(Color(red: 0.62, green: 0.32, blue: 0.11)).offset(y: 6)
            shape.fill(RadialGradient(colors: [Color(red: 1, green: 0.88, blue: 0.58),
                                               Color(red: 0.97, green: 0.69, blue: 0.28), .brown],
                                      center: UnitPoint(x: 0.40, y: 0.40), startRadius: 4, endRadius: 128))
            Canvas { context, size in
                context.clip(to: shape.path(in: CGRect(origin: .zero, size: size)))
                for i in 0..<148 {
                    let x = CGFloat((seed + i*97) % 197)
                    let y = CGFloat((seed * 7 + i*i*23) % 199)
                    let side: CGFloat = i.isMultiple(of: 3) ? 1.7 : 3
                    let chip = CGRect(x: x, y: y, width: side, height: side * 0.79)
                    context.fill(Path(ellipseIn: chip), with: .color(i.isMultiple(of: 2) ? .brown.opacity(0.30) : .white.opacity(0.46)))
                }
            }
            shape.stroke(.white.opacity(0.55), lineWidth: 2.5).padding(5)
        }
        .compositingGroup().shadow(color: .brown.opacity(0.36), radius: 4, y: 5)
        .allowsHitTesting(false)
    }
}

private struct GardenFrosting: View {
    let flavor: GardenGlaze
    let filled: Bool
    let active: Bool
    private var gloss: Color {
        switch flavor {
        case .berry: return Color(red: 1, green: 0.77, blue: 0.89)
        case .chocolate: return Color(red: 0.77, green: 0.52, blue: 0.36)
        case .vanilla: return .white
        }
    }
    private var base: Color {
        switch flavor {
        case .berry: return Color(red: 0.88, green: 0.04, blue: 0.38)
        case .chocolate: return Color(red: 0.26, green: 0.11, blue: 0.08)
        case .vanilla: return Color(red: 0.97, green: 0.89, blue: 0.74)
        }
    }
    private var mark: String {
        switch flavor {
        case .berry: return "heart.fill"
        case .chocolate: return "square.fill"
        case .vanilla: return "star.fill"
        }
    }
    var body: some View {
        ZStack {
            if filled {
                ForEach(0..<8, id: \.self) { i in
                    Capsule().fill(LinearGradient(colors: [gloss, base], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 21, height: 29)
                        .offset(x: 3, y: -7).rotationEffect(.degrees(Double(i) * 45))
                }
                Circle().fill(RadialGradient(colors: [gloss, base], center: .topLeading,
                                              startRadius: 3, endRadius: 19))
                    .frame(width: 22)
            } else {
                Circle().fill(base).padding(6)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2).padding(5))
                Image(systemName: mark).font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(flavor == .vanilla ? SonaPalette.ink : .white)
                if active {
                    Circle().strokeBorder(SonaPalette.ink, style: StrokeStyle(lineWidth: 2.2, dash: [3,3]))
                }
            }
        }
        .compositingGroup().shadow(color: .brown.opacity(0.42), radius: 1.5, y: 2)
    }
}
#endif
