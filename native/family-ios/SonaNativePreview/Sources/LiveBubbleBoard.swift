import SwiftUI

/// One finger can catch a whole line of bubbles, including a connected pair.
struct LiveBubbleBoard: View {
    let onLoss: () -> Void
    @Environment(\.arcadeRoundContext) private var round
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.mayPlayArcadeCue) private var mayPlayCue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @StateObject private var cues = ArcadeCuePlayer()
    @State private var meadow = BubbleMeadow()
    @State private var bubbleArt: [String: UIImage] = [:]
    @State private var lastTouch: CGPoint?
    @GestureState private var swiping = false

    var body: some View {
        ArcadeRunSurface(game: .bubbles, playing: meadow.started, hearts: meadow.hearts,
                         score: meadow.score, onLoss: onLoss, tick: step) {
            GeometryReader { proxy in
                let layout = BubbleLayout(proxy.size, gentle: reduceMotion || voiceOver)
                ZStack {
                    sky(in: proxy.size)
                    echo(in: proxy.size)
                    if !meadow.started {
                        invitation(in: proxy.size)
                    }
                    ForEach(meadow.groups) { group in
                        bubbles(group, in: layout)
                    }
                    ForEach(meadow.bursts) { burst in
                        droplets(burst, in: layout)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .contentShape(Rectangle())
                .gesture(popGesture(in: layout))
                .onChange(of: swiping) { if !$0 { lastTouch = nil } }
                .onChange(of: proxy.size) { _ in lastTouch = nil }
                .onChange(of: power.speed > 0) { if !$0 { lastTouch = nil } }
                .accessibilityRepresentation {
                    VStack {
                        ForEach(meadow.groups) { group in
                            Button(group.twins ? "Pop linked bubbles" : "Pop bubble") {
                                let center = layout.centers(group)[0]
                                pop(from: center, to: center, in: layout)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if !meadow.started {
                meadow = BubbleMeadow(level: round?.level ?? 1, hearts: startingHearts)
            }
        }
        .task {
            for name in ["bubbles-sky", "bubble", "bubbles-wand"] {
                let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/game/\(name).webp")
                guard !Task.isCancelled else { return }
                bubbleArt[name] = image
            }
        }
        .task { await cues.prepare() }
    }

    private func step(_ dt: Double, _ power: NativeArcadePowerEffect) {
        guard meadow.started else { return }
        let hearts = meadow.hearts
        meadow.advance(dt: dt, speed: power.speed, stationary: voiceOver)
        if hearts > meadow.hearts {
            cues.play(.bump, volume: power.effectsVolume, allowed: mayPlayCue)
        }
    }

    private func popGesture(in layout: BubbleLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($swiping) { _, down, _ in down = true }
            .onChanged { drag in
                guard power.speed > 0 else { return }
                pop(from: lastTouch ?? drag.startLocation, to: drag.location, in: layout)
                lastTouch = drag.location
            }
            .onEnded { drag in
                defer { lastTouch = nil }
                if let lastTouch, drag.location != lastTouch {
                    pop(from: lastTouch, to: drag.location, in: layout)
                }
            }
    }

    private func pop(from a: CGPoint, to b: CGPoint, in layout: BubbleLayout) {
        guard power.speed > 0 else { return }
        let count = meadow.sweep(from: a, to: b, in: layout)
        guard count > 0 else { return }
        // One bubble is a tap: felt, not heard. A linked pair rings.
        if count > 1 { cues.play(.gold, volume: power.effectsVolume, allowed: mayPlayCue) } else { cues.tap() }
    }

    private func sky(in size: CGSize) -> some View {
        ZStack {
            Color(red: 0.59, green: 0.81, blue: 1)
            if let image = bubbleArt["bubbles-sky"] {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height, alignment: size.width > size.height ? .center : .bottom)
            }
            if meadow.justMissed {
                LinearGradient(colors: [.red.opacity(0.27), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: size.height * 0.17)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func echo(in size: CGSize) -> some View {
        let d = min(size.width * 0.32, size.height * 0.232)
        let happy = !meadow.bursts.isEmpty && !reduceMotion
        return ZStack {
            Ellipse().fill(.black.opacity(0.15)).frame(width: d * 0.79, height: d * 0.12)
                .blur(radius: 3).offset(y: d * 0.45)
            Image(happy ? "echo-cheer" : "echo-welcome").resizable().scaledToFit()
                .frame(width: d, height: d)
            if let wand = bubbleArt["bubbles-wand"] {
                Image(uiImage: wand).resizable().scaledToFit()
                    .frame(width: d * 0.68, height: d * 0.68)
                    .rotationEffect(.degrees(happy ? 8 : -12))
                    .offset(x: d * 0.58, y: -d * 0.18)
            }
        }
        .position(x: d * 0.61, y: size.height - d * 0.58)
    }

    private func invitation(in size: CGSize) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.tap.fill")
            Text("Tap or swipe to pop")
        }
        .font(.system(size: min(20, max(14, size.width * 0.045)), weight: .heavy, design: .rounded))
        .foregroundStyle(Color(red: 0.11, green: 0.23, blue: 0.4))
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.white.opacity(0.96), in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 3, y: 3)
        .position(x: size.width / 2, y: max(21, size.height * 0.071))
    }

    private func tint(_ group: BubbleGroup) -> Color {
        if group.twins { return Color(red: 1, green: 0.68, blue: 0.05) }
        switch group.id % 4 {
        case 0: return Color(red: 0.97, green: 0.23, blue: 0.55)
        case 1: return Color(red: 0.02, green: 0.72, blue: 0.81)
        case 2: return Color(red: 0.54, green: 0.29, blue: 1)
        default: return Color(red: 0.11, green: 0.77, blue: 0.46)
        }
    }

    private func bubbles(_ group: BubbleGroup, in layout: BubbleLayout) -> some View {
        let centers = layout.centers(group)
        let side = layout.diameter
        return ZStack {
            if group.twins {
                Capsule().fill(Color.orange).frame(width: side * 0.53, height: side * 0.125)
                    .overlay(Capsule().stroke(.white, lineWidth: 2))
                    .position(x: (centers[0].x + centers[1].x) / 2, y: centers[0].y)
            }
            ForEach(centers.indices, id: \.self) { index in
                bubble(group, diameter: side).position(centers[index])
            }
        }
    }

    private func bubble(_ group: BubbleGroup, diameter d: CGFloat) -> some View {
        let color = tint(group)
        let escaping = group.y < 0.135 && !voiceOver
        return ZStack {
            Circle().fill(RadialGradient(colors: [.white.opacity(0.32), color.opacity(0.54), color.opacity(0.8)],
                                         center: .init(x: 0.41, y: 0.38),
                                         startRadius: 1, endRadius: d * 0.6))
            if let image = bubbleArt["bubble"] {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(width: d * 1.04, height: d * 1.11).offset(y: d * 0.04)
            } else {
                Circle().strokeBorder(.white, lineWidth: 3)
                Ellipse().fill(.white.opacity(0.91)).frame(width: d * 0.27, height: d * 0.13)
                    .rotationEffect(.degrees(-39)).offset(x: -d * 0.19, y: -d * 0.23)
            }
            if group.twins {
                Image("flying-star").resizable().scaledToFit().frame(width: d * 0.5, height: d * 0.5)
            }
            if escaping || power.slowing {
                Circle().stroke(escaping ? Color(red: 0.99, green: 0.4, blue: 0.31) : .yellow, lineWidth: 3)
            }
        }
        .frame(width: d, height: d)
        .shadow(color: color.opacity(0.31), radius: 5, y: 4)
    }

    private func droplets(_ burst: BubbleMeadow.Burst, in layout: BubbleLayout) -> some View {
        let centers = layout.centers(burst.group)
        let t = burst.age / 0.38
        let d = layout.diameter
        let radius = d * (reduceMotion ? 0.42 : 0.24 + 0.58 * (1 - (1 - t) * (1 - t)))
        return ForEach(centers.indices, id: \.self) { index in
            ZStack {
                Circle().stroke(.white, lineWidth: 3)
                    .frame(width: radius * 1.45, height: radius * 1.45)
                ForEach(0..<8, id: \.self) { i in
                    let angle = Double(i) * .pi / 4
                    Circle().fill(i.isMultiple(of: 2) ? tint(burst.group) : .white)
                        .frame(width: d * 0.13, height: d * 0.13)
                        .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                }
            }
            .opacity(1 - t)
            .position(centers[index])
        }
    }
}
