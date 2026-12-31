import SwiftUI
import Combine
import UIKit
import AVFoundation

private struct NativeDinoCollectionKey: EnvironmentKey { static let defaultValue: NativeDinoCollectionAccess? = nil }
extension EnvironmentValues {
    var dinoCollectionAccess: NativeDinoCollectionAccess? {
        get { self[NativeDinoCollectionKey.self] }
        set { self[NativeDinoCollectionKey.self] = newValue }
    }
}

struct NativeDinoDigRound: View {
    let onComplete: () -> Void
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.willPlayArcadeGameAudio) private var allowAudio
    @Environment(\.arcadeRoundContext) private var arcadeRound
    @Environment(\.dinoCollectionAccess) private var access
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motor: NativeDinoDig?
    @Environment(\.arcadeBuddy) private var buddy
    @State private var buddyArt: [String: UIImage] = [:]
    @State private var lastRub = -1.0
    @State private var failed = false
    @State private var saved = false
    @State private var didComplete = false
    @State private var lastTick: TimeInterval?
    @State private var roundID = UUID()
    @State private var audio = NativeDinoEffects()
    private let clock = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()
    private var active: Bool { scenePhase == .active && power.speed > 0 && !didComplete }
    private var powered: Bool { active && power.slowing }
    var body: some View {
        Group {
            if let motor {
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Text(motor.phase == .awake || motor.phase == .complete ? "You found \(motor.dino.a) \(motor.dino.name)!" : motor.dino.name)
                            .font(.system(.headline, design: .rounded).weight(.heavy))
                            .accessibilityIdentifier("dino-name")
                        Spacer(minLength: 2)
                        VStack(spacing: 3) {
                            Text("Bones  \(motor.bonesDiscovered) / \(motor.dino.bones.count)")
                                .font(.system(.subheadline, design: .rounded).weight(.heavy))
                                .monospacedDigit()
                            HStack(spacing: 3) {
                                ForEach(motor.dino.bones.indices, id: \.self) { index in
                                    Capsule().fill(index < motor.bonesDiscovered ? SonaPalette.teal : Color.brown.opacity(0.22))
                                        .frame(width: 9, height: 6)
                                }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(motor.bonesDiscovered) of \(motor.dino.bones.count) bones found")
                        .accessibilityIdentifier("dino-bones-found")
                    }
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(.white.opacity(0.9), in: Capsule())
                    ArcadeBannerSlot()
                    excavation(motor)
                    NativeDinoCollectionRow(catalog: motor.catalog, collection: motor.collection)
                        .frame(height: 42)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 16))
                    Label(status(motor), systemImage: powered ? "sparkles" : "paintbrush.fill")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(powered ? Color.yellow.opacity(0.94) : .white.opacity(0.92), in: Capsule())
                }
            } else if failed {
                VStack(spacing: 12) { Text("Sona couldn’t open the dig."); Button("Try again") { roundID = UUID() } }
            } else { ProgressView("Opening the dig") }
        }
        .task(id: roundID) { await load() }
        .task(id: buddy) {
            var art: [String: UIImage] = [:]
            for pose in ["rest", "cheer"] {
                art[pose] = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/buddy-\(buddy)-\(pose).webp")
                guard !Task.isCancelled else { return }
            }
            buddyArt = art
        }
        .onReceive(clock) { _ in tick() }
        .preference(key: NativeArcadePowerBoardPreference.self, value: NativeArcadePowerBoard(
            playing: motor?.hasDug == true && !didComplete, eligible: motor?.phase == .ready, score: motor?.found ?? 0))
        .onChange(of: active) { isActive in
            lastTick = nil
            if !isActive { motor?.endStroke(); audio.stop() }
        }
        .onDisappear { lastTick = nil; audio.stop() }
    }
    private func excavation(_ motor: NativeDinoDig) -> some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, geometry.size.height * 1.08)
            let drawSize = CGSize(width: width, height: min(geometry.size.height, width * 1.48))
            Canvas { context, size in
                NativeDinoDrawing.scene(motor, context: context, size: size, reduceMotion: reduceMotion, powered: powered, strength: power.boostStrength)
            }
                .overlay { partners(motor, size: drawSize) }
                .overlay { discovery(motor, size: drawSize) }
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.9), lineWidth: 4) }
                .shadow(color: .brown.opacity(0.32), radius: 5, y: 5)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3).onChanged { value in
                    guard active, access?.isCurrent() != false, motor.phase == .ready else { return }
                    let beginsStroke = self.motor?.brushCenter == nil
                    self.motor?.rub(at: value.location, powered: powered, strength: power.boostStrength)
                    if beginsStroke, self.motor?.brushCenter != nil, motor.clock - lastRub >= 0.65 {
                        lastRub = motor.clock
                        play("brush")
                    }
                }.onEnded { _ in self.motor?.endStroke() })
                .frame(width: drawSize.width, height: drawSize.height)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                .onAppear { self.motor?.resize(drawSize) }
                .onChange(of: drawSize) { self.motor?.resize($0) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("A sandy dig site with the outline of \(motor.dino.a) \(motor.dino.name) skeleton")
                .accessibilityValue("\(motor.bonesDiscovered) of \(motor.dino.bones.count) bones found")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Double tap to sweep the sand.")
                .accessibilityAction { brush() }
                .accessibilityAction(named: "Sweep sand", brush)
                .accessibilityIdentifier("dino-sand")
        }
    }

    @ViewBuilder
    private func discovery(_ motor: NativeDinoDig, size: CGSize) -> some View {
        if motor.phase == .found || motor.phase == .flying || motor.phase == .placed {
            let arriving = motor.phase == .found && !reduceMotion
            let progress = arriving ? min(1, motor.phaseProgress * 2.3) : 1
            Label("Found!", systemImage: "sparkles")
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(SonaPalette.teal, in: Capsule())
                .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
                .shadow(color: .brown.opacity(0.3), radius: 3, y: 3)
                .scaleEffect(0.78 + 0.22 * progress + 0.19 * sin(.pi * progress))
                .position(x: size.width / 2, y: size.height * 0.48)
                .allowsHitTesting(false)
                .accessibilityIdentifier("dino-found")
        }
    }

    private func partners(_ motor: NativeDinoDig, size: CGSize) -> some View {
        let excited = motor.phase == .placed || motor.phase == .awake
        let side = min(82, size.width * 0.155)
        let jump = excited && !reduceMotion ? sin(motor.phaseProgress * .pi) * side * 0.32 : 0
        let cheering = motor.phase == .awake || motor.phase == .complete
        let row = cheering ? size.height * 0.39 : -size.height * 0.04
        return HStack {
            Group {
                if let friend = buddyArt[excited ? "cheer" : "rest"] {
                    Image(uiImage: friend).resizable().scaledToFit()
                } else {
                    Image("buddy-\(buddy)").resizable().scaledToFit().clipShape(Circle())
                }
            }
            .frame(width: side, height: side)
            .rotationEffect(.degrees(jump / 2))
            Spacer()
            Image(excited ? "echo-cheer" : "echo-welcome").resizable().scaledToFit()
                .frame(width: side, height: side)
                .rotationEffect(.degrees(-jump / 2))
        }
        .padding(.horizontal, size.width * 0.03)
        .shadow(color: .brown.opacity(0.38), radius: 3, y: 4)
        .offset(y: row - jump)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func load() async {
        failed = false; motor = nil; lastTick = nil; lastRub = -1; saved = false; didComplete = false
        do {
            let catalog = try NativeDinoCatalog.load()
            let collection = try await access?.load() ?? .empty
            guard !Task.isCancelled, access?.isCurrent() != false else { return }
            motor = NativeDinoDig(catalog: catalog, collection: collection, level: arcadeRound?.level ?? 1)
            motor?.earnBrush()
        } catch { if !Task.isCancelled { failed = true } }
    }
    private func play(_ clip: String) {
        #if os(iOS)
        guard active, !power.suppressesAudio else { return }
        audio.play(clip, volume: power.effectsVolume, allow: allowAudio)
        #endif
    }

    private func brush() {
        guard active, access?.isCurrent() != false, motor?.phase == .ready else { return }
        motor?.accessibleBrush(powered: powered, strength: power.boostStrength)
        play("brush")
    }

    private func tick() {
        // Start the first hint even when a child doesn't know where to rub.
        // Stop the clock once it's visible until a stroke starts the run.
        guard active, access?.isCurrent() != false, let scene = motor, scene.hasDug || !scene.glow else {
            lastTick = nil
            return
        }
        if scene.phase == .complete {
            guard saved else { return }
            didComplete = true
            audio.stop()
            onComplete()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = lastTick.map { now - $0 } ?? 0
        lastTick = now
        guard let event = motor?.advanceExcavation(seconds: dt) else { return }
        switch event {
        case .boneFound: play("pop")
        case .flying: play("whoosh")
        case .placed: play("clack")
        case .moveCompleted(let final):
            guard final, let completion = motor?.wake() else { return }
            play("roar")
            guard let access else { saved = true; return }
            let run = roundID
            let receipt = "\(run.uuidString)/dino/\(completion.dino.id)"
            Task { @MainActor in
                await access.save(completion.collection, receipt)
                guard access.isCurrent(), run == roundID else { return }
                saved = true
            }
        case .roundCompleted:
            // The next frame hands off after both the roar and the single save.
            break
        }
    }

    private func status(_ motor: NativeDinoDig) -> String {
        switch motor.phase {
        case .idle: return "Find the fossils!"
        case .ready: return powered ? "Sweep with your wide brush!" : "Rub the sand to dig!"
        case .found: return motor.currentBone?.shout ?? (motor.found == 7 ? "The skull!" : ["A bone!","Found one!","Look!"][motor.found % 3])
        case .flying, .placed: return "You found it!"
        case .awake, .complete: return "ROAR!"
        }
    }
}

struct NativeDinoCollectionRow: View {
    let catalog: NativeDinoCatalog
    let collection: NativeDinoCollection
    var body: some View {
        HStack(spacing: 5) {
            ForEach(catalog.dinos) { dino in
                NativeDinoPicture(dino: dino, found: collection.got.contains(dino.id))
                    .accessibilityLabel("\(dino.name), \(collection.got.contains(dino.id) ? "found" : "still to find")")
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("dino-collection")
    }
}
struct NativeDinoPicture: View {
    let dino: NativeDinoDefinition
    let found: Bool
    var body: some View {
        Canvas { context, size in
            let k = min((size.width - 8) / dino.box.w, (size.height - 8) / dino.box.h)
            NativeDinoDrawing.look(dino, found: found, context: context, scale: k,
                origin: .init(x: size.width / 2 - dino.box.x * k, y: size.height / 2 - dino.box.y * k))
        }
    }
}

private enum NativeDinoDrawing {
    private static let images = NSCache<NSString, UIImage>()
    static func image(_ name: String) -> UIImage? {
        if let cached = images.object(forKey: name as NSString) { return cached }
        let file = name + ".webp"
        guard let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "ArcadeDino") ?? Bundle.main.url(forResource: name, withExtension: "webp") else { return nil }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        images.setObject(image, forKey: name as NSString); return image
    }
    static func color(_ hex: String) -> Color {
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255)
    }
    static func outline(_ pts: [[Double]]) -> Path {
        guard let a = pts.last, let b = pts.first else { return Path() }
        func p(_ v: [Double]) -> CGPoint { .init(x: v[0], y: v[1]) }
        func sharp(_ v: [Double]) -> Bool { v.count > 2 && v[2] != 0 }
        var path = Path()
        if sharp(a) { path.move(to: p(a)) } else if sharp(b) { path.move(to: p(b)) }
        else { path.move(to: .init(x: (a[0]+b[0])/2, y: (a[1]+b[1])/2)) }
        for i in pts.indices {
            let v = pts[i], next = pts[(i+1) % pts.count]
            if sharp(v) { path.addLine(to: p(v)) }
            else if sharp(next) { path.addQuadCurve(to: p(next), control: p(v)) }
            else { path.addQuadCurve(to: .init(x: (v[0]+next[0])/2, y: (v[1]+next[1])/2), control: p(v)) }
        }
        path.closeSubpath(); return path
    }
    static func part(_ part: NativeDinoPart) -> Path {
        switch part.geometry {
        case .outline(let pts): return outline(pts)
        case .ellipse(let n):
            guard n.count >= 4 else { return Path() }
            let transform = CGAffineTransform(translationX: n[0], y: n[1]).rotated(by: n.count > 4 ? n[4] : 0)
            return Path(ellipseIn: .init(x: -n[2], y: -n[3], width: n[2]*2, height: n[3]*2)).applying(transform)
        case .curve(let pts):
            var path = Path(); if pts.count == 3 { path.move(to: .init(x: pts[0][0], y: pts[0][1])); path.addQuadCurve(to: .init(x: pts[2][0], y: pts[2][1]), control: .init(x: pts[1][0], y: pts[1][1])) }; return path
        }
    }
    static func bone(_ bone: NativeDinoDefinition.Bone, context: GraphicsContext, origin: CGPoint, scale: Double, ghost: Bool, rotation: Double = 0) {
        let t = CGAffineTransform(translationX: origin.x, y: origin.y).rotated(by: rotation).scaledBy(x: scale, y: scale)
        var path = Path(); bone.parts.forEach { path.addPath(part($0)) }; path = path.applying(t)
        if ghost {
            context.fill(path, with: .color(color("#FFF8EC").opacity(0.48)))
            context.stroke(path, with: .color(color("#704226").opacity(0.88)), style: StrokeStyle(lineWidth: 2, dash: [4,5]))
        } else {
            context.fill(path, with: .color(color("#FFF8EC")))
            context.stroke(path, with: .color(color("#B9A27E")), style: StrokeStyle(lineWidth: max(1.5,2.2*scale),lineJoin: .round))
            for mark in bone.marks ?? [] {
                let path = part(mark).applying(t)
                switch mark.geometry { case .curve: context.stroke(path, with: .color(color("#8A6F4E")), lineWidth: max(1.2,1.8*scale)); default: context.fill(path, with: .color(color("#6E5434"))) }
            }
        }
    }
    static func look(_ dino: NativeDinoDefinition, found: Bool, context: GraphicsContext, scale: Double, origin: CGPoint) {
        if found, let image = image("dino-" + dino.id) {
            let k = min(dino.box.w / image.size.width, dino.box.h / image.size.height) * scale
            let w = image.size.width*k, h = image.size.height*k
            context.draw(Image(uiImage: image), in: .init(x: origin.x+dino.box.x*scale-w/2, y: origin.y+(dino.box.y+dino.box.h/2)*scale-h, width: w, height: h)); return
        }
        let t = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
        for layer in dino.look where found || (layer.hush != 1 && layer.as != "white" && layer.as != "light") {
            let path = outline(layer.pts).applying(t)
            let fill: String
            switch layer.as { case "white": fill = "#FFFFFF"; case "bone": fill = "#F6E7CB"; case "accent": fill = dino.accent ?? dino.fill; case "light": fill = dino.light ?? dino.fill; case "far": fill = dino.far; default: fill = dino.fill }
            context.fill(path, with: .color(found ? color(fill) : color("#FFF4DF")))
            context.stroke(path, with: .color(found ? color(dino.edge) : color("#A07C58")), style: StrokeStyle(lineWidth: max(1.5,scale*3),lineJoin: .round,dash: found ? [] : [6,4]))
        }
        if found {
            let eye = CGRect(x: origin.x+(dino.eye[0]-3.6)*scale,y:origin.y+(dino.eye[1]-3.6)*scale,width:7.2*scale,height:7.2*scale)
            context.fill(Path(ellipseIn: eye),with:.color(color("#2D3642")))
        }
    }
    // Keep the final find on the same dig site. The skeleton dissolves into
    // the collected dinosaur, then the animal bounds toward the foreground.
    static func awake(_ m: NativeDinoDig, context: GraphicsContext, reduceMotion: Bool) {
        let t = min(1, (m.clock - m.phaseAt) / 0.78)
        let emerge = reduceMotion ? 1 : t * t * (3 - 2 * t)
        let box = m.dino.box
        let w = m.size.width, h = m.size.height
        let scale = min(w * 0.84 / box.w, h * 0.72 / box.h)
        let k = m.boardScale + (scale - m.boardScale) * emerge
        let x = m.boardOrigin.x + (w / 2 - box.x * scale - m.boardOrigin.x) * emerge
        let y = m.boardOrigin.y + (h * 0.50 - box.y * scale - m.boardOrigin.y) * emerge
        let lift = reduceMotion ? 0 : sin(t * .pi) * h * 0.09
        var body = context
        body.opacity = min(1, t * 2.2)
        let glow = Path(CGRect(origin: .zero, size: m.size))
        body.fill(glow, with: .radialGradient(Gradient(colors: [color("#FFFBCD").opacity(0.9), .clear]),
                  center: CGPoint(x: w / 2, y: h * 0.42), startRadius: w * 0.1, endRadius: w * 0.61))
        let shadow = CGRect(x: w * 0.26, y: y + (box.y + box.h / 2) * k - 6, width: w * 0.48, height: 12)
        body.fill(Path(ellipseIn: shadow), with: .color(color("#633618").opacity(0.21)))
        look(m.dino, found: true, context: body, scale: k, origin: CGPoint(x: x, y: y - lift))
        for i in 0..<9 {
            let angle = Double(i) * 2 * .pi / 9
            let r = reduceMotion ? 0.43 : 0.35 + t * 0.08
            let side = w * (i.isMultiple(of: 2) ? 0.074 : 0.048)
            let point = CGPoint(x: w * (0.5 + r * cos(angle)), y: h * (0.45 + 0.33 * sin(angle)))
            var sparkle = body.resolve(Image(systemName: "sparkle"))
            sparkle.shading = .color(color("#FFFBDD"))
            body.draw(sparkle, in: CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
        }
    }

    static func scene(_ m: NativeDinoDig, context: GraphicsContext, size: CGSize, reduceMotion: Bool, powered: Bool, strength: Double) {
        if let site = image("dino-site") {
            let k = max(size.width/site.size.width,size.height/site.size.height)
            context.draw(Image(uiImage: site),in:.init(x:(size.width-site.size.width*k)/2,y:0,width:site.size.width*k,height:site.size.height*k))
        } else { context.fill(Path(CGRect(origin:.zero,size:size)),with:.color(color("#FFE2B8"))) }
        let revealed = m.phase == .awake || m.phase == .complete
        let fade = revealed ? min(1, (m.clock - m.phaseAt) / 0.42) : 0
        for i in m.dino.bones.indices where !(m.phase == .flying && i == m.found) {
            let b=m.dino.bones[i]; var c=context
            c.opacity = 1 - fade
            bone(b,context:c,origin:.init(x:m.boardOrigin.x+b.at[0]*m.boardScale,y:m.boardOrigin.y+b.at[1]*m.boardScale),scale:m.boardScale*(b.size ?? 1),ghost:i>=m.found,rotation:b.rot ?? 0)
        }
        if revealed {
            awake(m, context: context, reduceMotion: reduceMotion)
            return
        }
        let pit=m.pit; var dig=context; dig.clip(to:Path(roundedRect:pit,cornerRadius:22))
        dig.fill(Path(pit),with:.color(color("#B97A45")))
        if let soil=image("dino-soil") { dig.draw(Image(uiImage:soil),in:pit) }
        if let b=m.currentBone, m.phase == .ready || m.phase == .found { bone(b,context:dig,origin:m.boneOrigin,scale:m.boneScale,ghost:false) }
        if m.phase == .ready || m.phase == .found {
            // Paint a single sand surface. Overlapping round cutouts feather
            // the edge of a stroke while the original motor owns coverage.
            var sand = dig
            let dx = pit.width / Double(NativeDinoDig.columns)
            let dy = pit.height / Double(NativeDinoDig.rows)
            var holes = Path()
            for cell in m.cleared {
                let x = pit.minX + Double(cell % NativeDinoDig.columns) * dx
                let y = pit.minY + Double(cell / NativeDinoDig.columns) * dy
                holes.addEllipse(in: CGRect(x: x - dx * 0.22, y: y - dy * 0.22, width: dx * 1.44, height: dy * 1.44))
            }
            if !holes.isEmpty { sand.clip(to: holes, options: .inverse) }
            if m.phase == .found { sand.opacity = 1 - m.phaseProgress }
            if let texture = image("dino-sand") { sand.draw(Image(uiImage: texture), in: pit) }
            else { sand.fill(Path(pit), with: .color(color("#EBC48A"))) }
            if m.phase == .ready, let fragment = m.currentBone {
                var hint = sand
                hint.opacity = m.glow ? 0.94 : 0.60
                bone(fragment, context: hint, origin: m.boneOrigin, scale: m.boneScale, ghost: true)
            }
            if !reduceMotion, let tip = m.brushCenter, m.phase == .ready {
                for i in 0..<14 {
                    let angle = Double(i) * 2.4
                    let age = (m.clock * 3.8 + Double(i) * 0.618).truncatingRemainder(dividingBy: 1)
                    let radius = m.brushRadius(powered: powered, strength: strength) + age * 18
                    let x = tip.x + cos(angle) * radius
                    let y = tip.y + sin(angle) * radius - 9 * sin(age * .pi)
                    let grain = Path(ellipseIn: CGRect(x: x, y: y, width: 3.5, height: 3.5))
                    dig.fill(grain, with: .color(color("#FFF1BD").opacity(1 - age)))
                }
            }
            if m.phase == .ready && (powered || m.brushCenter != nil || !m.hasDug) {
                // Leave the silhouette clear until the child touches it.
                let radius = m.brushRadius(powered: powered, strength: strength)
                let dockX = m.digRect.midX < pit.midX ? pit.maxX - radius - 9 : pit.minX + radius + 9
                let center = m.brushCenter ?? CGPoint(x: dockX, y: pit.midY)
                let disk = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                 width: radius * 2, height: radius * 2))
                dig.fill(disk, with: .color(.white.opacity(0.16)))
                dig.stroke(disk, with: .color(color("#12605A")), lineWidth: powered ? 5 : 2)
                if powered { dig.stroke(disk, with: .color(color("#FFF9AE")), lineWidth: 2.5) }
                if m.brushCenter == nil {
                    var icon = dig.resolve(Image(systemName: "paintbrush.fill"))
                    icon.shading = .color(color("#12605A"))
                    dig.draw(icon, in: CGRect(x: center.x - radius * 0.54, y: center.y - radius * 0.54,
                                               width: radius * 1.08, height: radius * 1.08))
                }
            }
        } else if m.phase == .idle {
            if let sand=image("dino-sand") { dig.draw(Image(uiImage:sand),in:pit) } else { dig.fill(Path(pit),with:.color(color("#EBC48A"))) }
        }
        context.stroke(Path(roundedRect:pit,cornerRadius:22),with:.color(color("#A8693A")),lineWidth:4)
        if m.glow { context.stroke(Path(ellipseIn:m.digRect.insetBy(dx:-6,dy:-8)),with:.color(.yellow),lineWidth:4) }
        if m.phase == .placed, m.found > 0, !reduceMotion {
            let bone = m.dino.bones[m.found - 1]
            let x = m.boardOrigin.x + bone.at[0] * m.boardScale
            let y = m.boardOrigin.y + bone.at[1] * m.boardScale
            let t = m.phaseProgress
            for i in 0..<12 {
                let angle = Double(i) * .pi / 6
                let radius = size.width * (0.07 + 0.15 * t)
                let center = CGPoint(x: x + radius * cos(angle), y: y + radius * sin(angle))
                var star = context.resolve(Image(systemName: "sparkle"))
                star.shading = .color(color("#FFF9AE").opacity(1 - t))
                context.draw(star, in: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
            }
        }
        if m.phase == .flying, let b=m.currentBone {
            let k=m.phaseProgress,e=reduceMotion ? 1:1-pow(1-k,3),target=CGPoint(x:m.boardOrigin.x+b.at[0]*m.boardScale,y:m.boardOrigin.y+b.at[1]*m.boardScale)
            let point=CGPoint(x:m.boneOrigin.x+(target.x-m.boneOrigin.x)*e,y:m.boneOrigin.y+(target.y-m.boneOrigin.y)*e-(reduceMotion ? 0:sin(k*Double.pi)*size.height*0.12))
            bone(b,context:context,origin:point,scale:m.boneScale+(m.boardScale*(b.size ?? 1)-m.boneScale)*e,ghost:false,rotation:(b.rot ?? 0)*e)
        }
    }
}

private final class NativeDinoEffects {
    private var player: AVAudioPlayer?
    @MainActor func play(_ name: String, volume: Float?, allow: @MainActor (TimeInterval) -> Bool) {
        guard let volume, volume.isFinite, volume > 0,
              let url = Bundle.main.url(forResource: "dino-" + name, withExtension: "wav", subdirectory: "ArcadeDino")
                  ?? Bundle.main.url(forResource: "dino-" + name, withExtension: "wav"),
              let sound = try? AVAudioPlayer(contentsOf: url), allow(sound.duration) else { return }
        // Keep the host's live microphone session. Never switch its category.
        stop()
        sound.volume = min(1, volume)
        if sound.play() { player = sound }
    }
    func stop() { player?.stop(); player = nil }
}
