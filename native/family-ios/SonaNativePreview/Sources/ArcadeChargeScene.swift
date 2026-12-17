import SwiftUI
#if os(iOS)
import UIKit
#endif

private extension NativeGame {
    var chargeScene: (image: String, action: String) {
        switch self {
        case .tiles: return ("piano-stage", "light the notes")
        case .sprint: return ("sprint-lane", "start the race")
        case .glide: return ("glide-countryside", "lift the balloon")
        case .rise: return ("game/rise-garden", "power the shield")
        case .dino: return ("game/dino-site", "uncover the brush")
        case .slice: return ("", "fill the basket")
        default: return ("moon-village", "play")
        }
    }
}

struct ArcadePracticeBackdrop: View {
    let game: NativeGame
    var body: some View {
        Group {
            if game == .slice {
                FruitOrchardBackdrop()
            } else {
                Rectangle().fill(NativeSetupArtworkStyle.color(game == .tiles ? 0x33286a : 0xf1e3c4))
                    .overlay {
                        if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(game.chargeScene.image).webp") {
                            if game == .sprint { Image(uiImage: image).resizable() }
                            else { Image(uiImage: image).resizable().scaledToFill() }
                        }
                    }.clipped()
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The turn controller owns all progress. The scene only visualizes accepted reps.
struct ArcadeChargeScene<Controls: View>: View {
    typealias Phase = GuidedPracticeController.Presentation
    let game: NativeGame
    let target: String
    let reps, total: Int
    let phase: Phase
    let status, echo: String
    let canReplay: Bool
    let close, pause: () -> Void
    let replay: (Bool) -> Void
    @ViewBuilder let controls: () -> Controls

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.arcadeBuddy) private var buddy
    @State private var bounce = false
    @State private var breathing = false
    private let color = NativeSetupArtworkStyle.color
    private var needsControls: Bool { [.quiet, .failure, .paused].contains(phase) }
    private var listening: Bool { phase == .listening }
    private var ready: Bool { phase == .launching || phase == .finished }
    private var earned: Int { min(max(reps, 0), total) }
    private var fraction: CGFloat { CGFloat(earned) / CGFloat(max(total, 1)) }
    private var pop: Animation? { reduced ? nil : .spring(response: 0.36, dampingFraction: 0.66) }

    private var caption: String {
        if ready { return "Here we go!" }
        if earned == total { return "Checking…" }
        if earned == 0 { return "\(total) times to \(game.chargeScene.action)!" }
        return "\(total - earned) more to \(game.chargeScene.action)!"
    }

    var body: some View {
        GeometryReader { geo in
            let small = geo.size.height < 635
            let width = max(1, min(geo.size.width - 28, 510))
            let height = min(width * 1.03, max(130, geo.size.height - (small ? 340 : 407)))
            ScrollView(showsIndicators: false) {
                VStack(spacing: small ? 10 : 15) {
                    header
                    bubble(small)
                    if needsControls {
                        progress
                        VStack(spacing: 12) { controls() }
                            .padding(18).frame(maxWidth: .infinity)
                            .background(color(0xfffaef), in: RoundedRectangle(cornerRadius: 24))
                    } else {
                        Spacer(minLength: 0)
                        artwork(width: width, height: height)
                            .frame(width: width, height: height)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                        Spacer(minLength: 0)
                        progress
                        microphone(small)
                    }
                }
                .frame(width: width)
                .padding(.vertical, small ? 7 : 14)
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
            }
        }
        .background { ArcadePracticeBackdrop(game: game) }
        .buttonStyle(SonaPressStyle())
        .multilineTextAlignment(.center)
        .foregroundStyle(color(0x392843))
        .onChange(of: earned) { value in
            guard value > 0 else { return }
            #if os(iOS)
            let haptic = UIImpactFeedbackGenerator(style: .light)
            haptic.impactOccurred(intensity: value == total ? 0.9 : 0.48)
            #endif
        }
        .task(id: earned) {
            guard earned > 0, !reduced else { bounce = false; return }
            bounce = true
            do { try await Task.sleep(nanoseconds: 410_000_000) } catch { return }
            bounce = false
        }
        .onChange(of: listening && !reduced) { active in
            if active {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { breathing = true }
            } else { breathing = false }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            roundButton("xmark", close)
                .accessibilityLabel("Back to games").accessibilityIdentifier("guided-close")
            Spacer(minLength: 0)
            Text(game.title)
                .font(.system(size: 21, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.68)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(color(0xfff9ed), in: Capsule())
                .shadow(color: color(0x493455).opacity(0.2), radius: 0, y: 3)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("practice-game-title")
            Spacer(minLength: 0)
            roundButton("pause.fill", pause)
                .accessibilityLabel("Pause practice")
                .disabled([.ready, .unavailable, .paused, .closed, .finished].contains(phase))
                .accessibilityIdentifier("guided-pause")
        }
    }

    private func roundButton(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .bold))
                .frame(width: 46, height: 46)
                .background(color(0xfff9ed), in: Circle())
                .compositingGroup().shadow(color: color(0xcbb694), radius: 0, y: 3)
        }
    }

    private func bubble(_ small: Bool) -> some View {
        let mascot: CGFloat = small ? 60 : 78
        return HStack(spacing: 6) {
            Button { replay(false) } label: {
                chargeArt(bounce ? "echo-cheer" : echo)
                    .frame(width: mascot, height: mascot)
                    .shadow(color: .black.opacity(0.13), radius: 4, y: 4)
                    .offset(y: bounce ? -6 : 0)
                    .rotationEffect(.degrees(bounce ? -6 : 0))
                    .animation(pop, value: bounce)
                    .contentShape(Rectangle())
            }
            .disabled(!canReplay)
            .accessibilityLabel("Hear again")
            .accessibilityIdentifier("guided-replay")
            VStack(spacing: 3) {
                if ready {
                    Text("Powered up!")
                        .font(.system(size: small ? 24 : 31, weight: .heavy, design: .rounded))
                        .foregroundStyle(color(0x007275))
                } else if earned == total {
                    Text(verbatim: target)
                        .font(.system(size: small ? 24 : 31, weight: .heavy, design: .rounded))
                } else {
                    (Text("Say ").font(.system(size: small ? 20 : 25, weight: .heavy, design: .rounded))
                        + Text(verbatim: target).foregroundColor(color(0xac3b0d))
                        .font(.system(size: target.count > 15 ? 25 : (small ? 35 : 42), weight: .heavy, design: .rounded)))
                        .minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("guided-target")
                }
                Text(caption)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                if needsControls {
                    Text(status).font(.headline).accessibilityIdentifier("guided-status")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(10)
        .background(LinearGradient(colors: [color(0xfffef8), color(0xfff7e5)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white, lineWidth: 3))
        .compositingGroup().shadow(color: color(0xb58d60).opacity(0.48), radius: 0, y: 4)
        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
    }

    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(0..<total, id: \.self) { i in
                ZStack {
                    Capsule().fill(i < earned ? color(0xffb935) : color(0x56456b))
                    if i < earned {
                        Capsule().fill(LinearGradient(colors: [color(0xffef87), color(0xffbe2e)], startPoint: .top, endPoint: .bottom))
                            .padding(.bottom, 3)
                        Image(systemName: "bolt.fill").font(.body.bold())
                            .foregroundStyle(color(0x913f16))
                    } else {
                        Image(systemName: "bolt").foregroundStyle(.white.opacity(0.74)).font(.body.bold())
                    }
                }
                .frame(maxWidth: 43, minHeight: 31)
                .scaleEffect(bounce && i == earned - 1 ? 1.18 : 1)
                .animation(pop, value: bounce)
            }
        }
        .padding(7)
        .background(color(0x2b2043), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 2))
        .shadow(color: .black.opacity(0.2), radius: 5, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(earned) of \(total) repetitions heard")
        .accessibilityIdentifier("guided-count")
    }

    private func microphone(_ small: Bool) -> some View {
        let lit = listening || ready
        return HStack(spacing: 5) {
            Button { replay(false) } label: {
                Label("Hear it", systemImage: "speaker.wave.2.fill")
                    .labelStyle(ChargeAudioLabel()).frame(width: 68, height: 54)
                    .background(color(0xfff9ed), in: RoundedRectangle(cornerRadius: 19))
            }.disabled(!canReplay).opacity(canReplay ? 1 : 0).accessibilityHidden(!canReplay)
            Spacer(minLength: 0)
            VStack(spacing: 3) {
                Image(systemName: ready ? "checkmark" : (listening ? "mic.fill" : "speaker.wave.2.fill"))
                    .font(.system(size: small ? 19 : 23, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: small ? 43 : 51, height: small ? 43 : 51)
                    .background(lit ? color(0x008187) : color(0x5c4a7f), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.2), radius: 4, y: 3)
                    .scaleEffect(breathing ? 1.08 : 1)
                    .accessibilityLabel(listening ? "Listening" : "Microphone off").accessibilityHidden(ready)
                Text(status).font(.system(.footnote, design: .rounded).weight(.bold))
                    .foregroundStyle(.white).padding(.vertical, 4).padding(.horizontal, 10)
                    .background(color(0x2b2043), in: Capsule())
                    .accessibilityIdentifier("guided-status")
            }
            Spacer(minLength: 0)
            Button { replay(true) } label: {
                Label("Slower", systemImage: "tortoise.fill")
                    .labelStyle(ChargeAudioLabel()).frame(width: 68, height: 54)
                    .background(color(0xfff9ed), in: RoundedRectangle(cornerRadius: 19))
            }.disabled(!canReplay).opacity(canReplay ? 1 : 0)
                .accessibilityHidden(!canReplay).accessibilityIdentifier("guided-slow")
        }
    }
}

private struct ChargeAudioLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 2) {
            configuration.icon.font(.headline)
            configuration.title.font(.system(.caption, design: .rounded).bold())
        }
    }
}

private extension ArcadeChargeScene {
    @ViewBuilder func chargeArt(_ name: String) -> some View {
        if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(name).webp") {
            Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
        }
    }

    @ViewBuilder func artwork(width: CGFloat, height: CGFloat) -> some View {
        let edge = min(width, height)
        switch game {
        case .glide: glide(edge)
        case .rise: rise(edge)
        case .sprint: startingLine(width, edge)
        case .tiles: notes(width, height)
        case .dino: digSite(width, height)
        case .slice: basket(width, height)
        default: chargeArt("echo-wave")
        }
    }

    func glide(_ side: CGFloat) -> some View {
        let size = side * (0.43 + fraction * 0.50)
        let lift = reduced ? 0 : side * (1 - fraction) * 0.20
        return ZStack {
            if earned < total {
                Capsule().fill(color(0x8b603d)).frame(width: 4, height: side * 0.19)
                    .offset(y: side * 0.39)
            }
            ZStack {
                chargeArt("buddy-\(buddy)-rest").frame(width: size * 0.23)
                    .offset(y: size * 0.24)
                Image("flying-glide-balloon").resizable().scaledToFit()
            }
            .frame(width: size, height: size)
            .shadow(color: color(0x673954).opacity(0.4), radius: 6, y: 6)
            .offset(y: lift)
            if earned > 0 {
                Image("flying-star").resizable().scaledToFit()
                    .frame(width: side * 0.19)
                    .rotationEffect(.degrees(12))
                    .offset(x: side * 0.37, y: side * (0.26 - 0.4 * fraction))
            }
        }
        .animation(pop, value: earned)
    }

    func rise(_ side: CGFloat) -> some View {
        let diameter = side * 0.413
        return ZStack {
            Image("flying-rise-balloon").resizable().scaledToFit()
                .frame(height: side * 0.525).offset(y: side * 0.234)
            ZStack {
                Circle().fill(color(0x133862).opacity(0.64))
                Image("flying-shield").resizable().scaledToFit().padding(diameter * 0.084)
                    .opacity(0.48 + 0.52 * fraction)
                ForEach(0..<total, id: \.self) { i in
                    Circle().trim(from: CGFloat(i) / CGFloat(total) + 0.015,
                                  to: CGFloat(i + 1) / CGFloat(total) - 0.015)
                        .stroke(i < earned ? color(0xffdd45) : .white.opacity(0.55),
                                style: StrokeStyle(lineWidth: max(4, diameter * 0.065), lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: color(0x007d80).opacity(0.4), radius: 6, y: 5)
            .offset(y: -side * (0.216 + 0.07 * fraction))
        }
        .animation(pop, value: earned)
    }

    func startingLine(_ width: CGFloat, _ side: CGFloat) -> some View {
        let light = min(width * 0.125, side * 0.23)
        return VStack(spacing: side * 0.09) {
            HStack(spacing: 7) {
                ForEach(0..<total, id: \.self) { i in
                    let lit = i < earned
                    let tint = lit ? color(ready ? 0x39e995 : 0xffcf35) : color(0x4b5273)
                    Circle().fill(LinearGradient(colors: [tint, tint.opacity(0.68)], startPoint: .top, endPoint: .bottom))
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 3))
                        .overlay {
                            if lit {
                                Image(systemName: "star.fill").font(.system(size: light * 0.47))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: light, height: light)
                        .shadow(color: lit ? tint : .clear, radius: 7)
                }
            }
            .padding(9).background(color(0x282445), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.8), lineWidth: 3))
            .shadow(color: Color.black.opacity(0.28), radius: 3, y: 6)
            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    ForEach(0..<12, id: \.self) { i in
                        VStack(spacing: 0) {
                            Rectangle().fill(i.isMultiple(of: 2) ? .white : color(0x262236))
                            Rectangle().fill(i.isMultiple(of: 2) ? color(0x262236) : .white)
                        }
                    }
                }.frame(width: width * 0.75, height: width * 0.09)
                chargeArt(buddy == "fox" ? "fox-runner" : "buddy-\(buddy)-run")
                    .frame(height: side * 0.54).shadow(radius: 6, y: 5)
                    .offset(y: reduced ? 0 : side * (0.08 - fraction * 0.16))
            }
        }
        .animation(pop, value: earned)
    }

    func notes(_ width: CGFloat, _ height: CGFloat) -> some View {
        let tileWidth = min(width * 0.17, height * 0.255)
        let lanes = [0, 0, 2, 2, 3]
        let colors = ["coral", "coral", "green", "green", "blue"]
        let row = height * 0.227
        let centers: [CGFloat] = [0.633, 0.4, 0.51, 0.277, 0.137]
        return ZStack(alignment: .bottom) {
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.white.opacity(0.055))
                        .overlay(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 9).fill(color(0xfceacc))
                                .overlay(chargeArt("painted-wood-ivory").opacity(0.62))
                                .frame(height: height * 0.22)
                                .shadow(color: color(0xa87e56), radius: 0, y: 5)
                        }
                }
            }
            ForEach(0..<total, id: \.self) { i in
                let lane = lanes[i % lanes.count]
                let x = (CGFloat(lane) + 0.5) * width / 4
                let y = height * centers[i % centers.count]
                chargeArt("game/tile-" + colors[i % colors.count])
                    .frame(width: tileWidth, height: row * 0.93)
                    .saturation(i < earned ? 1 : 0).opacity(i < earned ? 1 : 0.27)
                    .shadow(color: i < earned ? .yellow.opacity(0.6) : .clear, radius: 8)
                    .scaleEffect(bounce && i == earned - 1 ? 1.14 : 1)
                    .position(x: x, y: y)
            }
        }
        .animation(pop, value: earned)
    }

    func digSite(_ width: CGFloat, _ height: CGFloat) -> some View {
        let w = min(width, height * 1.65)
        let h = w * 0.56
        return ZStack {
            chargeArt("game/dino-soil").frame(width: w, height: w).frame(height: h).clipped()
            HStack(spacing: 4) {
                chargeArt("game/dino-trex").frame(width: w * 0.48)
                Image(systemName: "paintbrush.fill")
                    .font(.system(size: w * 0.29, weight: .heavy))
                    .foregroundStyle(color(0xffea9c))
                    .shadow(color: color(0x4d2b22), radius: 3, y: 3)
            }
            ForEach(0..<total, id: \.self) { i in
                if i >= earned {
                    let step = w / CGFloat(total)
                    chargeArt("game/dino-sand")
                        .frame(width: w, height: w).frame(height: h).clipped()
                        .opacity(0.74)
                        .mask(
                            Rectangle().frame(width: step + 1, height: h)
                                .offset(x: (CGFloat(i) + 0.5) * step - w / 2)
                        )
                        .transition(reduced ? .opacity : .scale(scale: 0.12, anchor: .bottom).combined(with: .opacity))
                }
            }
            if bounce {
                Image(systemName: "sparkles").font(.system(size: w * 0.17)).foregroundStyle(color(0xfff6bc))
                    .offset(x: w * (fraction - 0.6), y: -h * 0.19)
            }
        }
        .frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(color(0xffdd9d), lineWidth: 5))
        .shadow(color: color(0x663619).opacity(0.4), radius: 6, y: 6)
        .animation(pop, value: earned)
    }

    func basket(_ width: CGFloat, _ height: CGFloat) -> some View {
        let w = min(width, 1.48 * height)
        let fruit = ["fruit-orange", "fruit-grapes", "fruit-strawberry", "fruit-lemon", "fruit-watermelon"]
        let x: [CGFloat] = [-0.28, 0.27, 0, -0.145, 0.14]
        let y: [CGFloat] = [0, 0, -0.012, -0.17, -0.19]
        return ZStack {
            Capsule().fill(color(0x623017)).frame(width: w * 0.86, height: w * 0.105)
                .offset(y: w * 0.06)
            ForEach(0..<total, id: \.self) { i in
                let item = i % fruit.count
                let launching = ready && !reduced && i == 0
                chargeArt(fruit[item])
                    .frame(width: w * 0.30, height: w * 0.29)
                    .shadow(color: .black.opacity(0.32), radius: 5, y: 6)
                    .opacity(i < earned ? 1 : 0.24)
                    .scaleEffect(i < earned ? 1 : 0.79)
                    .offset(x: launching ? 0 : w * x[item], y: launching ? -w * 0.2 : w * y[item])
                    .zIndex(launching ? 1 : 0)
            }
            VStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [color(0xffbe58), color(0xbd6122)], startPoint: .top, endPoint: .bottom))
                        .overlay {
                            HStack {
                                Circle().fill(color(0x883f16)).frame(width: 6, height: 6)
                                Spacer()
                                Circle().fill(color(0x883f16)).frame(width: 6, height: 6)
                            }.padding(.horizontal, 12)
                        }
                        .frame(width: w * (0.88 - CGFloat(i) * 0.055), height: w * 0.065)
                }
            }
            .shadow(color: color(0x623017), radius: 0, y: 4)
            .offset(y: w * 0.185)
        }
        .animation(pop, value: earned)
        .animation(pop, value: ready)
    }
}

/// Both the opening basket and the SpriteKit play field sit against this
/// continuous orchard. Keep the flight area clear of fruit-like background art.
struct FruitOrchardBackdrop: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            guard w > 1, h > 1 else { return }
            let c = NativeSetupArtworkStyle.color
            let field = Path(CGRect(origin: .zero, size: size))
            context.fill(field, with: .linearGradient(
                Gradient(colors: [c(0x10243e), c(0x175066), c(0x287177), c(0xc99b79)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            context.fill(field, with: .radialGradient(
                Gradient(colors: [c(0x62b9a6).opacity(0.35), .clear]),
                center: CGPoint(x: w * 0.5, y: h * 0.52), startRadius: 0, endRadius: max(w,h) * 0.45))
            // Two layers of rolling hills and a distant picket fence.
            for layer in 0..<2 {
                let y = h * (0.72 + CGFloat(layer) * 0.1)
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                ridge.addLine(to: CGPoint(x: 0, y: y))
                ridge.addCurve(to: CGPoint(x: w, y: y + h * 0.025),
                               control1: CGPoint(x: w * 0.32, y: y + h * 0.19),
                               control2: CGPoint(x: w * 0.67, y: y - h * 0.04))
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(layer == 0 ? c(0x276065) : c(0x15494d)))
            }
            let posts = max(8, Int(w / 34))
            for i in 0...posts {
                let x = CGFloat(i) / CGFloat(posts) * w
                let post = CGRect(x: x, y: h * 0.875, width: 8, height: h * 0.09)
                context.fill(Path(roundedRect: post, cornerRadius: 4), with: .color(c(0x103d43)))
            }
            for p: CGFloat in [0.897, 0.922] {
                context.fill(Path(CGRect(x: 0, y: h * p, width: w, height: 6)), with: .color(c(0x103d43)))
            }
            // Branches frame the screen. Leaf pairs mix warm/cool greens at
            // varying depth, with no moving decoration behind the active fruit.
            let reach = min(w * 0.22, h * 0.17)
            for side in 0..<2 {
                var tree = context
                if side == 1 {
                    tree.translateBy(x: w, y: 0)
                    tree.scaleBy(x: -1, y: 1)
                }
                for n in 0..<4 {
                    let base = h * [0.025, 0.144, 0.825, 0.932][n]
                    let length = reach * [1.45, 0.68, 0.55, 1.03][n]
                    let bend = n < 2 ? length * 0.75 : -length * 0.94
                    var branch = Path()
                    branch.move(to: CGPoint(x: -10, y: base))
                    branch.addQuadCurve(to: CGPoint(x: length, y: base + bend),
                                        control: CGPoint(x: length * 0.6, y: base + bend * 0.3))
                    tree.stroke(branch, with: .color(c(0x0d3441)), lineWidth: max(3, length * 0.065))
                    for i in 0..<11 {
                        let t = CGFloat(i) / 11
                        let x = length * t
                        let y = base + bend * (0.6 * t + 0.4 * t * t)
                        var leaf = tree
                        leaf.translateBy(x: x, y: y)
                        let sign: Double = i.isMultiple(of: 2) ? 1 : -1
                        leaf.rotate(by: .radians((bend > 0 ? 0.6 : -0.6) + sign * 0.79))
                        let l = length * (0.54 - t * 0.24)
                        var silhouette = Path()
                        silhouette.move(to: .zero)
                        silhouette.addQuadCurve(to: CGPoint(x: l, y: 0), control: CGPoint(x: l * 0.4, y: -l * 0.52))
                        silhouette.addQuadCurve(to: .zero, control: CGPoint(x: l * 0.38, y: l * 0.43))
                        leaf.fill(silhouette, with: .linearGradient(
                            Gradient(colors: [c(0x0b3441), i.isMultiple(of: 2) ? c(0x2a725b) : c(0x1c574b)]),
                            startPoint: .zero, endPoint: CGPoint(x: l, y: 0)))
                        var vein = Path()
                        vein.move(to: .zero)
                        vein.addLine(to: CGPoint(x: l * 0.78, y: 0))
                        leaf.stroke(vein, with: .color(c(0x74ae76).opacity(0.22)), lineWidth: 1)
                    }
                }
            }
            let lip = min(56, h * 0.06)
            context.fill(Path(CGRect(x: 0, y: h - lip, width: w, height: lip)),
                         with: .linearGradient(Gradient(colors:[c(0xea9e51), c(0xa55228), c(0x6e311d)]),
                                               startPoint: CGPoint(x: 0, y: h - lip), endPoint: CGPoint(x: 0, y: h)))
            for i in 1..<7 {
                let y = h - lip + lip * CGFloat(i) / 7
                var grain = Path()
                grain.move(to: CGPoint(x: 0, y: y))
                grain.addQuadCurve(to: CGPoint(x: w, y: y), control: CGPoint(x: w * 0.33, y: y + sin(CGFloat(i)) * 7))
                context.stroke(grain, with: .color(c(0x7c3721).opacity(0.42)), lineWidth: 1.5)
            }
            context.fill(Path(CGRect(x: 0, y: h - lip, width: w, height: 4)), with: .color(c(0xffce76)))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
