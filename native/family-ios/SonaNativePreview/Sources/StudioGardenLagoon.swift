#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct GardenLagoonBoard: View {
    let theme: GardenTheme
    let onReady: (Bool) -> Void
    @State private var game: GardenLagoon
    @State private var showHint = false
    @GestureState private var aimX: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase

    init(theme: GardenTheme, game: GardenLagoon? = nil, onReady: @escaping (Bool) -> Void) {
        self.theme = theme
        self.onReady = onReady
        _game = State(initialValue: game ?? GardenLagoon(theme.plan))
    }

    private var still: Bool { reduced || voiceOver || game.plan.easy }
    private var running: Bool {
        scenePhase == .active && (game.phase == .diving || (game.phase == .aim && !still))
    }
    private var title: String {
        switch game.phase {
        case .aim: return "Find the \(game.target?.rawValue ?? "fish")"
        case .diving: return "Here comes the net!"
        case .miss: return "Another try?"
        case .net: return "A perfect catch!"
        case .done: return "Everyone is home!"
        }
    }
    private var instruction: String {
        switch game.phase {
        case .aim: return "Tap the swimmer or slide the arrow above it."
        case .diving: return "Watch it dip into the water."
        case .miss: return "Line up with the \(game.target?.rawValue ?? "fish")."
        case .net: return "Swipe up or tap Lift the net."
        case .done: return "You helped all \(game.count) swimmers."
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            GardenHeading(theme: theme, title: title, instruction: instruction,
                          current: game.count, total: game.requests.count)
            GeometryReader { box in
                let size = box.size
                let x = aimX ?? (game.phase == .aim ? 0.5 : game.netX)
                let cursor = CGPoint(x: size.width * x, y: 55 + (size.height - 78) * game.depth)
                let netSide = min(78, size.width * 0.24)
                ZStack {
                    GardenLagoonWater(theme: theme, size: size)
                    if !game.finished {
                        if game.phase != .aim || aimX != nil {
                            line(to: cursor, side: netSide)
                        }
                        float(at: x * size.width)
                    }
                    ForEach(game.swimmers, id: \.self) { fish in
                        swimmer(fish, size: size, side: netSide, cursor: cursor)
                    }
                    if game.phase == .diving || game.phase == .net || game.phase == .miss {
                        GardenNet().frame(width: netSide * 1.15, height: netSide)
                            .position(cursor).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    if game.finished { celebration(size) }
                }
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .overlay {
                    if game.phase == .aim {
                        Color.clear.contentShape(Rectangle()).gesture(aim(width: size.width)).accessibilityHidden(true)
                    } else if game.phase == .net {
                        Color.clear.contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 8).onEnded { value in
                                withAnimation(reduced ? nil : .easeInOut(duration: 0.34)) {
                                    if game.lift(start: value.startLocation, end: value.location) { showHint = false }
                                }
                            })
                            .accessibilityHidden(true)
                    }
                }
                .gardenFrame()
            }
            .frame(height: 245)
            footer.frame(minHeight: 62)
        }
        .task(id: running) {
            guard running else { return }
            var previous = Date()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 33_333_333) } catch { return }
                guard !Task.isCancelled, running else { return }
                let now = Date()
                game.tick(now.timeIntervalSince(previous), still: still)
                previous = now
            }
        }
        .onChange(of: game.finished) { if $0 { onReady(true) } }
    }

    private func line(to cursor: CGPoint, side: CGFloat) -> some View {
        Canvas { context, size in
            var guide = Path()
            guide.move(to: CGPoint(x: cursor.x, y: 42))
            if game.phase == .aim {
                guide.addLine(to: CGPoint(x: cursor.x, y: size.height - 8))
                context.stroke(guide, with: .color(.white.opacity(0.94)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [4,7]))
            } else {
                guide.addLine(to: CGPoint(x: cursor.x, y: max(cursor.y - side * 0.4, 42)))
                context.stroke(guide, with: .color(theme.ink.opacity(0.72)), lineWidth: 5)
                context.stroke(guide, with: .color(SonaPalette.yellow), lineWidth: 2.5)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func float(at x: CGFloat) -> some View {
        ZStack {
            theme.buddy("rest").frame(width: 53, height: 54).offset(y: -5)
            Ellipse().fill(Color.white.opacity(0.58))
                .frame(width: 83, height: 13).offset(y: 24)
            Capsule().fill(LinearGradient(colors: [SonaPalette.yellow, .orange], startPoint: .top, endPoint: .bottom))
                .frame(width: 70, height: 16).offset(y: 18)
                .overlay(HStack(spacing: 32) {
                    Color.white.frame(width: 8, height: 16)
                    Color.white.frame(width: 8, height: 16)
                }.offset(y: 18))
            if game.phase == .aim {
                Image(systemName: "arrowtriangle.down.fill").font(.system(size: 15))
                    .foregroundStyle(.white).shadow(color: theme.ink, radius: 2, y: 1).offset(y: 35)
            }
        }
        .position(x: x, y: 34)
        .accessibilityHidden(true).allowsHitTesting(false)
    }

    private func swimmer(_ fish: GardenLagoon.Fish, size: CGSize, side: CGFloat, cursor: CGPoint) -> some View {
        let position = game.position(of: fish)
        let catching = fish == game.target && game.phase == .net
        let center = CGPoint(x: position.x * size.width, y: 55 + position.y * (size.height - 78))
        let hint = fish == game.target && game.phase == .aim && (showHint || game.plan.easy)
        return ZStack {
            if hint {
                Circle().strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, dash: [5, 5]))
                    .background(Circle().fill(.yellow.opacity(0.26)))
            }
            GardenSwimmer(fish: fish)
                .scaleEffect(x: position.x > 0.54 ? -1 : 1, y: 1)
                .shadow(color: .black.opacity(0.25), radius: 3, y: 3)
                .rotationEffect(.degrees(still || catching ? 0 : 6 * sin(game.time * 2 + position.x * 12)))
        }
        .frame(width: side, height: side)
        .scaleEffect(catching ? 0.83 : 1)
        .contentShape(Rectangle())
        .gardenAction("Cast for the \(fish.rawValue)") { _ = game.cast(x: position.x) }
        .accessibilityHidden(game.phase != .aim)
        .position(catching ? cursor : center)
    }

    private func celebration(_ size: CGSize) -> some View {
        VStack(spacing: -6) {
            theme.buddy("cheer").frame(width: 90, height: 89)
            Text(theme.step.item).font(.system(size: 25)).padding(5).background(.white, in: Circle())
        }
        .position(x: size.width/2, y: 76)
        .transition(reduced ? .opacity : .move(edge: .top))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var footer: some View {
        switch game.phase {
        case .net:
            GardenButton(text: "Lift the net", icon: "arrow.up.circle.fill") {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.34)) {
                    showHint = false
                    _ = game.lift()
                }
            }
        case .miss:
            GardenButton(text: "Try again", icon: "arrow.clockwise") {
                showHint = true
                _ = game.retry()
            }
        case .aim, .diving, .done:
            HStack(spacing: 6) {
                ForEach(game.requests.indices, id: \.self) { i in
                    let next = game.count == i
                    ZStack {
                        Circle().fill(next ? SonaPalette.yellow : .white)
                        GardenSwimmer(fish: game.requests[i]).padding(4)
                            .opacity(i < game.count ? 0.29 : 1)
                        if i < game.count {
                            Image(systemName: "checkmark").font(.system(size: 22, weight: .black))
                                .foregroundStyle(SonaPalette.teal)
                        }
                    }
                    .frame(width: 51, height: 51)
                    .overlay(Circle().strokeBorder(next ? theme.ink : .clear, lineWidth: 2.5))
                }
            }.accessibilityHidden(true)
        }
    }

    private func aim(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($aimX) { value, x, _ in
                guard game.phase == .aim, width > 0 else { return }
                x = min(0.9, max(0.1, value.location.x / width))
            }
            .onEnded { value in
                _ = game.cast(start: value.startLocation, end: value.location, width: width)
            }
    }
}

private struct GardenLagoonWater: View {
    let theme: GardenTheme
    let size: CGSize
    var body: some View {
        ZStack {
            GardenBackdrop(theme: theme, artwork: "customize-sea-v2", size: size)
                // Keep decorative swimmers above the play area.
                .scaleEffect(1.72, anchor: .bottom)
            LinearGradient(colors: [theme.light.opacity(0.22), Color.blue.opacity(0.35),
                                     Color.indigo.opacity(0.36)], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                var water = Path()
                water.move(to: .zero)
                water.addLine(to: CGPoint(x: 0, y: 51))
                let dw = size.width/8
                for i in 0..<8 {
                    water.addQuadCurve(to: CGPoint(x: CGFloat(i + 1) * dw, y: 51),
                                       control: CGPoint(x: CGFloat(i) * dw + dw / 2, y: 65))
                }
                water.addLine(to: CGPoint(x: size.width, y: 0))
                water.closeSubpath()
                context.fill(water, with: .color(theme.light.opacity(0.77)))
                context.stroke(water, with: .color(.white.opacity(0.85)), lineWidth: 3)
                for i in 0..<15 {
                    let r: CGFloat = CGFloat(i % 4) + 2
                    let x = size.width * CGFloat((theme.scene.key + i * 37) % 101) / 100
                    let y = 60 + CGFloat(i * 83 % 169)
                    let circle = Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2))
                    context.stroke(circle, with: .color(.white.opacity(0.5)), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct GardenNet: View {
    var body: some View {
        Canvas { context, size in
            let hoop = Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4))
            context.clip(to: hoop)
            context.fill(hoop, with: .color(.white.opacity(0.12)))
            var mesh = Path()
            for i in -8...8 {
                let x = CGFloat(i) * size.width / 8
                mesh.move(to: CGPoint(x: x, y: 0))
                mesh.addLine(to: CGPoint(x: x + size.width, y: size.height))
                mesh.move(to: CGPoint(x: x, y: size.height))
                mesh.addLine(to: CGPoint(x: x + size.width, y: 0))
            }
            context.stroke(mesh, with: .color(.white.opacity(0.60)), lineWidth: 1.2)
            context.stroke(hoop, with: .color(.orange), lineWidth: 11)
            context.stroke(hoop, with: .color(SonaPalette.yellow), lineWidth: 7)
        }
    }
}
#endif
