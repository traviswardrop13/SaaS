#if DEBUG || SONA_STUDIO
import SwiftUI

extension SportPoint {
    var cg: CGPoint { CGPoint(x: x, y: y) }
}

/// Small path vocabulary shared by the illustrated arenas. The palette is
/// supplied by the world, including any colors the child already painted.
struct SportBrush {
    private let context: GraphicsContext
    let palette: [String]
    let level: StudioLevel
    let ink = Color(red: 0.09, green: 0.17, blue: 0.30)
    let gold = Color(red: 1, green: 0.79, blue: 0.19)
    let red = Color(red: 0.92, green: 0.22, blue: 0.20)
    let ice = Color(red: 0.93, green: 0.99, blue: 1)
    let teal = Color(red: 0.02, green: 0.49, blue: 0.49)
    let peach = Color(red: 1, green: 0.74, blue: 0.39)
    var accent: Color { StudioArt.color(palette, 0) }
    var detail: Color { StudioArt.color(palette, 1) }
    var indigo: Color { StudioArt.color(palette, 6) }
    var candy: Color { StudioArt.color(palette, 3) }

    init(_ context: GraphicsContext, _ palette: [String], _ level: StudioLevel) {
        self.context = context
        self.palette = palette
        self.level = level
    }

    func at(_ point: SportPoint, turn: Double = 0, scale: Double = 1, alpha: Double = 1) -> Self {
        var next = context
        next.translateBy(x: point.x, y: point.y)
        next.rotate(by: .radians(turn))
        next.scaleBy(x: scale, y: scale)
        next.opacity *= alpha
        return Self(next, palette, level)
    }

    func fill(_ path: Path, _ color: Color) { context.fill(path, with: .color(color)) }
    func grad(_ path: Path, _ colors: [Color], _ a: SportPoint, _ b: SportPoint) {
        context.fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: a.cg, endPoint: b.cg))
    }
    func glow(_ center: SportPoint, _ radius: Double, _ color: Color) {
        let colors = Gradient(colors: [color, color.opacity(0)])
        context.fill(oval(center, radius), with: .radialGradient(colors, center: center.cg, startRadius: 0, endRadius: radius))
    }

    func line(_ path: Path, _ color: Color, _ thickness: Double = 1.5) {
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: thickness, lineCap: .round, lineJoin: .round))
    }
    func draw(_ points: [SportPoint], _ color: Color, _ thickness: Double = 1.5) {
        line(path(points), color, thickness)
    }
    func path(_ points: [SportPoint]) -> Path {
        var p = Path()
        if let point = points.first { p.move(to: point.cg) }
        for point in points.dropFirst() { p.addLine(to: point.cg) }
        return p
    }
    func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ r: Double = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: r)
    }
    func oval(_ p: SportPoint, _ rx: Double, _ ry: Double? = nil) -> Path {
        let h = ry ?? rx
        return Path(ellipseIn: CGRect(x: p.x - rx, y: p.y - h, width: rx * 2, height: h * 2))
    }
    func dot(_ p: SportPoint, _ radius: Double, _ color: Color) { fill(oval(p, radius), color) }

    func star(_ center: SportPoint, _ radius: Double, _ spikes: Int = 5, inset: Double = 0.55) -> Path {
        var points: [SportPoint] = []
        for i in 0..<spikes * 2 {
            let a = Double(i) * .pi / Double(spikes)
            let r = radius * (i % 2 == 0 ? 1 : inset)
            points.append(center + SportPoint(sin(a), -cos(a)) * r)
        }
        var shape = path(points)
        shape.closeSubpath()
        return shape
    }

    func number(_ value: Int, at p: SportPoint, _ color: Color, size: Double = 14) {
        let text = Text(String(value)).font(.system(size: size, weight: .black, design: .rounded)).foregroundColor(color)
        context.draw(text, at: p.cg)
    }

    func burst(_ p: SportPoint, _ radius: Double) {
        for i in 0..<11 {
            let t = Double(i) * .pi * 2 / 11
            let brush = at(p, turn: t)
            let color: Color = [accent, ice, gold, detail][i % 4]
            let r = radius * (i % 2 == 0 ? 1 : 0.81)
            if i % 3 == 0 { brush.fill(star(.init(0, r), 6, 4, inset: 0.38), color) }
            else { brush.fill(box(-1.9, r, 3.8, 7, 1.8), color) }
        }
    }

    func reward(at p: SportPoint, size: Double) {
        let b = at(p, scale: size / 20)
        let shape: Path
        let colors: [Color]
        switch level.reward {
        case "gem":
            shape = b.path([.init(-18, -6), .init(-10, -15), .init(10, -15), .init(18, -6), .init(0, 16), .init(-18, -6)])
            colors = [Color(red: 0.7, green: 1, blue: 1), detail, teal]
        case "egg":
            shape = b.oval(.zero, 14, 18)
            colors = [ice, gold, peach]
        case "badge":
            shape = b.star(.zero, 18, 10, inset: 0.83)
            colors = [gold, peach, accent]
        case "seed":
            var leaf = Path()
            leaf.move(to: CGPoint(x: -13, y: 14))
            leaf.addQuadCurve(to: CGPoint(x: 14, y: -16), control: CGPoint(x: -18, y: -16))
            leaf.addQuadCurve(to: CGPoint(x: -13, y: 14), control: CGPoint(x: 20, y: 16))
            shape = leaf
            colors = [Color.yellow, Color.green, teal]
        case "shell":
            var shell = Path()
            shell.move(to: CGPoint(x: -8, y: 15))
            shell.addLine(to: CGPoint(x: -17, y: -4))
            shell.addQuadCurve(to: CGPoint(x: 17, y: -4), control: CGPoint(x: 0, y: -28))
            shell.addLine(to: CGPoint(x: 8, y: 15))
            shell.closeSubpath()
            shape = shell
            colors = [ice, Color.pink.opacity(0.75), accent]
        default:
            shape = b.star(.zero, 18, 5, inset: 0.59)
            colors = [ice, gold, Color.orange]
        }
        b.line(shape, ink.opacity(0.4), 5)
        b.grad(shape, colors, .init(-12, -15), .init(7, 18))
        b.line(shape, .white, 2.3)
        if level.reward == "gem" {
            b.draw([.init(-15, -6), .init(15, -6)], ice, 1.4)
            b.draw([.init(-7, -14), .init(-4, -5), .init(0, 12), .init(5, -5), .init(8, -14)], ice.opacity(0.7), 1.3)
        } else if level.reward == "egg" {
            b.fill(oval(.init(6, 3), 4, 6), accent)
            b.dot(.init(-7, 8), 3, accent)
        } else if level.reward == "seed" || level.reward == "shell" {
            for i in -1...1 {
                b.draw([.init(-3, 10), .init(Double(i) * 8, -6)], ice.opacity(0.74), 1.6)
            }
        } else {
            b.fill(star(.zero, 8, 5), .white.opacity(0.8))
        }
        b.fill(star(.init(-8, -9), 4, 4), .white)
    }

    func movingArrow(_ direction: Double, at p: SportPoint) {
        guard direction != 0 else { return }
        let b = at(p, turn: direction < 0 ? .pi : 0)
        b.fill(box(-21, -10, 42, 20, 10), ink.opacity(0.72))
        b.draw([.init(-12, -4), .init(-3, -4)], .white, 1.8)
        b.draw([.init(-8, 4), .init(-3, 4)], .white, 1.8)
        b.draw([.init(-13, 0), .init(12, 0)], .white, 2.4)
        b.draw([.init(6, -5), .init(12, 0), .init(6, 5)], .white, 2.4)
    }

    func weather() {
        let weather = level.scene.weather
        if weather == "sunset" {
            grad(box(0, 0, 360, 240), [Color.orange.opacity(0.36), Color.pink.opacity(0.13)], .zero, .init(0, 196))
        }
        if weather == "mist" || level.obstacle == "fog" {
            grad(box(0, 0, 360, 240), [.white.opacity(0.1), .white.opacity(0.6), .white.opacity(0.1)], .zero, .init(0, 176))
        }
        if weather == "stars" { fill(box(0, 0, 360, 240), indigo.opacity(0.36)) }
        guard ["snow", "rain", "stars"].contains(weather) else { return }
        for i in 0..<31 {
            let p = SportPoint(Double((i * 109 + level.scene.key) % 360), Double((i * i * 13 + level.scene.key) % 164))
            switch weather {
            case "stars": fill(star(p, i % 3 == 0 ? 5 : 2.6, 4, inset: 0.3), .white.opacity(0.88))
            case "rain": draw([p, p + SportPoint(-2, 6)], ice.opacity(0.62), 1.2)
            default: dot(p, i % 4 == 0 ? 2.6 : 1.4, .white.opacity(0.78))
            }
        }
    }

    func guide(_ points: [SportPoint], selected: Bool = false) {
        for p in points {
            dot(p, 3.2, ink.opacity(0.62))
            dot(p, 2, selected ? gold : .white)
        }
    }

    func aim(_ p: SportPoint) {
        line(oval(p, 12), ink.opacity(0.55), 4.5)
        line(oval(p, 12), .white, 2.3)
        dot(p, 4, gold)
        for i in 0..<4 {
            at(p, turn: .pi * Double(i) / 2).draw([.init(0, -15), .init(0, -9)], gold, 3)
        }
    }

    func ball(at p: SportPoint, kind: StudioSportCourse.Kind, spin: Double = 0) {
        let b = at(p, turn: spin)
        let radius: Double
        let colors: [Color]
        switch kind {
        case .bowling:
            radius = SportBowling.radius
            colors = [ice, candy, indigo, ink]
        case .volley:
            radius = 18
            colors = [ice, gold, Color.orange]
        case .hoops:
            radius = SportHoops.radius
            colors = [gold, Color.orange, red]
        default:
            radius = SportPutt.radius
            colors = [.white, .white, Color(red: 0.68, green: 0.85, blue: 0.96)]
        }
        let disc = oval(.zero, radius)
        b.grad(disc, colors, .init(-radius * 0.75, -radius), .init(radius * 0.38, radius))
        switch kind {
        case .bowling:
            for hole in [SportPoint(-4, -4), .init(3.5, -4), .init(0, 3)] {
                b.dot(hole + SportPoint(0, 1.2), 2.8, ice.opacity(0.5))
                b.dot(hole, 2.7, ink)
            }
        case .volley:
            for i in 0..<3 {
                let brush = b.at(.zero, turn: Double(i) * 2 * .pi / 3)
                var slice = Path()
                slice.move(to: .zero)
                slice.addCurve(to: CGPoint(x: 0, y: -18), control1: CGPoint(x: -11, y: -3), control2: CGPoint(x: -9, y: -17))
                slice.addQuadCurve(to: CGPoint(x: 15.6, y: -9), control: CGPoint(x: 11, y: -18))
                slice.addQuadCurve(to: .zero, control: CGPoint(x: 1, y: -12))
                brush.fill(slice, [ice, red, detail][i])
            }
            b.dot(.zero, 3.4, .white)
        case .hoops:
            for i in [-1.0, 1.0] {
                var seam = Path()
                seam.move(to: CGPoint(x: i * 5, y: -10))
                seam.addQuadCurve(to: CGPoint(x: i * 5, y: 10), control: CGPoint(x: i * 13, y: 0))
                b.line(seam, ink.opacity(0.88), 1.45)
            }
            b.draw([.init(-12, 0), .init(12, 0)], ink.opacity(0.88), 1.45)
            b.draw([.init(0, -12), .init(0, 12)], ink.opacity(0.88), 1.45)
        default:
            for i in 0..<6 {
                b.at(.zero, turn: Double(i) * .pi / 3).dot(.init(0, 5), 1, indigo.opacity(0.25))
            }
        }
        b.line(disc, ink.opacity(0.8), 1.6)
        b.fill(oval(.init(-radius * 0.41, -radius * 0.57), radius * 0.25, radius * 0.12), .white.opacity(0.79))
        b.dot(.init(-radius * 0.66, -radius * 0.3), 1.3, .white.opacity(0.8))
    }
}
#endif
