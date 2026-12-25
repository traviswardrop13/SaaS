import SwiftUI
#if os(iOS)
import UIKit
#endif

private extension NativeGame {
    /// The picture behind the charge-up, and how "2 more and we slice!" ends.
    var darkWarmup: Bool { self == .tiles || self == .stack }

    var chargeScene: (image: String, action: String) {
        switch self {
        case .tiles: return ("piano-stage", "we play!")
        case .sprint: return ("sprint-lane", "we run!")
        case .glide: return ("glide-countryside", "we fly!")
        case .rise: return ("game/rise-garden", "we rise!")
        case .dino: return ("game/dino-site", "we dig!")
        case .slice: return ("orchard-game", "we slice!")
        case .bubbles: return ("game/bubbles-sky", "we pop!")
        case .feed: return ("picnic-game", "we feed Echo!")
        case .soccer: return ("game/soccer-stadium", "we kick!")
        case .hoops: return ("game/hoops-gym", "we shoot!")
        case .stack: return ("stack-workshop-v3", "we stack!")
        case .train: return ("game/train-countryside-v1", "we ride!")
        default: return ("moon-village", "we play!")
        }
    }
}

struct ArcadePracticeBackdrop: View {
    let game: NativeGame
    var body: some View {
        Group {
            Rectangle().fill(NativeSetupArtworkStyle.color(game.darkWarmup ? 0x33286a : 0xf1e3c4))
                .overlay {
                    if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(game.chargeScene.image).webp") {
                        if game == .sprint { Image(uiImage: image).resizable() }
                        else if game == .stack {
                            // Keep only the skyline. Echo is already in the foreground.
                            Image(uiImage: image).resizable().scaledToFill().scaleEffect(1.75, anchor: .top)
                        } else { Image(uiImage: image).resizable().scaledToFill() }
                    }
                }.clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Charging a game up, laid out as the website's page was: Echo stands big in
/// the game's own scene, over five empty places that fill as the child talks.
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
        let action = game.chargeScene.action
        if earned == 0 { return "Say it \(total == 5 ? "five" : String(total)) times and \(action)" }
        return total - earned == 1 ? "Just 1 more!" : "\(total - earned) more and \(action)"
    }

    var body: some View {
        GeometryReader { geo in
            let small = geo.size.height < 635
            let width = max(1, min(geo.size.width - 40, 430))
            // Echo and the tray share what the card and the mic leave them.
            let room = max(170, geo.size.height - (small ? 262 : 330))
            let mascot = min(width * 0.62, room * 0.54)
            let tray = min(width * 0.62, room * 0.42)
            ScrollView(showsIndicators: false) {
                VStack(spacing: small ? 8 : 14) {
                    header
                    bubble(small)
                    if needsControls {
                        progress
                        VStack(spacing: 12) { controls() }
                            .padding(18).frame(maxWidth: .infinity)
                            .background(color(0xfffaef), in: RoundedRectangle(cornerRadius: 24))
                    } else {
                        Spacer(minLength: 0)
                        VStack(spacing: 0) {
                            bigEcho(mascot)
                            artwork(width: width, height: tray)
                                .frame(width: width, height: tray)
                                .allowsHitTesting(false)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("\(earned) of \(total) repetitions heard")
                                .accessibilityIdentifier("guided-count")
                        }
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
                .font(.system(size: 23, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.68)
                .foregroundStyle(game.darkWarmup ? .white : color(0x4a2c1c))
                .shadow(color: game.darkWarmup ? .clear : .white.opacity(0.55), radius: 5)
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
        VStack(spacing: small ? 2 : 5) {
            Text(status)
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundStyle(color(0x7d6350))
                .accessibilityIdentifier("guided-status")
            Group {
                if ready {
                    Text("Powered up!").foregroundColor(color(0x007275))
                        .font(.system(size: small ? 28 : 36, weight: .heavy, design: .rounded))
                } else {
                    (Text("Say ").font(.system(size: small ? 22 : 27, weight: .heavy, design: .rounded))
                        + Text(verbatim: target).foregroundColor(color(0xc4511c))
                        .font(.system(size: target.count > 15 ? 25 : (small ? 34 : 42), weight: .heavy, design: .rounded)))
                        .accessibilityIdentifier("guided-target")
                }
            }
            .minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            Text(caption)
                .font(.system(.callout, design: .rounded).weight(.bold))
                .foregroundStyle(color(0x6b3a1e))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16).padding(.vertical, small ? 9 : 14)
        .background(LinearGradient(colors: [color(0xfffef8), color(0xfff7e5)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 28))
        .compositingGroup().shadow(color: color(0xb58d60).opacity(0.48), radius: 0, y: 4)
        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
    }

    /// Tapping Echo says the sound again.
    private func bigEcho(_ side: CGFloat) -> some View {
        Button { replay(false) } label: {
            chargeArt(bounce || ready ? "echo-cheer" : echo)
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.16), radius: 7, y: 7)
                .offset(y: bounce ? -side * 0.09 : 0)
                .rotationEffect(.degrees(bounce ? -5 : 0))
                .animation(pop, value: bounce)
                .contentShape(Rectangle())
        }
        .disabled(!canReplay)
        .accessibilityLabel("Hear again")
        .accessibilityIdentifier("guided-replay")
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
        let side: CGFloat = small ? 58 : 74
        return VStack(spacing: 5) {
            ZStack {
                Image(systemName: ready ? "checkmark" : "mic.fill")
                    .font(.system(size: side * 0.42, weight: .bold)).foregroundStyle(.white)
                    .frame(width: side, height: side)
                    .background(listening || ready ? color(0x11a5a4) : color(0x8f9c98), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3.5))
                    .shadow(color: .black.opacity(0.22), radius: 5, y: 4)
                    .scaleEffect(breathing ? 1.1 : 1)
                    .accessibilityLabel(listening ? "Listening" : "Microphone off").accessibilityHidden(ready)
                HStack {
                    Spacer()
                    Button { replay(true) } label: {
                        Label("Slower", systemImage: "tortoise.fill")
                            .labelStyle(ChargeAudioLabel()).frame(width: 68, height: 54)
                            .background(color(0xfff9ed), in: RoundedRectangle(cornerRadius: 19))
                    }.disabled(!canReplay).opacity(canReplay ? 1 : 0)
                        .accessibilityHidden(!canReplay).accessibilityIdentifier("guided-slow")
                }
            }
            Text("Tap Echo to hear it again")
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundStyle(game.darkWarmup ? .white : color(0x4a2c1c))
                .opacity(canReplay ? 1 : 0).accessibilityHidden(true)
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
        switch game {
        case .glide: balloon("balloon-practice-v2", height)
        case .rise: balloon(nil, height)
        case .sprint: track(width, height)
        case .tiles: keys(width, height)
        case .dino: digSite(width, height)
        case .slice: counter(width, height)
        case .bubbles: collectibles(width, height, ["game/bubble"])
        case .feed: collectibles(width, height, ["fruit-strawberry", "fruit-grapes", "fruit-orange", "fruit-watermelon", "fruit-lemon"])
        case .soccer: collectibles(width, height, ["game/soccer-ball"])
        case .hoops: collectibles(width, height, ["game/ball"])
        case .stack: practiceTower(width, height)
        case .train: stationRoute(width, height)
        default: progress
        }
    }

    /// A new object appears for every accepted rep. No game timers run in the warmup.
    func collectibles(_ width: CGFloat, _ height: CGFloat, _ images: [String]) -> some View {
        let size = min(width * 0.88 / CGFloat(max(1, total)), height * 0.48)
        return HStack(spacing: 0) {
            ForEach(0..<total, id: \.self) { i in
                let on = i < earned
                ZStack {
                    Circle().fill(on ? color(0xffd04d) : Color.black.opacity(0.14))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.88), lineWidth: 2))
                    chargeArt(images[i % images.count])
                        .padding(on ? 2 : size * 0.14)
                        .saturation(on ? 1 : 0.3).opacity(on ? 1 : 0.4)
                    if on && game == .bubbles {
                        Image(systemName: "star.fill").font(.system(size: size * 0.48, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.22), radius: 3, y: 4)
                .offset(y: tokenHeight(i, height))
                .scaleEffect(bounce && i == earned - 1 ? 1.14 : 1)
                .frame(maxWidth: .infinity)
            }
        }
        .animation(pop, value: earned)
        .animation(pop, value: bounce)
    }

    func tokenHeight(_ i: Int, _ height: CGFloat) -> CGFloat {
        let x = 2 * CGFloat(i) / CGFloat(max(total - 1, 1)) - 1
        switch game {
        case .hoops: return (x * x - 0.5) * height * 0.32
        case .bubbles: return height * (i.isMultiple(of: 2) ? 0.08 : -0.08) - (i < earned ? height * 0.09 : 0)
        default: return bounce && i == earned - 1 ? -height * 0.12 : 0
        }
    }

    func practiceTower(_ width: CGFloat, _ height: CGFloat) -> some View {
        let paint = ["coral", "blue", "gold", "purple", "green"]
        let row = height * 0.9 / CGFloat(max(1, total))
        return VStack(spacing: 0) {
            ForEach((0..<total).reversed(), id: \.self) { i in
                let on = i < earned
                chargeArt("stack-block-\(paint[i % paint.count])-v2")
                    .frame(width: min(width * 0.66, row * 5), height: row)
                    .opacity(on ? 1 : 0.30)
                    .saturation(on ? 1 : 0)
                    .offset(x: on ? 0 : (i.isMultiple(of: 2) ? row : -row) * 0.5)
                    .scaleEffect(bounce && i == earned - 1 ? 1.12 : 1)
            }
        }
        .shadow(color: .black.opacity(0.20), radius: 2, y: 3)
        .animation(pop, value: earned)
        .animation(pop, value: bounce)
    }

    func stationRoute(_ width: CGFloat, _ height: CGFloat) -> some View {
        let engine = min(height * 0.84, width * 0.32)
        let track = max(1, width - engine)
        let dot = min(height * 0.18, track / CGFloat(max(1, total)) * 0.5)
        return ZStack(alignment: .bottomLeading) {
            Capsule().fill(color(0x634130)).frame(width: track, height: 7)
                .overlay(alignment: .leading) {
                    Capsule().fill(color(0xffc344)).frame(width: track * fraction)
                }
                .offset(x: engine / 2, y: -dot / 2)
            ForEach(0..<total, id: \.self) { i in
                Circle().fill(i < earned ? color(0xffc344) : Color.white)
                    .overlay(Circle().strokeBorder(color(0x794e2e), lineWidth: 2))
                    .frame(width: dot, height: dot)
                    .offset(x: (engine - dot) / 2 + track * CGFloat(i + 1) / CGFloat(max(1, total)))
            }
            chargeArt("game/train-engine-coach-v1")
                .frame(width: engine, height: engine, alignment: .bottom)
                .offset(x: track * fraction, y: -dot * 0.6)
        }
        .frame(width: width, alignment: .leading)
        .animation(pop, value: earned)
    }

    /// The balloon grows with every try until it fills its ring.
    func balloon(_ painted: String?, _ height: CGFloat) -> some View {
        let size = height * (0.34 + fraction * 0.66)
        return ZStack(alignment: .bottom) {
            Circle().fill(.white.opacity(0.10))
                .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 3))
                .frame(width: height * 0.8, height: height * 0.8)
                .frame(height: height, alignment: .top)
            Group {
                if let painted { chargeArt(painted) }
                else {
                    Image("flying-rise-balloon").resizable().scaledToFit()
                        .overlay(alignment: .top) {
                            Image("flying-shield").resizable().scaledToFit()
                                .frame(width: size * 0.5).offset(y: -size * 0.16)
                                .opacity(ready ? 1 : 0)
                        }
                }
            }
            .frame(height: size)
            .overlay(alignment: .bottom) {
                if painted != nil {
                    chargeArt("buddy-\(buddy)-rest").frame(height: size * 0.23).offset(y: -size * 0.15)
                }
            }
            .shadow(color: .black.opacity(0.2), radius: 5, y: 5)
            .offset(y: ready && !reduced ? -height * 0.18 : 0)
        }
        .animation(pop, value: earned)
        .animation(pop, value: ready)
    }

    /// Five steps of road. The runner hops onto each new one.
    func track(_ width: CGFloat, _ height: CGFloat) -> some View {
        let gap: CGFloat = 5
        let row = min(27, (height * 0.76 - gap * CGFloat(total - 1)) / CGFloat(max(total, 1)))
        let next = max(earned - 1, 0)
        return ZStack(alignment: .bottom) {
            VStack(spacing: gap) {
                ForEach((0..<total).reversed(), id: \.self) { i in
                    let on = i < earned
                    RoundedRectangle(cornerRadius: 9)
                        .fill(on ? color(0xc3cfdd) : .white.opacity(0.12))
                        .overlay {
                            if on { Rectangle().fill(.white).frame(width: 4, height: row * 0.5) }
                            else {
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                            }
                        }
                        .frame(width: width * (0.52 - 0.055 * CGFloat(i)), height: row)
                        .shadow(color: on ? color(0x2c4a70).opacity(0.35) : .clear, radius: 0, y: 4)
                }
            }
            if earned > 0 {
                chargeArt(buddy == "fox" ? "fox-runner" : "buddy-\(buddy)-run")
                    .frame(height: height * 0.46)
                    .shadow(color: .black.opacity(0.2), radius: 4, y: 4)
                    .offset(y: -CGFloat(next) * (row + gap) - row * 0.35)
            }
        }
        .animation(pop, value: earned)
    }

    /// Five wooden keys that light up gold.
    func keys(_ width: CGFloat, _ height: CGFloat) -> some View {
        let side = min(width * 0.155, 60), tall = min(side * 1.3, height * 0.7)
        return HStack(spacing: 9) {
            ForEach(0..<total, id: \.self) { i in
                let on = i < earned
                RoundedRectangle(cornerRadius: 13)
                    .fill(on ? color(0xf9c658) : .white.opacity(0.10))
                    .overlay {
                        if on {
                            chargeArt("painted-wood-ivory").opacity(0.22).blendMode(.multiply)
                            Image(systemName: "music.note").font(.system(size: side * 0.42, weight: .heavy))
                                .foregroundStyle(color(0x8a5512))
                        } else {
                            RoundedRectangle(cornerRadius: 13)
                                .strokeBorder(.white.opacity(0.75), style: StrokeStyle(lineWidth: 2.5, dash: [7, 6]))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .frame(width: side, height: tall)
                    .shadow(color: on ? color(0xa87a2a) : .clear, radius: 0, y: 5)
                    .shadow(color: on ? color(0xffdc61).opacity(0.6) : .clear, radius: 10)
                    .scaleEffect(bounce && i == earned - 1 ? 1.16 : 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top).padding(.top, 8)
        .animation(pop, value: earned)
        .animation(pop, value: bounce)
    }

    /// The market counter: five wells, and a fruit drops into each.
    func counter(_ width: CGFloat, _ height: CGFloat) -> some View {
        let fruit = ["fruit-watermelon", "fruit-grapes", "fruit-orange", "fruit-strawberry", "fruit-lemon"]
        let well = min(width * 0.15, height * 0.55)
        return VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [color(0xf0c27c), color(0xd79c50)], startPoint: .top, endPoint: .bottom))
                .frame(height: 14).shadow(color: color(0x7a4a17).opacity(0.5), radius: 0, y: 3).zIndex(1)
            HStack(spacing: 0) {
                ForEach(0..<total, id: \.self) { i in
                    let on = i < earned
                    ZStack {
                        Circle().fill(color(0x67431c).opacity(0.30))
                            .overlay(Circle().strokeBorder(color(0xffe5ad), style: StrokeStyle(lineWidth: 2.5, dash: [6, 5])))
                        chargeArt(fruit[i % fruit.count])
                            .padding(on ? 0 : well * 0.14)
                            .saturation(on ? 1 : 0).opacity(on ? 1 : 0.28)
                            .shadow(color: .black.opacity(on ? 0.3 : 0), radius: 3, y: 4)
                            .offset(y: bounce && i == earned - 1 ? -well * 0.35 : 0)
                            .scaleEffect(on ? 1.08 : 1)
                    }
                    .frame(width: well, height: well).frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8).frame(height: well + 24)
            .background {
                color(0xd89c50).overlay(chargeArt("painted-wood-ivory").scaleEffect(4).opacity(0.35).blendMode(.multiply))
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: color(0x8a531d), radius: 0, y: 6)
            .padding(.horizontal, 5)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(pop, value: earned)
        .animation(pop, value: bounce)
    }

    func digSite(_ width: CGFloat, _ height: CGFloat) -> some View {
        let w = min(width * 0.86, height * 1.65)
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
}

/// The sunny orchard behind Fruit Slice: the painting the charge screen uses,
/// at full colour. It hangs a little below the screen, where the game's
/// counter hides it, so the hills and trees sit in the middle of play.
struct FruitOrchardBackdrop: View {
    var body: some View {
        let color = NativeSetupArtworkStyle.color
        LinearGradient(colors: [color(0x5fc0f5), color(0xf6cf8c)], startPoint: .top, endPoint: .bottom)
            .overlay {
                GeometryReader { area in
                    if let painting = NativeSetupArtworkLoader.image(path: "/assets/crafted/orchard-game.webp") {
                        Image(uiImage: painting).resizable().scaledToFill()
                            .frame(width: area.size.width, height: area.size.height * 1.18)
                            .frame(height: area.size.height, alignment: .top)
                    }
                }
            }
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
