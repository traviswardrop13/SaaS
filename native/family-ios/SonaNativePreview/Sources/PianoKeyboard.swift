import SwiftUI

/// Paint over the original velvet stage. The four clear touch surfaces live
/// in PianoBoard, so the rings, banners and ebony key tops never steal taps.
struct PianoKeyboard: View {
    let roll: PianoRoll
    let reduceMotion: Bool

    private static let tiles = ["coral", "purple", "green", "blue", "gold"].map { name in
        NativeSetupArtworkLoader.image(path: "/assets/crafted/game/tile-" + name + ".webp").map { Image(uiImage: $0) }
    }
    private static let wood = NativeSetupArtworkLoader.image(path: "/assets/crafted/painted-wood-ivory.webp").map { Image(uiImage: $0) }
    private static let colors = [0xee786b, 0xb48bdd, 0x91bd65, 0x65bfe7, 0xf1c54d].map(NativeSetupArtworkStyle.color)
    private let color = NativeSetupArtworkStyle.color

    var body: some View {
        Canvas { ink, size in
            let layout = PianoRoll.Layout(size)
            paintKeys(ink, layout)
            for note in roll.notes.reversed() { paintNote(note, ink, layout) }
            for effect in roll.effects { paintEffect(effect, ink, layout) }
        }
        .overlay(alignment: .top) {
            if roll.elapsed < 1.9 {
                songBanner
                    .padding(.top, 174)
            } else if let flash = roll.flash {
                Text(flash.text)
                    .font(.system(size: 29, weight: .heavy, design: .rounded))
                    .foregroundStyle(color(0xfff0a3))
                    .shadow(color: color(0x3a244a), radius: 0, y: 3)
                    .opacity(min(1, (0.75 - roll.elapsed + flash.time) * 6))
                    .scaleEffect(reduceMotion ? 1 : 1 + 0.15 * max(0, 1 - 5 * (roll.elapsed - flash.time)))
                    .padding(.top, 174)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var songBanner: some View {
        let time = roll.elapsed
        let spring = 1 - 0.25 * exp(-9 * time) * cos(15 * time)
        return VStack(spacing: 3) {
            Text(roll.song.finale ? "Grand finale!" : "Song \(roll.stageNumber)")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(color(0x644090))
            Text(roll.song.title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(color(0x786959))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 22)
        .background(color(0xfffbf0), in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: color(0x301542).opacity(0.4), radius: 7, y: 4)
        .scaleEffect(reduceMotion ? 1 : spring)
        .opacity(min(1, (1.9 - time) * 4))
    }

    private func paintKeys(_ ink: GraphicsContext, _ board: PianoRoll.Layout) {
        let y = board.keysY, width = board.laneWidth
        for lane in 0..<4 {
            let x = Double(lane) * width
            let tint = lane.isMultiple(of: 2) ? color(0x100a2a).opacity(0.025) : color(0xfff8ed).opacity(0.012)
            ink.fill(Path(CGRect(x: x, y: 0, width: width, height: y)), with: .color(tint))
            if lane > 0 {
                ink.fill(Path(CGRect(x: x - 0.7, y: 58, width: 1.4, height: y - 58)), with: .color(color(0xe9d4fc).opacity(0.11)))
            }
        }
        ink.fill(Path(CGRect(x: 0, y: y - 7, width: board.width, height: board.height - y + 7)), with: .color(color(0x3c2456)))
        for lane in 0..<4 {
            let glow = max(0, 1 - (roll.elapsed - roll.glowAt[lane]) / 0.42)
            let top = y - 10 + (reduceMotion ? 0 : glow * 3)
            let face = CGRect(x: Double(lane) * width + 3, y: top, width: width - 6, height: board.height - top - 13)
            ink.fill(Path(roundedRect: face.offsetBy(dx: 0, dy: 13), cornerRadius: 11), with: .color(color(0xba996e)))
            key(ink, face, radius: 11, depth: 9, edge: 0xbba076, tint: 0xfff9e8, glow: glow)
            if glow > 0 { halo(ink, x: face.midX, y: y - 5, width: face.width, intensity: glow) }
        }
        for lane in 1..<4 {
            let face = CGRect(x: Double(lane) * width - width * 0.17, y: y - 11, width: width * 0.34, height: 53)
            key(ink, face, radius: 5, depth: 5, edge: 0x191526, tint: 0x302943, glow: 0)
            ink.fill(Path(roundedRect: face.insetBy(dx: 3, dy: 6), cornerRadius: 3), with: .color(color(0xe6d4f4).opacity(0.13)))
        }
    }

    private func key(_ ink: GraphicsContext, _ face: CGRect, radius: Double, depth: Double,
                     edge: UInt32, tint: UInt32, glow: Double) {
        let shape = Path(roundedRect: face, cornerRadius: radius)
        ink.fill(Path(roundedRect: face.offsetBy(dx: 0, dy: depth), cornerRadius: radius), with: .color(color(edge)))
        ink.fill(shape, with: .color(color(tint)))
        if let wood = Self.wood {
            var grain = ink
            grain.clip(to: shape)
            grain.blendMode = .multiply
            grain.draw(wood, in: face)
        }
        if glow > 0 { ink.fill(shape, with: .color(color(0xffcd4f).opacity(glow * 0.9))) }
        let shade = Gradient(colors: [color(0xffffe7).opacity(0.2), .clear, color(0x38192d).opacity(0.14)])
        ink.fill(shape, with: .linearGradient(shade, startPoint: face.origin, endPoint: CGPoint(x: face.maxX, y: face.maxY)))
        ink.stroke(Path(roundedRect: face.insetBy(dx: 2, dy: 2), cornerRadius: radius - 2),
                   with: .color(color(0xfffce3).opacity(0.72)), lineWidth: 1.4)
    }

    private var pulse: Double { reduceMotion ? 0 : sin(roll.elapsed / 0.18) }

    private func halo(_ ink: GraphicsContext, x: Double, y: Double, width: Double, intensity: Double) {
        let center = CGPoint(x: x, y: y)
        let light = Gradient(colors: [color(0xffe07a).opacity(intensity), color(0xffbe25).opacity(intensity * 0.36), .clear])
        let area = CGRect(x: x - width, y: y - width, width: 2 * width, height: 2 * width)
        ink.fill(Path(area), with: .radialGradient(light, center: center, startRadius: 0, endRadius: width))
        let h = 9 + 3 * pulse
        let ring = CGRect(x: x - width * 0.45, y: y - h, width: width * 0.9, height: 2 * h)
        ink.stroke(Path(ellipseIn: ring), with: .color(color(0xffeba0).opacity(intensity)), lineWidth: 2.5)
    }

    private func paintNote(_ note: PianoRoll.Note, _ ink: GraphicsContext, _ board: PianoRoll.Layout) {
        let shake = !reduceMotion && roll.elapsed - roll.wrongAt < 0.18 ? 4 * sin(roll.elapsed / 0.014) : 0
        let rect = board.rect(note).offsetBy(dx: shake, dy: 0)
        if note.atRest { halo(ink, x: rect.midX, y: board.keysY - 5, width: rect.width * 1.2, intensity: 0.65 + 0.2 * pulse) }
        let index = note.gold ? 4 : note.lane
        if let image = Self.tiles[index] {
            ink.draw(image, in: rect)
        } else {
            ink.fill(Path(roundedRect: rect, cornerRadius: rect.width * 0.3), with: .color(Self.colors[index]))
            ink.draw(Text("♫").font(.system(size: rect.width * 0.64)).foregroundColor(.white),
                     at: CGPoint(x: rect.midX, y: rect.midY))
        }
        if note.atRest {
            let outline = Path(roundedRect: rect.insetBy(dx: -2, dy: -2), cornerRadius: rect.width * 0.3 + 2)
            ink.stroke(outline, with: .color(color(0xffeda9).opacity(0.7 + 0.2 * pulse)), lineWidth: 3)
            let tap = Text(note.star ? "★ Tap!" : "Tap!").font(.system(size: 17, weight: .heavy, design: .rounded))
            ink.draw(tap.foregroundColor(color(0xfff6db)), at: CGPoint(x: rect.midX, y: rect.minY - 18))
        }
    }

    private func paintEffect(_ effect: PianoRoll.Effect, _ ink: GraphicsContext, _ board: PianoRoll.Layout) {
        let age = roll.elapsed - effect.time
        let note = effect.note
        let rect = board.rect(note)
        guard effect.hit else {
            if age < 0.28, let image = Self.tiles[note.gold ? 4 : note.lane] {
                var fade = ink
                fade.opacity = (1 - age / 0.28) * 0.45
                fade.draw(image, in: rect.offsetBy(dx: 0, dy: age * (board.keysY + 90) / roll.song.fall))
            }
            return
        }
        guard !reduceMotion else { return }
        if age * 600 < rect.height {
            let glint = rect.insetBy(dx: 0, dy: age * 300)
            ink.fill(Path(roundedRect: glint, cornerRadius: min(glint.height / 2, rect.width * 0.3)), with: .color(color(0xfff4d3)))
        }
        let finale = roll.song.finale
        let count = finale ? 22 : note.gold ? 16 : 8
        let life = max(0, 1 - age * 1.5), frame = age * 60
        let y = finale ? rect.minY : board.keysY - 10
        for i in 0..<count {
            // A fixed radial spread keeps each spark on its own ballistic path.
            let angle = Double(i) * 2.4 + effect.time
            let velocity = (finale ? 3.0 : 2.0) + Double(i * 7 % 11) * (finale ? 0.5 : 0.3)
            let dx = frame * cos(angle) * velocity
            let dy = frame * (sin(angle) * velocity - (finale ? 4 : 2)) + 0.06 * frame * frame
            var spark = ink
            spark.opacity = life
            spark.translateBy(x: rect.midX + dx, y: y + dy)
            spark.rotate(by: .radians(life * 2))
            let size = 3 + 3 * life
            spark.scaleBy(x: size, y: size)
            let tint = note.gold ? color(0xffd21c) : Self.colors[finale ? i % 4 : note.lane]
            spark.fill(Self.spark, with: .color(tint))
        }
    }

    private static let spark = Path { star in
        star.move(to: CGPoint(x: 0, y: -1))
        star.addQuadCurve(to: CGPoint(x: 1, y: 0), control: CGPoint(x: 0.25, y: -0.25))
        star.addQuadCurve(to: CGPoint(x: 0, y: 1), control: CGPoint(x: 0.25, y: 0.25))
        star.addQuadCurve(to: CGPoint(x: -1, y: 0), control: CGPoint(x: -0.25, y: 0.25))
        star.addQuadCurve(to: CGPoint(x: 0, y: -1), control: CGPoint(x: -0.25, y: -0.25))
    }
}
