#if DEBUG || SONA_STUDIO
import CoreGraphics

extension StudioIllustrationFrame {
    /// Scenery shapes live behind the characters. Their positions track the
    /// actual composition, so e.g. a train's rails meet its wheels.
    func dress(_ c: CGContext, _ stage: Stage) {
        c.saveGState()
        defer { c.restoreGState() }
        c.setLineCap(.round)
        c.setLineJoin(.round)
        let rect = stage.rect
        switch direction.topic {
        case "lightning":
            for i in 0...2 {
                let x = CGFloat(123 + i * 368)
                let p = CGPoint(x: x, y: i == 1 ? 65 : 84)
                let scale: CGFloat = i == 1 ? 0.53 : 0.8
                Self.glow(c, center: p, radius: scale*152, color: 0xFFF46C, opacity: 0.94)
                c.saveGState()
                c.translateBy(x: p.x, y: p.y)
                c.scaleBy(x: scale, y: scale)
                c.addLines(between: [CGPoint(x: 32, y: -55), CGPoint(x: -51, y: 32), CGPoint(x: -9, y: 27),
                                     CGPoint(x: -42, y: 91), CGPoint(x: 48, y: 3), CGPoint(x: 0, y: 11)])
                c.closePath()
                c.setFillColor(Self.ink(0xFFDE39))
                c.setStrokeColor(Self.ink(0xFFFECD))
                c.setLineWidth(6)
                c.drawPath(using: .fillStroke)
                c.restoreGState()
            }

        case "magic", "fairies", "unicorns", "rainbows", "princesses", "horses", "weather":
            let base = CGPoint(x: 460 + CGFloat(scene.key%120), y: 507)
            let rainbow: [UInt32] = [0xFD7897,0xFFAB63,0xFFE873,0x73DEAA,0x72C8FF,0xC091F0]
            for (i, tint) in rainbow.enumerated() {
                c.setStrokeColor(Self.ink(tint, 0.71))
                c.setLineWidth(19)
                c.addArc(center: base, radius: CGFloat(463 - 18*i), startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
                c.strokePath()
            }

        case "music", "guitars", "piano", "drums", "dancing":
            notes(c)

        case "baking", "pizza", "ice cream", "candy", "fruit":
            picnic(c, CGRect(x: stage.prop.midX-287, y: stage.prop.maxY-88, width: 574, height: 180))

        case "turtles", "mermaids", "ocean", "bubbles", "whales", "swimming", "dolphins", "sharks", "fish", "octopuses":
            guard !direction.book || direction.world == "sea" || direction.topic == "bubbles" else { break }
            let bubble = Art.accent(.bubble)
            for i in 0..<12 {
                let x: CGFloat = CGFloat((scene.key + i * 187) % 1000)
                let y: CGFloat = CGFloat((scene.key / 97 + i * 317) % 421)
                let d = CGFloat(31 + i*6)
                Self.stamp(c, bubble, CGRect(x: x-d/2, y: y-d/2, width: d, height: d))
            }

        case "sports", "soccer", "basketball", "baseball", "football", "tennis", "hockey", "skating",
             "birthdays", "castles", "buses", "bikes", "superheroes", "kites", "art", "puzzles":
            pennants(c, rect)
            if direction.topic == "basketball" {
                let x = stage.hero.midX > 500 ? rect.minX : rect.maxX-190
                Self.stamp(c, Art.accent(.hoop), CGRect(x: x, y: 89, width: 190, height: 139))
            }

        case "camping":
            let x: CGFloat = stage.hero.midX > 500 ? 201 : 799
            c.saveGState()
            c.translateBy(x: x, y: 259)
            for (i, points) in [
                [(-169,55),(-62,-124),(146,37),(42,87)],
                [(-62,-124),(56,-137),(181,34),(42,87)],
                [(-81,-31),(-113,66),(-33,77)]
            ].enumerated() {
                c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                c.closePath()
                c.setFillColor(Self.ink(colors[[5,2,6][i]]))
                c.setStrokeColor(Self.ink(0xFFFACE))
                c.setLineWidth(4)
                c.drawPath(using: .fillStroke)
            }
            c.restoreGState()

        case "birds", "forest", "farm", "lions", "gardens", "jungle", "butterflies", "bees", "bugs", "frogs", "zoo":
            let bud = Art.accent(scene.key % 3 == 0 ? .blossom : .flower)
            for edge in [rect.minX, rect.maxX] {
                Self.stamp(c, bud, CGRect(x: edge-128, y: rect.minY-144, width: 295, height: 265))
                Self.stamp(c, bud, CGRect(x: edge-109, y: rect.minY+20, width: 171, height: 181))
            }

        case "space", "science", "robots", "stars", "monsters":
            c.setStrokeColor(Self.ink(0xF0FFFF, 0.36))
            c.setLineWidth(3)
            c.saveGState()
            c.translateBy(x: 516, y: 49)
            c.rotate(by: -0.18)
            c.strokeEllipse(in: CGRect(x: -568, y: -103, width: 1136, height: 206))
            for i in 0..<5 {
                let a = CGFloat(i)*0.55+0.4
                let x = cos(a)*568, y = sin(a)*103
                let radius: CGFloat = i == 3 ? 18 : 9
                c.setFillColor(Self.ink(colors[i], 0.94))
                c.fillEllipse(in: CGRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2))
            }
            c.restoreGState()
        default: break
        }

        if direction.motion == .music && !["music","guitars","piano","drums","dancing"].contains(direction.topic) {
            notes(c)
        }
        if direction.prop == "train" || direction.prop == "rover" {
            let rail = direction.prop == "train"
            let y = stage.prop.maxY - (rail ? stage.prop.width * 0.044 : 10)
            if scene.layout != 2 || !direction.floating { road(c, rect, y: y, rail: rail) }
        }
    }

    private func pennants(_ c: CGContext, _ rect: CGRect) {
        let width = rect.width/12
        func sag(_ i: Int) -> CGPoint {
            let u = CGFloat(i) / 12
            return CGPoint(x: rect.minX + u*rect.width, y: rect.minY - 34 + 290*u*(1-u))
        }
        for i in 0..<12 {
            let a = sag(i), b = sag(i+1)
            let tip = CGPoint(x: (a.x+b.x)*0.5 + (a.y-b.y)*0.63, y: (a.y+b.y)*0.5 + width*0.67)
            c.addLines(between: [a, tip, b])
            c.closePath()
            c.setFillColor(Self.ink(colors[(i+scene.key)%6]))
            c.setStrokeColor(Self.ink(0xFFFFE8, 0.94))
            c.setLineWidth(3.8)
            c.drawPath(using: .fillStroke)
        }
    }

    private func notes(_ c: CGContext) {
        for i in 0..<6 {
            let note = CGPoint(x: CGFloat(i*166 + 81), y: 127 + sin(CGFloat(i)*1.52) * 47)
            c.saveGState()
            c.translateBy(x: note.x, y: note.y)
            c.rotate(by: cos(CGFloat(i)*0.9)*0.3)
            Self.glow(c, center: .zero, radius: 65, color: 0xFFFCDF, opacity: 0.9)
            c.setFillColor(Self.ink(colors[i]))
            c.setStrokeColor(Self.ink(colors[i]))
            c.fillEllipse(in: CGRect(x: -16, y: -5, width: 34, height: 25))
            c.move(to: CGPoint(x: 14, y: 6))
            c.addLine(to: CGPoint(x: 14, y: -43))
            c.addQuadCurve(to: CGPoint(x: 37, y: -30), control: CGPoint(x: 24, y: -31))
            c.setLineWidth(10)
            c.strokePath()
            c.restoreGState()
        }
    }

    private func road(_ c: CGContext, _ rect: CGRect, y: CGFloat, rail: Bool) {
        let road = CGRect(x: rect.minX, y: y-19, width: rect.width, height: 59)
        if rail {
            for i in stride(from: road.minX-25, through: road.maxX, by: 47) {
                c.setFillColor(Self.ink(0x98543A))
                c.fill(CGRect(x: i, y: road.minY, width: 26, height: 44))
            }
            for offset in [-17, 10] {
                c.setFillColor(Self.ink(0x536382))
                c.fill(CGRect(x: road.minX, y: y+CGFloat(offset), width: road.width, height: 9))
                c.setFillColor(Self.ink(0xEFF2FF))
                c.fill(CGRect(x: road.minX, y: y+CGFloat(offset), width: road.width, height: 3))
            }
        } else {
            c.setFillColor(Self.ink(0x536382, 0.81))
            c.fill(road)
            c.setFillColor(Self.ink(0xFFE267))
            for x in stride(from: rect.minX, through: rect.maxX, by: 107) {
                c.fill(CGRect(x: x, y: road.midY, width: 62, height: 6))
            }
        }
    }

    private func picnic(_ c: CGContext, _ rect: CGRect) {
        c.saveGState()
        c.addPath(CGPath(roundedRect: rect, cornerWidth: 39, cornerHeight: 39, transform: nil))
        c.clip()
        c.setFillColor(Self.ink(0xFFF9D9))
        c.fill(rect)
        c.setFillColor(Self.ink(colors[0], 0.50))
        for x in stride(from: rect.minX, through: rect.maxX, by: 48) {
            c.fill(CGRect(x: x, y: rect.minY, width: 24, height: rect.height))
        }
        for y in stride(from: rect.minY, through: rect.maxY, by: 27) {
            c.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: 13.5))
        }
        c.restoreGState()
    }
}
#endif
