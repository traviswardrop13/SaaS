import SwiftUI

/// Echo asks for a picture. Take as long as you need to choose a plate.
struct LiveFeedBoard: View {
    let onLoss: () -> Void
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.arcadeStartingHearts) private var startingHearts
    @Environment(\.mayPlayArcadeCue) private var mayPlayCue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @StateObject private var cues = ArcadeCuePlayer()
    @State private var wheel = PicnicWheel()
    @State private var feedArt: [String: UIImage] = [:]
    @State private var grab: Grab?
    @GestureState private var pressing = false

    private struct Grab {
        let fruit: PicnicFruit?
        var point: CGPoint
    }

    var body: some View {
        ArcadeRunSurface(game: .feed, playing: wheel.started, hearts: wheel.hearts,
                         score: wheel.score, onLoss: onLoss, tick: step) {
            GeometryReader { proxy in
                let layout = PicnicLayout(proxy.size)
                ZStack {
                    Color(red: 0.77, green: 0.89, blue: 0.63)
                    if let picnic = feedArt["picnic-game"] {
                        Image(uiImage: picnic).resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    }
                    echo(in: layout)
                    wish(in: layout)
                    servingTray(in: layout)
                    ForEach(wheel.plates, id: \.self) { fruit in
                        plate(fruit, in: layout)
                    }
                    if wheel.score == 0 && !layout.sideBySide {
                        invitation(in: proxy.size)
                    }
                    if let fruit = grab?.fruit, let point = grab?.point {
                        snack(fruit, diameter: layout.plateSize * 0.9)
                            .position(x: point.x, y: point.y - layout.plateSize * 0.22)
                    } else if let response = wheel.response, response.served {
                        delivery(response, in: layout)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .contentShape(Rectangle())
                .gesture(feedGesture(in: layout))
                .onChange(of: pressing) { if !$0 { grab = nil } }
                .onChange(of: power.speed > 0) { if !$0 { grab = nil } }
                .onChange(of: proxy.size) { _ in grab = nil }
                .accessibilityRepresentation {
                    VStack {
                        Text("Echo wants \(wheel.request.rawValue).")
                        ForEach(wheel.plates, id: \.self) { fruit in
                            Button("Feed \(fruit.rawValue)") {
                                let point = wheel.center(of: fruit, in: layout)
                                feed(fruit, from: point, to: point, in: layout)
                            }
                            .disabled(wheel.response != nil)
                        }
                    }
                }
            }
        }
        .onAppear { if !wheel.started { wheel = PicnicWheel(hearts: startingHearts) } }
        .task {
            for name in ["picnic-game", "echo-think"] {
                let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(name).webp")
                guard !Task.isCancelled else { return }
                feedArt[name] = image
            }
        }
        .task { await cues.prepare() }
    }

    private func step(_ dt: Double, _ power: NativeArcadePowerEffect) {
        guard wheel.started else { return }
        wheel.advance(dt: dt, speed: power.speed * (reduceMotion ? 0.55 : 1), stationary: voiceOver)
    }

    private func feedGesture(in layout: PicnicLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($pressing) { _, active, _ in active = true }
            .onChanged { drag in
                guard power.speed > 0 else { return }
                if grab == nil {
                    grab = Grab(fruit: wheel.pick(at: drag.startLocation, in: layout), point: drag.location)
                } else {
                    grab?.point = drag.location
                }
            }
            .onEnded { drag in
                defer { grab = nil }
                guard let fruit = grab?.fruit else { return }
                feed(fruit, from: drag.startLocation, to: drag.location, in: layout)
            }
    }

    private func feed(_ fruit: PicnicFruit, from start: CGPoint, to end: CGPoint, in layout: PicnicLayout) {
        let hearts = wheel.hearts
        guard power.speed > 0, wheel.offer(fruit, from: start, to: end, in: layout) else { return }
        if wheel.response?.served == true {
            let cue: ArcadeCue = wheel.score.isMultiple(of: 5) ? .cheer : .star((wheel.score - 1) % 5)
            cues.play(cue, volume: power.effectsVolume, allowed: mayPlayCue)
        } else if wheel.hearts < hearts {
            cues.play(.bump, volume: power.effectsVolume, allowed: mayPlayCue)
        }
    }

    private func invitation(in size: CGSize) -> some View {
        Text(wheel.response?.served == false ? "Try the glowing plate" : "Match Echo’s snack")
            .font(.system(size: min(20, max(14, size.width * 0.045)), weight: .heavy, design: .rounded))
            .foregroundStyle(Color(red: 0.10, green: 0.26, blue: 0.29))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 16).padding(.vertical, 7)
            .background(.white.opacity(0.97), in: Capsule())
            .shadow(color: .black.opacity(0.14), radius: 3, y: 3)
            .position(x: size.width / 2, y: max(21, size.height * 0.053))
    }

    private func echo(in layout: PicnicLayout) -> some View {
        let eating = wheel.response?.served == true
        let happy = eating && (reduceMotion || wheel.age > 0.29)
        let bounce = sin((wheel.age - 0.29) * .pi / 0.39)
        let lift: CGFloat = happy && !reduceMotion ? bounce * layout.echoSize * 0.06 : 0
        return Group {
            if happy {
                Image("echo-cheer").resizable().scaledToFit()
            } else if grab?.fruit != nil || eating {
                Image("echo-talk").resizable().scaledToFit()
            } else if let thinking = feedArt["echo-think"] {
                Image(uiImage: thinking).resizable().scaledToFit()
            } else {
                Image("echo-welcome").resizable().scaledToFit()
            }
        }
        .frame(width: layout.echoSize, height: layout.echoSize)
        .shadow(color: .black.opacity(0.16), radius: 4, y: 5)
        .position(x: layout.echo.x, y: layout.echo.y - lift)
    }

    private func wish(in layout: PicnicLayout) -> some View {
        let d = layout.wishSize
        let served = wheel.response?.served == true
        return ZStack {
            Circle().fill(.white).frame(width: d * 0.105)
                .offset(x: -d * 0.47, y: d * 0.46)
            Circle().fill(.white).frame(width: d * 0.18)
                .offset(x: -d * 0.34, y: d * 0.35)
            Circle().fill(Color(red: 0.95, green: 0.89, blue: 0.76)).offset(y: 4)
            Circle().fill(.white)
            Circle().inset(by: 6).stroke(Color(red: 1, green: 0.86, blue: 0.49),
                                         style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 6]))
            if served && wheel.age > 0.29 {
                Image(systemName: "heart.fill")
                    .font(.system(size: d * 0.55, weight: .bold))
                    .foregroundStyle(Color(red: 1, green: 0.29, blue: 0.41))
            } else {
                snack(wheel.request, diameter: d * 0.69)
            }
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.16), radius: 4, y: 4)
        .position(layout.wish)
    }

    private func servingTray(in layout: PicnicLayout) -> some View {
        let frame = layout.tray
        let rim = max(6, frame.height * 0.047)
        let honey = Color(red: 0.88, green: 0.54, blue: 0.21)
        let gold = Color(red: 1, green: 0.84, blue: 0.36)
        let light = Color(red: 0.49, green: 0.86, blue: 0.77)
        let deep = Color(red: 0.14, green: 0.63, blue: 0.60)
        return ZStack {
            Ellipse().fill(Color(red: 0.60, green: 0.32, blue: 0.14)).offset(y: rim * 0.55)
            Ellipse().fill(LinearGradient(colors: [honey, .yellow, honey], startPoint: .top, endPoint: .bottom))
            Ellipse().strokeBorder(power.slowing ? gold : .white.opacity(0.68), lineWidth: rim * 0.38)
            Ellipse().inset(by: rim).fill(LinearGradient(colors: [deep, light],
                                                         startPoint: .top, endPoint: .bottom))
            Ellipse().inset(by: rim * 1.55)
                .stroke(.white.opacity(0.72), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 7]))
            Image("flying-star").resizable().scaledToFit()
                .frame(width: layout.plateSize * 0.58, height: layout.plateSize * 0.58)
                .shadow(color: .black.opacity(0.18), radius: 2, y: 3)
        }
        .frame(width: frame.width, height: frame.height)
        .shadow(color: .black.opacity(0.24), radius: 5, y: 7)
        .position(x: frame.midX, y: frame.midY)
    }

    private func plate(_ fruit: PicnicFruit, in layout: PicnicLayout) -> some View {
        let d = layout.plateSize
        let retry = wheel.response?.served == false
        let marked = retry && fruit == wheel.request
        let served = wheel.response?.served == true && fruit == wheel.response?.fruit
        let wrong = retry && fruit == wheel.response?.fruit
        let wiggle = wrong && !reduceMotion ? 6 * sin(36 * wheel.age) * max(0, 1 - 3 * wheel.age) : 0
        return ZStack {
            Circle().fill(Color(red: 0.75, green: 0.86, blue: 0.88)).offset(y: 3)
            Circle().fill(.white)
            Circle().inset(by: d * 0.07).stroke(Color(red: 0.79, green: 0.89, blue: 0.93), lineWidth: 2)
            if marked {
                Circle().stroke(.yellow, lineWidth: 5).shadow(color: .yellow, radius: 7)
            }
            if !served && grab?.fruit != fruit {
                snack(fruit, diameter: d * 0.79).offset(x: wiggle)
            }
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.21), radius: 3, y: 4)
        .position(wheel.center(of: fruit, in: layout))
    }

    @ViewBuilder
    private func delivery(_ response: PicnicWheel.Response, in layout: PicnicLayout) -> some View {
        if !reduceMotion && wheel.age < 0.33 {
            let t = wheel.age / 0.33
            let x = response.origin.x + (layout.beak.x - response.origin.x) * t
            let y = response.origin.y + (layout.beak.y - response.origin.y) * t
            snack(response.fruit, diameter: layout.plateSize * 0.84 * (1 - t * t))
                .position(x: x, y: y - sin(.pi * t) * layout.plateSize * 0.8)
        }
    }

    private func snack(_ fruit: PicnicFruit, diameter: CGFloat) -> some View {
        Image("fruit-\(fruit.rawValue)").resizable().scaledToFit()
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.2), radius: 2, y: 3)
    }
}
