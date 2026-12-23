#if DEBUG || SONA_STUDIO
import SwiftUI

/// One shared art director for the book, the adult preview and printed pages.
/// The expensive set, characters and props stay still. Only the air moves.
struct StudioIllustration: View {
    private let frame: StudioIllustrationFrame?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(activity: StudioActivity, index: Int, celebrating: Bool = false) {
        frame = StudioIllustrationFrame(activity: activity, index: index, celebrating: celebrating)
    }

    var body: some View {
        if let frame {
            ZStack {
                Canvas { context, size in
                    context.withCGContext { frame.paint($0, size: size) }
                }
                GeometryReader { proxy in
                    // Keep library thumbnails and choice previews still.
                    if reduceMotion || scenePhase != .active || proxy.size.width < 180 || proxy.size.height < 95 {
                        atmosphere(frame, time: 0)
                    } else {
                        TimelineView(.animation(minimumInterval: 1.0 / 20)) { tick in
                            atmosphere(frame, time: tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36))
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: frame.description))
            .allowsHitTesting(false)
        } else {
            Color.clear.accessibilityHidden(true)
        }
    }

    private func atmosphere(_ frame: StudioIllustrationFrame, time: Double) -> some View {
        Canvas { context, size in
            context.withCGContext { frame.air($0, size: size, time: time) }
        }
    }
}

struct StudioIllustrationFrame {
    typealias Art = StudioIllustrationAssets

    let scene: StudioScene
    let step: StudioStep
    let buddy: String
    let colors: [UInt32]
    let direction: StudioIllustrationDirection
    let celebrating: Bool

    init?(activity: StudioActivity, index: Int, celebrating: Bool = false) {
        guard activity.steps.indices.contains(index) else { return nil }
        step = activity.steps[index]
        buddy = activity.buddy
        colors = activity.worldDesign.colors.map { UInt32($0, radix: 16) ?? 0xFFF8E6 }
        self.celebrating = celebrating
        if let supplied = activity.steps[index].scene {
            guard supplied.isValid else { return nil }
            scene = supplied
        } else {
            // Published stories from the first version predate scene direction.
            // Keep them deterministic across launches (Swift hashValue varies).
            let tag = StudioCatalog.shared.interests.first { $0.item == activity.steps[index].item }?.tag
            var motif = tag.flatMap { StudioDesign.pictures[$0] } ?? activity.picture(at: index)
            if activity.play == "color" { motif = activity.picture(at: index) }
            let seed = (step.word + step.world + step.item).utf8.reduce(index + 1) { ($0 * 131 + Int($1)) % 999999 }
            let weather = step.world == "space" ? "stars" : (step.world == "snow" ? "snow" : "clear")
            let pose = index == activity.steps.count - 1 ? "cheer" : ["rest","run","peek","sit"][index % 4]
            scene = StudioScene(motif: motif, weather: weather, pose: pose, layout: index % 4, key: seed + 1)
        }
        direction = StudioIllustrationDirection(activity: activity, index: index, scene: scene)
    }

    var description: String {
        let friend = ["dino": "dinosaur", "sub": "submarine", "soccer": "soccer ball",
                      "pine": "pine tree", "musicbox": "music box"][direction.prop] ?? direction.prop
        let hero = buddy == "dino" ? "dinosaur" : buddy
        let place = ["space":"in space", "sky":"in the hills", "forest":"in the forest", "sea":"underwater",
                     "jungle":"in the jungle", "beach":"on the beach", "mountain":"in the mountains",
                     "snow":"in the snow", "candy":"among candy hills"][direction.world] ?? "outside"
        let pose = celebrating ? "cheer" : direction.pose
        let verb = ["peek":"peeks out", "cheer":"cheers", "run":"runs", "sit":"sits"][pose] ?? "stands"
        let action = buddy == "fox" && ["sit","run"].contains(pose) ? "stands" : verb
        switch direction.arrangement {
        case .seated: return "The \(hero) \(action) on the \(step.word) \(place). The \(friend) is nearby."
        case .moonInRing: return "The \(hero) sees a ring of light around the moon."
        case .shower: return "The \(hero) watches rain fall on the \(friend)."
        case .onTop: return "The \(hero) sees the \(friend) on the \(step.word)."
        case .aboard: return "The \(hero) sees the \(friend) aboard the \(step.word)."
        case .separate: break
        }
        return "The \(hero) \(action) \(place). The \(friend) is nearby. The word is \(step.word)."
    }

    // Coordinates are in a 1,000 × 600 safe area. Wider or taller cards
    // reveal more scenery without stretching faces or clipping the target.
    struct Stage {
        let rect: CGRect
        let hero, prop, target: CGRect

        init(frame: StudioIllustrationFrame, size: CGSize) {
            let unit = min(size.width / 1000, size.height / 600)
            let width = size.width / unit, height = size.height / unit
            rect = CGRect(x: (1000 - width) / 2, y: (600 - height) / 2, width: width, height: height)
            func box(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat) -> CGRect {
                CGRect(x: x - side/2, y: y - side/2, width: side, height: side)
            }
            let shift = CGFloat(frame.scene.key % 37) - 18
            let anchor: CGFloat = frame.scene.layout.isMultiple(of: 2) ? 685 : 315
            switch frame.direction.arrangement {
            case .seated:
                target = box(anchor, 351, 365)
                hero = box(anchor, 181, 317)
                prop = box(1000-anchor, 292, 304)
                return
            case .moonInRing:
                hero = box(1000-anchor, 312, 406)
                target = box(anchor, 258, 393)
                prop = box(anchor, 309, 145)
                return
            case .onTop:
                hero = box(1000-anchor, 308, 406)
                target = box(anchor, 349, 345)
                prop = box(anchor, frame.step.word == "leaf" ? 232 : 228, 189)
                return
            case .shower:
                hero = box(1000-anchor, 316, 380)
                target = box(anchor, 159, 241)
                prop = box(anchor, 397, 248)
                return
            case .aboard:
                hero = box(1000-anchor, 308, 406)
                let flying = frame.direction.airborne
                target = box(anchor, flying ? 330 : 345, 377)
                prop = box(anchor+72, flying ? 219 : 295, 158)
                return
            case .separate: break
            }
            if frame.direction.book && !frame.direction.floating {
                let lift: CGFloat = frame.direction.airborne ? -114 : 0
                switch frame.scene.layout {
                case 1:
                    hero = box(728, 303, 451)
                    prop = box(136, 284, 207)
                    target = box(346 + shift, 359 + lift, 323)
                case 2:
                    hero = box(196, 321, 330)
                    prop = box(837, 300, 243)
                    target = box(518 + shift, 369 + lift, 360)
                case 3:
                    hero = box(774, 324, 363)
                    prop = box(477, 298, 236)
                    target = box(214 + shift, 357 + lift, 316)
                default:
                    hero = box(223, 310, 421)
                    prop = box(844, 275, 233)
                    target = box(583 + shift, 349 + lift, 335)
                }
                return
            }
            switch frame.scene.layout {
            case 1:
                hero = box(744, 302, 450)
                prop = box(230, 266, 332)
                target = box(424 + shift, 432, 232)
            case 2:
                hero = box(211, 350, 325)
                prop = box(788, 185, 285)
                target = box(552 + shift, 378, 302)
            case 3:
                hero = box(764, 351, 362)
                prop = box(398, 380, 288)
                target = box(242 + shift, 166, 258)
            default:
                hero = box(243, 319, 384)
                prop = box(757, 341, 337)
                target = box(522 + shift, 161, 245)
            }
        }

        func prepare(_ c: CGContext, size: CGSize) {
            let unit = size.width / rect.width
            c.scaleBy(x: unit, y: unit)
            c.translateBy(x: -rect.minX, y: -rect.minY)
            c.clip(to: rect)
            c.interpolationQuality = .high
        }
    }

    /// Render a single screen-independent raster for embedding in the PDF.
    /// Never embed the full word atlas or the entire image resource folder.
    func image(width: Int = 1200, height: Int = 720) -> CGImage? {
        guard width > 0, height > 0, width <= 2400, height <= 2400,
              let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        bitmap.translateBy(x: 0, y: CGFloat(height))
        bitmap.scaleBy(x: 1, y: -1)
        let size = CGSize(width: width, height: height)
        paint(bitmap, size: size)
        air(bitmap, size: size, time: 0)
        return bitmap.makeImage()
    }

    func paint(_ c: CGContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let stage = Stage(frame: self, size: size)
        c.saveGState()
        defer { c.restoreGState() }
        stage.prepare(c, size: size)
        backdrop(c, stage.rect)
        dress(c, stage)
        trail(c, stage)
        // Contact matters. Draw what supports the other character first.
        switch direction.arrangement {
        case .seated:
            drawProp(c, stage.prop)
            drawTarget(c, stage.target)
            drawHero(c, stage.hero)
        case .onTop, .moonInRing:
            drawHero(c, stage.hero)
            drawTarget(c, stage.target)
            Self.stamp(c, StudioIllustrationDirection.image(direction.prop), stage.prop)
        case .aboard:
            drawHero(c, stage.hero)
            Self.stamp(c, StudioIllustrationDirection.image(direction.prop), stage.prop)
            drawTarget(c, stage.target)
        default:
            drawProp(c, stage.prop)
            drawHero(c, stage.hero)
            drawTarget(c, stage.target)
        }
        foreground(c, stage)
    }

    private func backdrop(_ c: CGContext, _ rect: CGRect) {
        c.setFillColor(Self.ink(0xAEE6E5))
        c.fill(rect)
        if let image = Art.landscape(direction.world) {
            let scale = max(rect.width / CGFloat(image.width), rect.height / CGFloat(image.height))
                * (1 + CGFloat(scene.key % 21) / 100)
            let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
            let dx = (rect.width - w) * CGFloat(scene.key % 7) / 6
            let dy = (rect.height - h) * CGFloat(4 + scene.key % 5) / 8
            Self.draw(c, image, CGRect(x: rect.minX + dx, y: rect.minY + dy, width: w, height: h),
                      flipped: scene.key.isMultiple(of: 2))
        }
        let top: CGColor, base: CGColor
        switch direction.weather {
        case "rain": top = Self.ink(0x183E75, 0.64); base = Self.ink(0x5296A8, 0.2)
        case "snow": top = Self.ink(0x4587CA, 0.46); base = Self.ink(0xE5F7FF, 0.48)
        case "stars": top = Self.ink(0x141752, 0.93); base = Self.ink(0x3C2F7B, 0.34)
        case "mist": top = Self.ink(0xA6D9E9, 0.32); base = Self.ink(0xF2FCF9, 0.54)
        case "sunset": top = Self.ink(0x95417D, 0.64); base = Self.ink(0xFFB245, 0.22)
        default: top = Self.ink(colors[1], 0.08); base = Self.ink(0xFFEFCF, 0.02)
        }
        Self.wash(c, rect, top, base)
        if direction.weather == "sunset" {
            Self.glow(c, center: CGPoint(x: scene.key.isMultiple(of: 2) ? 140 : 860, y: 103),
                      radius: 365, color: 0xFFE37D, opacity: 0.94)
        }
        if direction.weather == "mist" || direction.weather == "rain" || direction.weather == "snow" {
            c.saveGState()
            c.setAlpha(direction.weather == "rain" ? 0.32 : 0.58)
            for i in 0..<3 {
                let x = rect.minX + rect.width * (CGFloat(i) - 0.34) / 2.4
                Self.stamp(c, Art.accent(.cloud), CGRect(x: x, y: rect.minY - 125, width: rect.width * 0.55, height: 210))
            }
            c.restoreGState()
        }
        Self.wash(c, CGRect(x: rect.minX, y: 365, width: rect.width, height: rect.maxY-365),
                  Self.ink(colors[6], 0), Self.ink(colors[6], 0.30))
    }

    private func trail(_ c: CGContext, _ stage: Stage) {
        guard direction.arrangement == .separate, (direction.floating || direction.airborne),
              scene.layout == 0 || scene.layout == 3 else { return }
        let target = CGPoint(x: stage.target.midX, y: stage.target.midY)
        let side: CGFloat = scene.layout == 0 ? 1 : -1
        let path = CGMutablePath()
        path.move(to: CGPoint(x: stage.hero.midX, y: stage.hero.midY + 30))
        path.addCurve(to: target, control1: CGPoint(x: stage.hero.midX + 310*side, y: 472),
                      control2: CGPoint(x: target.x + 134*side, y: 295))
        c.saveGState()
        c.addPath(path)
        c.setLineCap(.round)
        c.setLineWidth(7)
        c.setLineDash(phase: 0, lengths: [4, 18])
        c.setStrokeColor(Self.ink(0xFFFCD7, 0.92))
        c.strokePath()
        c.restoreGState()
    }

    private func drawHero(_ c: CGContext, _ box: CGRect) {
        let pose = celebrating ? "cheer" : direction.pose
        let center = CGPoint(x: box.midX, y: box.midY)
        Self.glow(c, center: center, radius: box.width * 0.76, color: 0xFFF6CF, opacity: 0.54)
        if pose == "peek" {
            // The peeking poses end at the paws. Give them an actual ledge.
            let mound = CGRect(x: box.minX - 66, y: box.maxY - 25, width: box.width + 132, height: 166)
            Self.stamp(c, Art.accent(ledge), mound)
        } else {
            Self.shadow(c, box, fraction: 0.60, inset: 0.065)
        }
        Self.stamp(c, Art.buddy(buddy, pose: pose), box, flipped: box.midX > 500, grounded: pose == "peek")
        if pose == "run" && buddy != "fox" {
            for i in 0..<4 {
                let radius = CGFloat(15 - i*3)
                let x = box.midX + (i.isMultiple(of: 2) ? -1 : 1) * (box.width/5 + CGFloat(i*9))
                let y = box.maxY - CGFloat(i*2)
                c.setFillColor(Self.ink(0xFFF5D0, 0.75))
                c.fillEllipse(in: CGRect(x: x-radius, y: y-radius, width: 2*radius, height: 2*radius))
            }
        }
    }

    private func drawProp(_ c: CGContext, _ box: CGRect) {
        let motif = direction.prop
        let flying = ["rocket", "plane", "butterfly", "kite", "jet", "planet", "balloon", "moon", "cloud", "rain", "bee"].contains(motif)
            || (direction.book && step.text.lowercased().contains(motif + " flew"))
        let afloat = ["boat", "sub", "fish"].contains(motif)
        var area = box
        if direction.book && step.text.lowercased().contains(motif + " flew") {
            area.origin.y = 43
            Self.stamp(c, Art.accent(.cloud), area.insetBy(dx: -62, dy: -4).offsetBy(dx: 0, dy: 29))
        } else if direction.book && direction.airborne && direction.motion == .flight && !flying {
            area.origin.y = 24
            Self.stamp(c, Art.accent(.cloud), area.insetBy(dx: -62, dy: -4).offsetBy(dx: 0, dy: area.height*0.47))
        }
        if scene.layout == 2 && direction.floating && !flying {
            let platform = CGRect(x: box.minX - 46, y: box.maxY - 75, width: box.width + 92, height: 138)
            Self.stamp(c, Art.accent(.cloud), platform)
            area = area.insetBy(dx: 18, dy: 18)
        } else if !flying {
            Self.shadow(c, box, fraction: 0.74)
        }
        if afloat && direction.world != "sea" && !(scene.layout == 2 && direction.floating) {
            c.setFillColor(Self.ink(0x68D8EA, 0.78))
            c.fillEllipse(in: CGRect(x: box.minX - 16, y: box.maxY-60, width: box.width+32, height: 74))
            c.setStrokeColor(Self.ink(0xF7FFFD, 0.88))
            c.setLineWidth(4)
            c.strokeEllipse(in: CGRect(x: box.minX, y: box.maxY-51, width: box.width, height: 54))
        }
        let image = StudioIllustrationDirection.image(motif)
        if let image {
            let flip = ["dino", "train", "fish"].contains(motif) && area.midX > 500
            let drop: CGFloat = motif == "unicorn" ? area.height*0.035 : 0
            Self.stamp(c, image, area.offsetBy(dx: 0, dy: drop), flipped: flip, grounded: !flying)
        } else {
            Self.picture(c, motif, in: area, colors: colors)
        }
    }

    private func drawTarget(_ c: CGContext, _ box: CGRect) {
        if !direction.floating {
            let center = CGPoint(x: box.midX, y: box.midY)
            Self.glow(c, center: center, radius: box.width*0.76, color: 0xFFF9CE, opacity: 0.65)
            if !direction.airborne { Self.shadow(c, box, fraction: 0.78) }
            Self.stamp(c, Art.word(step.word), box, grounded: !direction.airborne)
            return
        }
        // A glass memory bubble holds the exact picture for this page's word.
        let center = CGPoint(x: box.midX, y: box.midY)
        Self.glow(c, center: center, radius: box.width * 0.84, color: colors[5], opacity: 0.79)
        c.setFillColor(Self.ink(0xFFFFF5, 0.82))
        c.fillEllipse(in: box.insetBy(dx: 4, dy: 4))
        Self.stamp(c, Art.accent(.bubble), box)
        let inset = box.width * 0.135
        Self.stamp(c, Art.word(step.word), box.insetBy(dx: inset, dy: inset))
    }

    private var ledge: Art.Accent {
        switch direction.world {
        case "space", "sea", "sky", "snow", "candy": return .cloud
        default: return .moss
        }
    }

    private func foreground(_ c: CGContext, _ stage: Stage) {
        let rect = stage.rect
        let left: Art.Accent, right: Art.Accent
        switch direction.world {
        case "space": left = .moonRock; right = .moonRock
        case "sea", "beach": left = .rock; right = .rock
        case "candy": left = .blossom; right = .blossom
        case "snow": left = .snowball; right = .snowball
        case "mountain": left = .flower; right = .rock
        default: left = .flower; right = .moss
        }
        let dx = CGFloat(scene.key % 54)
        Self.stamp(c, Art.accent(left), CGRect(x: rect.minX - 103, y: rect.maxY - 106, width: 255+dx, height: 199))
        Self.stamp(c, Art.accent(right), CGRect(x: rect.maxX - 173, y: rect.maxY - 110, width: 273-dx, height: 186), flipped: true)
        if let detail = direction.detail, let image = StudioIllustrationDirection.image(detail) {
            let flight = ["planet", "star", "kite", "rain", "moon", "cloud", "parrot", "balloon", "feather"].contains(detail)
                || step.text.lowercased().contains(detail + " flew")
            let x: CGFloat = stage.hero.midX > 500 ? 117 : 880
            let size: CGFloat = flight ? 141 : 134
            let cell = CGRect(x: x-size/2, y: flight ? 38 : 551-size, width: size, height: size)
            if !flight { Self.shadow(c, cell, fraction: 0.8) }
            Self.stamp(c, image, cell, grounded: !flight)
        } else if (direction.world == "sea" || direction.world == "beach") && step.word != "shell" {
            Self.stamp(c, Art.word("shell"), CGRect(x: rect.maxX-172, y: rect.maxY-109, width: 119, height: 119))
        }
    }
}
#endif
