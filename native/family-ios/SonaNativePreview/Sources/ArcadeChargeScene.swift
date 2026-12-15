import SwiftUI

private extension NativeGame {
    var chargeScene: (image: String, verb: String) {
        switch self {
        case .tiles: return ("piano-stage", "play")
        case .stack: return ("moon-village", "stack")
        case .sprint: return ("sprint-lane", "run")
        case .glide: return ("glide-countryside", "fly")
        case .rise: return ("game/rise-garden", "rise")
        default: return ("orchard-game", "slice")
        }
    }
}

struct ArcadePracticeBackdrop: View {
    let game: NativeGame
    private let color = NativeSetupArtworkStyle.color
    var body: some View {
        Rectangle().fill((game == .tiles || game == .stack) ? color(0x33286a) : color(0xf1e3c4))
            .overlay {
                if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(game.chargeScene.image).webp") {
                    if game == .sprint { Image(uiImage: image).resizable() }
                    else { Image(uiImage: image).resizable().scaledToFill() }
                }
            }.clipped().ignoresSafeArea().accessibilityHidden(true)
    }
}

/// Native counterpart of charge.html's five builds. The turn controller is
/// the only owner of practice state. Animation never changes the ticket.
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
    private var darkSky: Bool { game == .tiles || game == .stack }
    private var nightInk: Color { darkSky ? color(0xfff6e6) : color(0x45280f) }
    private var needsControls: Bool { [.quiet, .failure, .paused].contains(phase) }
    private var listening: Bool { phase == .listening }
    private var ready: Bool { phase == .launching || phase == .finished }
    private var earned: Int { min(max(reps, 0), total) }

    private var caption: String {
        let left = total - earned
        if left <= 0 { return "Here we go!" }
        if left == 1 { return "Just 1 more!" }
        if earned == 0 { return "Say it \(total) times and we \(game.chargeScene.verb)!" }
        return "\(left) more and we \(game.chargeScene.verb)!"
    }

    var body: some View {
        GeometryReader { geo in
            let small = geo.size.height < 635
            let width = min(geo.size.width, 510)
            let height = buildHeight(small)
            let echoSize = max(82, min(width * 0.58, 260, geo.size.height - height - (small ? 282 : 363)))
            ScrollView(showsIndicators: false) {
                VStack(spacing: small ? 7 : 12) {
                    header
                    bubble(small)
                    if needsControls {
                        chargeArt(echo).frame(height: 100)
                        VStack(spacing: 12) { controls() }
                            .padding(18).background(color(0xfffaef), in: RoundedRectangle(cornerRadius: 24))
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 0)
                        echoButton(echoSize)
                        build(width: width, height: height)
                            .frame(height: height)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(earned) of \(total) sayings heard in this turn")
                            .accessibilityIdentifier("guided-count")
                        if ready {
                            launch
                        } else {
                            microphone(small)
                        }
                    }
                }
                .frame(width: width - 32)
                .padding(.vertical, small ? 7 : 14)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
        }
        .background { ArcadePracticeBackdrop(game: game) }
        .buttonStyle(SonaPressStyle())
        .multilineTextAlignment(.center)
        .foregroundStyle(color(0x492b14))
        .task(id: reps) {
            guard reps > 0, !reduced else { bounce = false; return }
            bounce = true
            do { try await Task.sleep(nanoseconds: 440_000_000) } catch { return }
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
            Text(game.title)
                .font(.system(size: 23, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.68)
                .foregroundStyle(nightInk).shadow(color: darkSky ? .black : .white, radius: 3)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("practice-game-title")
            roundButton("pause.fill", pause)
                .accessibilityLabel("Pause practice")
                .disabled([.ready, .unavailable, .paused, .closed, .finished].contains(phase))
                .accessibilityIdentifier("guided-pause")
        }
    }

    private func roundButton(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .bold))
                .foregroundStyle(color(0x92673f)).frame(width: 46, height: 46)
                .background(color(0xfff9ed), in: Circle())
                .compositingGroup().shadow(color: color(0xcbb694), radius: 0, y: 3)
        }
    }

    private func bubble(_ small: Bool) -> some View {
        VStack(spacing: small ? 2 : 5) {
            Text(status).font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(color(0x755539))
                .accessibilityIdentifier("guided-status")
            (Text("Say ").font(.system(size: small ? 22 : 26, weight: .bold, design: .rounded))
                + Text(verbatim: target).foregroundColor(color(0xce5719))
                .font(.system(size: target.count > 16 ? 29 : (small ? 36 : 43), weight: .heavy, design: .rounded)))
                .minimumScaleFactor(0.72).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("guided-target")
            Text(caption).font(.system(.subheadline, design: .rounded).weight(.heavy))
                .foregroundStyle(color(0x87421b))
        }
        .padding(.horizontal, 12).padding(.vertical, small ? 8 : 14)
        .frame(maxWidth: 350)
        .background(LinearGradient(colors: [color(0xfffef8), color(0xfff7e5)], startPoint: .topLeading,
                                   endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26))
        .compositingGroup().shadow(color: color(0xb58d60).opacity(0.36), radius: 0, y: 5)
        .shadow(color: .black.opacity(0.10), radius: 12, y: 6)
    }

    private func echoButton(_ size: CGFloat) -> some View {
        Button { replay(false) } label: {
            ZStack {
                if listening {
                    Circle().fill(color(0xffbc52).opacity(0.32))
                        .shadow(color: color(0xffcd75), radius: 15)
                        .scaleEffect(breathing ? 0.98 : 0.87)
                } else if phase == .speaking {
                    Circle().stroke(color(0xffbc52), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 8]))
                        .scaleEffect(0.89)
                }
                chargeArt(bounce ? "echo-cheer" : echo)
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 6)
                    .offset(y: bounce ? -10 : 0)
                    .rotationEffect(.degrees(bounce ? -5 : 0))
                    .animation(reduced ? nil : .spring(response: 0.28, dampingFraction: 0.55), value: bounce)
                if bounce {
                    Image(systemName: "sparkles").font(.system(size: size * 0.20)).foregroundStyle(color(0xffdf6c))
                        .offset(x: size * 0.44, y: -size * 0.26)
                }
            }.frame(width: size, height: size).contentShape(Circle())
        }.disabled(!canReplay).accessibilityLabel("Hear again").accessibilityIdentifier("guided-replay")
    }

    private func microphone(_ small: Bool) -> some View {
        VStack(spacing: 7) {
            ZStack {
                let active = listening ? [color(0x21bbc1), color(0x078f9f)] : [color(0xc4cfc4), color(0x829586)]
                Image(systemName: listening ? "mic.fill" : (phase == .speaking ? "speaker.wave.2.fill" : "ellipsis"))
                    .font(.system(size: small ? 22 : 30, weight: .bold)).foregroundStyle(.white)
                    .frame(width: small ? 48 : 68, height: small ? 48 : 68)
                    .background(LinearGradient(colors: active, startPoint: .top, endPoint: .bottom), in: Circle())
                    .overlay(Circle().stroke(color(0xfff7e7), lineWidth: 3))
                    .compositingGroup().shadow(color: listening ? color(0x056c7c) : color(0x667b6c), radius: 0, y: 4)
                    .accessibilityLabel(listening ? "Listening" : "Microphone off")
                HStack {
                    Spacer()
                    Button { replay(true) } label: {
                        VStack(spacing: 1) {
                            Image(systemName: "tortoise.fill").font(.headline).foregroundStyle(color(0x54803a))
                            Text("Slower").font(.system(.caption, design: .rounded).bold())
                        }.padding(.horizontal, 12).frame(minHeight: 44)
                            .background(color(0xfff9ed), in: Capsule())
                    }.disabled(!canReplay).opacity(canReplay ? 1 : 0)
                        .accessibilityHidden(!canReplay).accessibilityIdentifier("guided-slow")
                }
            }.padding(.horizontal, 8)
            Text("Tap Echo to hear it again")
                .font(.system(.caption, design: .rounded).weight(.heavy)).foregroundStyle(nightInk)
                .padding(.vertical, 3).padding(.horizontal, 9)
                .background((darkSky ? Color.black : .white).opacity(0.52), in: Capsule())
                .opacity(canReplay ? 1 : 0)
        }
    }

    private var launch: some View {
        HStack(spacing: 14) {
            Image(game.cover).resizable().scaledToFill().frame(width: 92, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 13)).accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text("UP NEXT").font(.caption.bold()).foregroundStyle(color(0x886342))
                Text(game.title).font(.system(.title2, design: .rounded).weight(.heavy))
            }
            Spacer()
            Image(systemName: "play.fill").foregroundStyle(color(0x088e98))
        }.padding(10).background(color(0xfffaed), in: RoundedRectangle(cornerRadius: 22))
    }
}

private extension ArcadeChargeScene {
    func chargeArt(_ name: String) -> some View {
        Group {
            if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(name).webp") {
                Image(uiImage: image).resizable().scaledToFit()
            }
        }.accessibilityHidden(true)
    }

    func buildHeight(_ small: Bool) -> CGFloat {
        switch game {
        case .slice: return small ? 81 : 104
        case .tiles: return small ? 50 : 64
        case .stack: return small ? 116 : 168
        case .sprint: return small ? 108 : 146
        default: return small ? 105 : 162
        }
    }

    @ViewBuilder func build(width: CGFloat, height: CGFloat) -> some View {
        let w = min(350, width * 0.86)
        switch game {
        case .slice: stand(w, height)
        case .tiles: keys(w * 0.9, height)
        case .stack: tower(w, height, road: false)
        case .sprint: tower(w, height, road: true)
        default: balloon(height)
        }
    }

    func wood(_ hex: UInt32, edge: UInt32, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius).fill(color(hex))
            .overlay {
                if let texture = NativeSetupArtworkLoader.image(path: "/assets/crafted/painted-wood-ivory.webp") {
                    Image(uiImage: texture).resizable().blendMode(.multiply)
                }
            }
            .overlay(LinearGradient(colors: [.white.opacity(0.25), .clear, .black.opacity(0.07)],
                                    startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(.white.opacity(0.45), lineWidth: 1))
            .shadow(color: color(edge), radius: 0, y: 4)
            .shadow(color: .black.opacity(0.15), radius: 3, y: 6)
    }

    func ghost(_ index: Int, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius).fill(.white.opacity(0.18))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(
                .white.opacity(index == earned ? 1 : 0.72),
                style: StrokeStyle(lineWidth: index == earned ? 2.6 : 2, lineCap: .round, dash: [5, 5])))
    }

    var pop: Animation? { reduced ? nil : .spring(response: 0.38, dampingFraction: 0.58) }

    func keys(_ width: CGFloat, _ height: CGFloat) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { i in
                ZStack {
                    if i < earned {
                        wood(0xffc958, edge: 0xad7928, radius: 13)
                            .transition(.scale(scale: 0.25).combined(with: .opacity))
                    } else { ghost(i, radius: 13) }
                }
            }
        }
        .frame(width: width, height: height - 5)
        .animation(pop, value: earned)
    }

    func stand(_ width: CGFloat, _ height: CGFloat) -> some View {
        let fruits = ["fruit-watermelon", "fruit-grapes", "fruit-orange", "fruit-strawberry", "fruit-lemon"]
        let size = min(height * 0.57, (width-22) / CGFloat(max(1, total)) - 5)
        return VStack(spacing: 0) {
            wood(0xf5c978, edge: 0xb07b38, radius: 8).frame(height: height * 0.24)
                .zIndex(1)
            HStack(spacing: 5) {
                ForEach(0..<total, id: \.self) { i in
                    ZStack {
                        Circle().fill(color(0x724415).opacity(0.34))
                        Circle().strokeBorder(color(0xffebc8), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                        let fruit = fruits[i % fruits.count]
                        if i < earned {
                            chargeArt(fruit).shadow(color: .black.opacity(0.25), radius: 2, y: 3)
                                .transition(.offset(y: -95).combined(with: .opacity))
                        } else {
                            color(0xfff1ce).opacity(i == earned ? 0.7 : 0.35)
                                .mask(chargeArt(fruit).padding(4))
                        }
                    }.frame(width: size, height: size)
                }
            }.frame(width: width * 0.97, height: height * 0.71)
                .background(wood(0xeab06a, edge: 0x915a2e, radius: 12))
        }.frame(width: width).animation(pop, value: earned)
    }

    func tower(_ width: CGFloat, _ height: CGFloat, road: Bool) -> some View {
        let colors: [UInt32] = [0x85e099, 0xffde62, 0xffad59, 0xff7979, 0xb298fc]
        let gap: CGFloat = height < 130 ? 4 : 6
        let block = (height - (road ? 8 : 12)) / CGFloat(max(total, 1)) - gap
        return VStack(spacing: gap) {
            ForEach((0..<total).reversed().map { $0 }, id: \.self) { i in
                let scale = 1 - (road ? 0.44 : 0.25) * CGFloat(i) / CGFloat(max(1, total - 1))
                ZStack {
                    if i < earned {
                        if road {
                            RoundedRectangle(cornerRadius: 7).fill(color(0xacbccd))
                                .overlay(Rectangle().fill(.white).frame(width: 4).padding(.vertical, 4))
                                .shadow(color: color(0x5a7992), radius: 0, y: 3)
                        } else {
                            wood(colors[i % colors.count], edge: 0x684459, radius: 7)
                                .transition(.scale(scale: 0.25).combined(with: .opacity))
                        }
                    } else { ghost(i, radius: 7) }
                }.frame(width: width * 0.53 * scale, height: block)
                    .overlay {
                        if road && i == earned - 1 {
                            chargeArt("buddy-\(buddy)-rest").frame(width: block*2.5, height: block*2.5)
                                .offset(y: -block * 0.77)
                        } else if road && i == earned {
                            chargeArt("run-coin-v2").frame(width: block * 1.5, height: block * 1.5)
                                .offset(x: earned > 0 ? block * 1.45 : 0)
                        }
                    }
                    .zIndex(Double(total - i))
            }
            if !road { wood(0xe7a85e, edge: 0x865831, radius: 5).frame(width: width * 0.62, height: 10) }
        }.animation(pop, value: earned)
    }

    func balloon(_ height: CGFloat) -> some View {
        let scale = 0.34 + 0.66 * CGFloat(earned) / CGFloat(max(1, total))
        return ZStack(alignment: .bottom) {
            chargeArt("balloon-practice-v2").opacity(0.19)
            ZStack(alignment: .bottom) {
                chargeArt("buddy-\(buddy)-rest").frame(height: height * 0.24).offset(y: -height * 0.15)
                chargeArt("balloon-practice-v2")
            }.scaleEffect(scale, anchor: .bottom)
                .shadow(color: .black.opacity(0.2), radius: 5, y: 4)
                .animation(pop, value: earned)
        }.frame(width: height * 0.8, height: height)
    }
}
