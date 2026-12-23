#if DEBUG || SONA_STUDIO
import SwiftUI

extension StudioIllustrationFrame {
    // All drawing surfaces here, including the print compositor, use a
    // top-left origin. Invert only at the boundary to raw CGImage pixels.
    static func draw(_ c: CGContext, _ image: CGImage, _ rect: CGRect, flipped: Bool = false) {
        c.saveGState()
        c.translateBy(x: flipped ? rect.maxX : rect.minX, y: rect.maxY)
        c.scaleBy(x: flipped ? -1 : 1, y: -1)
        c.draw(image, in: CGRect(origin: .zero, size: rect.size))
        c.restoreGState()
    }

    static func stamp(_ c: CGContext, _ image: CGImage?, _ box: CGRect, flipped: Bool = false, grounded: Bool = false) {
        guard let image else { return }
        let scale = min(box.width / CGFloat(image.width), box.height / CGFloat(image.height))
        let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
        let rect = CGRect(x: box.midX - w/2, y: grounded ? box.maxY-h : box.midY-h/2, width: w, height: h)
        draw(c, image, rect, flipped: flipped)
    }

    static func ink(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((hex >> 16) & 255)/255, green: CGFloat((hex >> 8) & 255)/255,
                blue: CGFloat(hex & 255)/255, alpha: alpha)
    }

    static func wash(_ c: CGContext, _ rect: CGRect, _ top: CGColor, _ base: CGColor) {
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top, base] as CFArray, locations: nil) {
            c.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY),
                                 end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        }
    }

    static func glow(_ c: CGContext, center: CGPoint, radius: CGFloat, color: UInt32, opacity: CGFloat) {
        let colors = [ink(color, opacity), ink(color, opacity*0.72), ink(color, 0)]
        guard let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                    colors: colors as CFArray, locations: [0, 0.45, 1]) else { return }
        c.drawRadialGradient(ramp, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    static func shadow(_ c: CGContext, _ box: CGRect, fraction: CGFloat, inset: CGFloat = 0.018) {
        c.saveGState()
        c.translateBy(x: box.midX, y: box.maxY - box.height * inset)
        c.scaleBy(x: 1, y: 0.19)
        glow(c, center: .zero, radius: box.width * fraction * 0.70, color: 0x332239, opacity: 0.38)
        c.restoreGState()
    }

    /// Both the illustrated album and the coloring sheets use the exact
    /// original region boundaries. The second treatment uses no colored ink.
    static func picture(_ c: CGContext, _ motif: String, in box: CGRect, colors: [UInt32]?) {
        let unit = min(box.width / 320, box.height / 240)
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: box.midX - unit*160, y: box.midY - unit*120)
        c.scaleBy(x: unit, y: unit)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        for (layer, outline) in StudioArt.regions(motif) {
            let path = outline.cgPath
            c.addPath(path)
            if let colors, colors.indices.contains(layer.ink) {
                c.setFillColor(ink(colors[layer.ink]))
                c.fillPath()
                c.saveGState()
                c.addPath(path)
                c.clip()
                wash(c, path.boundingBoxOfPath, ink(0xFFFFFF, 0.44), ink(colors[6], 0.21))
                c.restoreGState()
            } else {
                c.setFillColor(ink(0xFFFFFF))
                c.fillPath()
            }
            c.setStrokeColor(ink(colors?[6] ?? 0x161616))
            c.setLineWidth(colors == nil ? 1.7 : 3)
            c.addPath(path)
            c.strokePath()
        }
    }

    // Integer seed, bounded, repeatable across architectures and launches.
    private struct Wind {
        var state: UInt64
        mutating func fraction() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(state >> 40) / 16777216
        }
    }

    func air(_ c: CGContext, size: CGSize, time: Double) {
        guard size.width > 0, size.height > 0 else { return }
        let stage = Stage(frame: self, size: size)
        c.saveGState()
        defer { c.restoreGState() }
        stage.prepare(c, size: size)
        let frame = stage.rect
        var stream = Wind(state: UInt64(scene.key))
        let t = CGFloat(time) / 36
        let weather = direction.weather
        let count = ["rain": 72, "stars": 52, "snow": 57, "mist": 11][weather] ?? 16
        c.setLineCap(.round)
        for i in 0..<count {
            let u = stream.fraction(), v = stream.fraction(), z = stream.fraction()
            let beat = 2 * CGFloat.pi * (v + t * CGFloat(5 + i % 8))
            var x = frame.minX + u * frame.width
            var y = frame.minY + v * frame.height
            let r = 1.8 + z * 4
            switch weather {
            case "snow", "rain":
                let isRain = weather == "rain"
                let laps = CGFloat((isRain ? 28 : 3) + i % 5)
                y = frame.minY - 28 + (v + t*laps).truncatingRemainder(dividingBy: 1) * (frame.height+56)
                x += isRain ? (300-y)*0.14 : sin(beat)*24
                if stage.hero.insetBy(dx: 32, dy: 23).contains(CGPoint(x: x, y: y))
                    || stage.target.contains(CGPoint(x: x, y: y)) { continue }
                if isRain {
                    c.setStrokeColor(Self.ink(0xCFFBFF, 0.26 + z*0.36))
                    c.setLineWidth(1.8 + z*1.9)
                    c.move(to: CGPoint(x: x, y: y))
                    c.addLine(to: CGPoint(x: x-r*0.7, y: y+r*5))
                    c.strokePath()
                } else {
                    c.setFillColor(Self.ink(0xFFFFFF, 0.47 + z*0.49))
                    c.fillEllipse(in: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
                }
            case "stars":
                guard y < frame.minY + frame.height * 0.54,
                      !stage.hero.contains(CGPoint(x: x, y: y)),
                      !stage.prop.contains(CGPoint(x: x, y: y)),
                      !stage.target.contains(CGPoint(x: x, y: y)) else { continue }
                Self.glint(c, CGPoint(x: x, y: y), radius: r * (1.7 + cos(beat)), tint: 0xFFF8B8)
            default:
                x += 16 * cos(beat)
                y += 27 * sin(beat)
                guard !stage.hero.contains(CGPoint(x: x, y: y)), !stage.target.contains(CGPoint(x: x, y: y)) else { continue }
                c.setFillColor(Self.ink(0xFFFFDB, 0.47 + 0.28*sin(beat)))
                c.fillEllipse(in: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
            }
        }
        if direction.arrangement == .separate && (direction.motion == .surprise || direction.motion == .flight) {
            let above = stage.target.minY - 18
            let x = stage.target.midX
            let pulse = 0.5 + sin(t * .pi * 18) * 0.5
            // Small reaction marks give a hiccup or a takeoff its own beat.
            for i in -1...1 {
                let side = CGFloat(i)
                let high = max(frame.minY+15, above - (i == 0 ? 44 : 32) - 8*pulse)
                c.move(to: CGPoint(x: x + 32*side, y: above + abs(side)*8))
                c.addLine(to: CGPoint(x: x + (54+6*pulse)*side, y: high))
            }
            c.setLineWidth(9)
            c.setStrokeColor(Self.ink(direction.motion == .flight ? 0xFFFCDE : colors[5]))
            c.strokePath()
        }
        for i in 0..<4 {
            let a = CGFloat(i)*1.57 + 0.62 + 0.07 * cos(4*CGFloat.pi*t)
            let center = CGPoint(x: stage.target.midX + stage.target.width * 0.56 * cos(a),
                                 y: stage.target.midY + stage.target.width * 0.56 * sin(a))
            Self.glint(c, center, radius: 16 + 8 * sin(t*CGFloat.pi*26 + a), tint: colors[5])
        }
        if celebrating {
            for i in 0..<19 {
                let x = frame.minX + stream.fraction()*frame.width
                let y = frame.minY - 40 + (stream.fraction() + t*5).truncatingRemainder(dividingBy: 1)*(frame.height+80)
                let point = CGPoint(x: x, y: y)
                if stage.target.contains(point) || stage.hero.insetBy(dx: 56, dy: 60).contains(point) { continue }
                Self.glint(c, point, radius: 11 + 14*stream.fraction(), tint: colors[i%6])
            }
        }
    }

    private static func glint(_ c: CGContext, _ p: CGPoint, radius: CGFloat, tint: UInt32) {
        c.saveGState()
        c.translateBy(x: p.x, y: p.y)
        c.scaleBy(x: radius, y: radius)
        c.move(to: CGPoint(x: 0, y: -1))
        c.addQuadCurve(to: CGPoint(x: 0.76, y: 0), control: CGPoint(x: 0.09, y: -0.08))
        c.addQuadCurve(to: CGPoint(x: 0, y: 1), control: CGPoint(x: 0.09, y: 0.08))
        c.addQuadCurve(to: CGPoint(x: -0.76, y: 0), control: CGPoint(x: -0.09, y: 0.08))
        c.addQuadCurve(to: CGPoint(x: 0, y: -1), control: CGPoint(x: -0.09, y: -0.08))
        c.setFillColor(ink(tint))
        c.setStrokeColor(ink(0xFFFFFF, 0.88))
        c.setLineWidth(0.10)
        c.drawPath(using: .fillStroke)
        c.restoreGState()
    }
}
#endif
