import SwiftUI

/// Native rendering of the illustrated Sona courts. Only the paintings are
/// sprites. The rim, two nets, pitch and ball follow the simulation in 3D.
struct SportScene {
    let match: SportMatch
    let camera: SportCamera
    let art: [String: UIImage]
    let buddy: String
    let held: CGSize?
    let powered, reduced: Bool
    private var w: Double { camera.size.width }
    private var h: Double { camera.size.height }
    private var soccer: Bool { match.soccer }
    private var won: Bool { match.phase == .celebrating }
    private var time: Double { reduced ? 0 : match.age }
    private var x: Double { match.target }
    private var ball: SIMD3<Double> {
        if let held, match.phase == .ready { return camera.held(held) }
        if match.phase == .arriving && (reduced || (!match.live && match.age == 0)) { return camera.home }
        return match.ball
    }

    func draw(_ c: GraphicsContext) {
        guard w > 1, h > 1 else { return }
        if soccer { stadium(c) } else { gym(c) }
        if !match.live && (match.phase == .ready || (match.phase == .arriving && match.age == 0)) { guides(c) }
        fans(c)
        if !match.feedback.isEmpty { feedback(c) }
    }

    private func p(_ x: Double, _ y: Double, _ z: Double) -> CGPoint { camera.project(x, y, z).point }
    private func line(_ c: GraphicsContext, _ points: [CGPoint], _ color: Color, _ width: Double, dash: [CGFloat] = []) {
        var path = Path()
        path.addLines(points)
        c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    private func circle(_ c: GraphicsContext, _ at: CGPoint, _ rx: Double, _ ry: Double, _ color: Color) {
        let rect = CGRect(x: at.x - rx, y: at.y - ry, width: 2 * rx, height: 2 * ry)
        c.fill(Path(ellipseIn: rect), with: .color(color))
    }

    private func stamp(_ c: GraphicsContext, _ name: String, _ box: CGRect) {
        if let picture = art[name] { c.draw(Image(uiImage: picture), in: box) }
    }

    private func backdrop(_ c: GraphicsContext, _ name: String, horizon: Double) {
        guard let picture = art[name] else { return }
        let scale = max(w / picture.size.width, (horizon + 2) / picture.size.height)
        let width = picture.size.width * scale, height = picture.size.height * scale
        let hop = won ? abs(sin(time * 9)) * 3 * max(0, 1 - time / 1.2) : 0
        stamp(c, name, CGRect(x: (w - width) / 2, y: horizon + 2 - height - hop, width: width, height: height))
    }

    private func drawBall(_ c: GraphicsContext) {
        let b = ball
        if !soccer && won && b.y < 0.5 { return }
        let (center, scale) = camera.project(b.x, b.y, b.z)
        let r = (soccer ? 0.11 : 0.12) * scale
        if soccer || b.z > 0.9 {
            circle(c, p(b.x, 0, b.z), r * 1.05, r * 0.3, .black.opacity(max(0, 0.26 - b.y * 0.05)))
        }
        var layer = c
        layer.translateBy(x: center.x, y: center.y)
        if !reduced { layer.rotate(by: .radians(match.spin)) }
        let id = soccer ? "soccer-ball" : "ball"
        if art[id] == nil { circle(layer, .zero, r, r, soccer ? .white : .orange) }
        stamp(layer, id, CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
    }

    private func gym(_ c: GraphicsContext) {
        let floor = p(0, 0, 4.45).y
        backdrop(c, "hoops-gym", horizon: floor)
        stamp(c, "hoops-floor", CGRect(x: 0, y: floor, width: w, height: h - floor))
        let top = p(x, 4.1, 3.15), width = max(6, camera.project(x, 4.1, 3.15).scale * 0.09)
        let upright = [CGPoint(x: top.x, y: 0), CGPoint(x: top.x, y: top.y + 10)]
        line(c, upright, Color(red: 0.35, green: 0.33, blue: 0.34), width)
        line(c, upright, Color.white.opacity(0.45), width * 0.3)
        let left = p(x - 0.9, 4.1, 3.15), right = p(x + 0.9, 4.1, 3.15)
        let board = CGRect(x: left.x, y: left.y, width: right.x - left.x, height: p(x, 2.9, 3.15).y - left.y)
        var layer = c
        layer.addFilter(.shadow(color: .black.opacity(0.23), radius: 4, y: 4))
        stamp(layer, "hoops-board", board)
        line(c, [p(x, 3.05, 3.15), p(x, 3.05, 3)], .brown, width * 0.8)
        let inside = ball.z > 2.52 && ball.y < 3.17
        basket(c, front: false)
        if inside { drawBall(c) }
        basket(c, front: true)
        if !inside { drawBall(c) }
    }

    private func basket(_ c: GraphicsContext, front: Bool) {
        let stretch = won && !reduced ? max(0, 1 - time * 1.6) : 0
        let drop = 0.42 + 0.24 * stretch
        let sway = stretch * sin(time * 7) * match.impact.x * 0.09
        func knot(_ i: Int, _ fraction: Double, _ radius: Double) -> CGPoint {
            let a = Double(i) * .pi / 7
            return p(x + cos(a) * radius + fraction * sway, 3.04 - fraction * drop, 2.7 + sin(a) * radius)
        }
        var net = Path()
        for i in (front ? 7..<14 : 0..<7) {
            for j in [i, i + 1] {
                net.move(to: knot(j, 0, 0.291))
                net.addLine(to: knot(2 * i + 1 - j, 0.5, 0.24 - 0.024 * stretch))
                net.addLine(to: knot(j, 1, 0.168 - 0.036 * stretch))
            }
        }
        let size = camera.project(x, 3.05, 2.7).scale
        c.stroke(net, with: .color(.brown.opacity(0.28)), lineWidth: max(2.5, size * 0.025))
        c.stroke(net, with: .color(front ? Color(red: 1, green: 0.97, blue: 0.87) :
                                        Color(red: 0.77, green: 0.74, blue: 0.63)), lineWidth: max(1.5, size * 0.016))
        let ring = (0...24).map { i -> CGPoint in
            let angle = (front ? Double.pi : 0) + Double(i) * .pi / 24
            return p(x + 0.30 * cos(angle), 3.05, 2.7 + 0.30 * sin(angle))
        }
        line(c, ring, front ? Color(red: 0.84, green: 0.40, blue: 0.24) :
                              Color(red: 0.59, green: 0.29, blue: 0.15), max(3, size * 0.055))
        if front { line(c, ring, Color(red: 1, green: 0.74, blue: 0.47), max(1, size * 0.016)) }
    }

    private func stadium(_ c: GraphicsContext) {
        let horizon = p(0, 0, 12.5).y
        backdrop(c, "soccer-stadium", horizon: horizon)
        let pitch = Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon))
        let grass = Gradient(colors: [Color(red: 0.42, green: 0.70, blue: 0.30), Color(red: 0.56, green: 0.82, blue: 0.42)])
        c.fill(pitch, with: .linearGradient(grass, startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: h)))
        for i in -8..<8 {
            let side = Double(i) * 1.6
            var stripe = Path()
            stripe.addLines([p(side, 0, -1), p(side + 0.8, 0, -1), p(side + 0.8, 0, 12.5), p(side, 0, 12.5)])
            c.fill(stripe, with: .color(.white.opacity(0.07)))
        }
        let paint = Color.white.opacity(0.85)
        line(c, [p(-7, 0, 6.3), p(7, 0, 6.3)], paint, 2)
        for (side, depth) in [(4.5, 2.7), (3.2, 5.0)] {
            line(c, [p(-side, 0, 6.3), p(-side, 0, depth), p(side, 0, depth), p(side, 0, 6.3)], paint, 2)
        }
        circle(c, p(0, 0, 0.5), 9, 3, paint)
        goalNet(c)
        let deep = ball.z > 6.25
        if deep { drawBall(c) }
        let posts = [p(-2.2, 0, 6.3), p(-2.2, 2, 6.3), p(2.2, 2, 6.3), p(2.2, 0, 6.3)]
        let width = max(4, camera.project(0, 0, 6.3).scale * 0.14)
        line(c, posts, .black.opacity(0.22), width + 2)
        line(c, posts, .white, width)
        if !deep && ball.z > 5.85 { drawBall(c) }
        keeper(c)
        if ball.z <= 5.85 { drawBall(c) }
    }

    private func goalNet(_ c: GraphicsContext) {
        func knot(_ i: Int, _ j: Int) -> CGPoint {
            let x = 4.4 * Double(i) / 18 - 2.2, y = Double(j) / 4
            let d = hypot(x - match.impact.x, y - match.impact.y)
            let bulge = won && !reduced ? max(0, 1 - time * 1.2) * exp(-d * d / 0.7) : 0
            return p(x, y, 6.3 + 1.2 * (0.35 + 0.325 * y) + bulge * 0.9)
        }
        var net = Path()
        for i in 0...18 {
            net.move(to: knot(i, 0))
            for j in 1...8 { net.addLine(to: knot(i, j)) }
        }
        for j in 0...8 {
            net.move(to: p(-2.2, Double(j) / 4, 6.3))
            for i in 0...18 { net.addLine(to: knot(i, j)) }
            net.addLine(to: p(2.2, Double(j) / 4, 6.3))
        }
        c.stroke(net, with: .color(.white.opacity(0.62)), lineWidth: 1)
    }

    private func keeper(_ c: GraphicsContext) {
        let rise = match.live ? min(1, max(0, ((match.dive?.time ?? 0) - 1) / 0.4)) : 0
        let progress = reduced ? 0 : (match.dive?.progress ?? 0) * (1 - rise)
        let (feet, scale) = camera.project(match.dive?.x ?? x, 0, 5.85)
        circle(c, feet, 0.45 * scale, 0.09 * scale, .black.opacity(0.22))
        var layer = c
        layer.translateBy(x: feet.x, y: feet.y - sin(progress * .pi) * 0.35 * scale)
        layer.rotate(by: .radians((match.dive?.direction ?? 0) * progress * 0.95))
        if let bo = art["soccer-keeper"] {
            let height = scale * 1.45, width = height * bo.size.width / bo.size.height
            stamp(layer, "soccer-keeper", CGRect(x: -width / 2, y: -height, width: width, height: height))
        }
        if !match.live && match.phase == .ready && match.misses >= 2 {
            c.draw(Text("Zzz").font(.system(size: 19, weight: .black, design: .rounded)).foregroundColor(.white),
                   at: CGPoint(x: feet.x, y: feet.y - 1.62 * scale))
        }
    }

    private func guides(_ c: GraphicsContext) {
        let spot = p(0, camera.home.y, camera.home.z)
        let target = soccer ? p(match.openSide, 0.65, 6.3) : p(x, 3.05, 2.7)
        if powered || match.misses >= 2 {
            let pulse = reduced ? 0.5 : (time * 1.6).truncatingRemainder(dividingBy: 1)
            let r = min(30, w * 0.071)
            if soccer {
                circle(c, target, r, r, .yellow.opacity(0.5 - pulse * 0.24))
            } else {
                let radius = camera.project(x, 3.05, 2.7).scale * (0.36 + pulse * 0.1)
                let ring = CGRect(x: target.x - radius, y: target.y - 9, width: radius * 2, height: 18)
                c.stroke(Path(ellipseIn: ring), with: .color(.yellow.opacity(0.87 - pulse * 0.42)), lineWidth: 4)
            }
            if held == nil {
                let t = match.misses >= 2 ? 0.55 : 0.34
                let dx = target.x - spot.x, dy = target.y - spot.y
                let angle = atan2(dy, dx)
                let tip = CGPoint(x: spot.x + dx * t, y: spot.y + dy * t)
                let from = CGPoint(x: spot.x + dx * 0.14, y: spot.y + dy * 0.14)
                line(c, [from, tip], .white, 6, dash: [1, 12])
                let a = CGPoint(x: tip.x + cos(angle + 2.4) * 14, y: tip.y + sin(angle + 2.4) * 14)
                let b = CGPoint(x: tip.x + cos(angle - 2.4) * 14, y: tip.y + sin(angle - 2.4) * 14)
                line(c, [a, tip, b], .white, 6)
            }
        }
        if held == nil && w >= 225 && h - spot.y > 0.09 * w + 44 {
            let tip = match.misses >= 2 ? (soccer ? "Aim for the gap!" : "Aim for the hoop!") :
                                          (soccer ? "Swipe up to kick!" : "Swipe up to shoot!")
            let center = CGPoint(x: w * 0.5, y: h * 0.935)
            let caption = Text(tip).font(.system(size: min(17, w * 0.049), weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            let width = c.resolve(caption).measure(in: camera.size).width + 24
            let box = CGRect(x: center.x - width / 2, y: center.y - 16, width: width, height: 32)
            c.fill(Path(roundedRect: box, cornerRadius: 16), with: .color((soccer ?
                   Color(red: 0.07, green: 0.34, blue: 0.19) : Color(red: 0.33, green: 0.17, blue: 0.07)).opacity(0.86)))
            c.draw(caption, at: center)
        }
        if let held, held.height < -12 {
            let offset = held.width / -held.height
            let aimed = CGPoint(x: spot.x + offset * (spot.y - target.y), y: target.y)
            line(c, [p(ball.x, ball.y, ball.z), aimed], .white.opacity(0.85), 4, dash: [1, 10])
        } else if held == nil && (match.goals == 0 || match.age > 4) {
            let k = reduced ? 0.48 : time.truncatingRemainder(dividingBy: 1.5) / 1.5
            let alpha = min(1, k / 0.15, (1 - k) / 0.25)
            let begin = CGPoint(x: spot.x + 26, y: spot.y + 10)
            let end = CGPoint(x: begin.x, y: begin.y - k * min(h * 0.3, 150))
            line(c, [begin, end], .white.opacity(alpha * 0.55), 10)
            circle(c, end, 14, 14, Color(red: 0.11, green: 0.17, blue: 0.31).opacity(alpha))
            circle(c, end, 11, 11, .white.opacity(alpha))
        }
    }

    private func fans(_ c: GraphicsContext) {
        let width = min(74, w * 0.16, h * 0.18), cheering = won && match.age < 0.9
        let hop = cheering ? abs(sin(time * 8)) * width * 0.32 : 0
        var layer = c
        layer.addFilter(.shadow(color: .black.opacity(0.22), radius: 4, y: 4))
        let names = cheering ? ["echo-cheer", "buddy-\(buddy)-cheer"] : ["echo-welcome", "buddy-\(buddy)-rest"]
        for (i, name) in names.enumerated() {
            guard let picture = art[name] else { continue }
            let height = width * picture.size.height / picture.size.width
            stamp(layer, name, CGRect(x: i == 0 ? w * 0.03 : w * 0.97 - width, y: h * 0.98 - height - hop,
                                     width: width, height: height))
        }
    }

    private func feedback(_ c: GraphicsContext) {
        if won && !reduced {
            let source = p(match.impact.x, match.impact.y, match.impact.z)
            let palette: [Color] = [.yellow, .white, .pink, .cyan, .orange]
            for i in 0..<18 {
                let a = Double(i) * 2 * Double.pi / 18, speed = 80 + Double((i * 59) % 118)
                let dx = cos(a) * speed * time, dy = (sin(a) * speed - 72) * time + 125 * time * time
                let star = Text("★").font(.system(size: 15 + Double(i % 3) * 3, weight: .heavy))
                    .foregroundColor(palette[i % 5].opacity(max(0, 1 - time * 0.86)))
                c.draw(star, at: CGPoint(x: source.x + dx, y: source.y + dy))
            }
        }
        let center = CGPoint(x: w / 2, y: soccer ? h * 0.12 : h * 0.53)
        let title = Text(match.feedback).font(.system(size: min(38, w * 0.093), weight: .black, design: .rounded))
        for i in 0..<8 {
            let a = Double(i) * .pi / 4
            c.draw(title.foregroundColor(.white), at: CGPoint(x: center.x + 3 * cos(a), y: center.y + 3 * sin(a)))
        }
        let color = won ? Color(red: 0.04, green: 0.55, blue: 0.63) : Color(red: 0.31, green: 0.42, blue: 0.54)
        c.draw(title.foregroundColor(color), at: center)
    }
}
