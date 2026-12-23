#if DEBUG || SONA_STUDIO
import SwiftUI

/// Presented only after the enclosing world has released this turn.
@MainActor struct StudioSportsBoard: View {
    let activity: StudioActivity
    let level: StudioLevel
    let index: Int
    let simple: Bool
    let paints: [String:Int]
    let onReady: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let kind = StudioSportCourse.Kind(rawValue: level.engine) {
            let course = StudioSportCourse(kind: kind, seed: level.seed, goal: level.goal,
                variant: level.variant, obstacle: level.obstacle,
                difficulty: activity.worldDesign.difficulty, simple: simple)
            SportsRound(theme: SportsTheme(activity: activity, index: index, paints: paints, level: level),
                        course: course, reduced: reduced, voiceOver: voiceOver, typeSize: typeSize, onReady: onReady)
                .id("\(activity.id)-\(index)-\(level.seed)-\(level.engine)")
        }
    }
}

private struct SportsTheme {
    let activity: StudioActivity
    let index: Int
    let paints: [String:Int]
    let level: StudioLevel
    var step: StudioStep { activity.steps[index] }
    var colors: [String] { activity.worldDesign.colors }
    var ink: Color { StudioArt.color(colors, 6) }
}

@MainActor private struct SportsRound: View {
    let theme: SportsTheme
    let onReady: (Bool) -> Void
    @State private var game: StudioSportsMatch
    @Environment(\.scenePhase) private var scene
    let reduced: Bool
    let voiceOver: Bool
    let typeSize: DynamicTypeSize
    @GestureState private var touching = false
    @State private var initialScore: Int?
    @State private var delivered = false

    init(theme: SportsTheme, course: StudioSportCourse, reduced: Bool, voiceOver: Bool,
         typeSize: DynamicTypeSize, onReady: @escaping (Bool) -> Void) {
        self.theme = theme
        self.reduced = reduced
        self.voiceOver = voiceOver
        self.typeSize = typeSize
        self.onReady = onReady
        var first = StudioSportsMatch(course)
        first.configure(reduceMotion: reduced, accessible: voiceOver || typeSize.isAccessibilitySize)
        _game = State(initialValue: first)
    }

    private var ticking: Bool { scene == .active && game.animating }
    private var kind: StudioSportCourse.Kind { game.course.kind }
    private var level: StudioLevel { theme.level }
    private var name: String { StudioEngine.names[level.engine] ?? "Play" }

    var body: some View {
        VStack(spacing: 9) {
            header
            arena
            Text(hint)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 37)
                .accessibilityIdentifier("studio-sports-hint")
            if !game.finished { controls }
        }
        .foregroundStyle(theme.ink)
        .frame(maxWidth: 464)
        .onChange(of: reduced) { _ in configure() }
        .onChange(of: voiceOver) { _ in configure() }
        .onChange(of: typeSize) { _ in configure() }
        .onChange(of: scene) { next in
            if next != .active, game.moving, !game.paused { game.togglePause() }
        }
        .onChange(of: touching) { down in if !down { initialScore = nil } }
        .onChange(of: game.finished) { done in
            guard done && !delivered else { return }
            delivered = true
            onReady(true)
        }
        .task(id: ticking) {
            guard ticking else { return }
            var previous = Date()
            while !Task.isCancelled && ticking {
                do { try await Task.sleep(nanoseconds: 16_666_667) } catch { return }
                guard !Task.isCancelled && ticking else { return }
                let now = Date()
                game.advance(now.timeIntervalSince(previous))
                previous = now
            }
        }
    }

    private func configure() {
        // At accessibility sizes the meter and controls may be separated
        // by scrolling. Keep decisions untimed even without VoiceOver.
        game.configure(reduceMotion: reduced, accessible: voiceOver || typeSize.isAccessibilitySize)
    }

    @ViewBuilder private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) { title }
                HStack(spacing: 8) { tally; Spacer(); pause }
            }
        } else {
            HStack(spacing: 8) { title; Spacer(minLength: 0); tally; pause }
        }
    }

    @ViewBuilder private var title: some View {
        Text(theme.step.item).font(.system(size: 23)).accessibilityHidden(true)
        Text(name).font(.system(.headline, design: .rounded).weight(.heavy))
            .lineLimit(2).minimumScaleFactor(0.84)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var tally: some View {
        HStack(spacing: 5) {
            Canvas { c, _ in
                SportBrush(c, theme.colors, level).reward(at: .init(12, 12), size: 11)
            }.frame(width: 24, height: 24)
            Text("\(game.score) / \(game.course.goal)")
                .font(.system(.callout, design: .rounded).weight(.heavy)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 5).padding(.horizontal, 9)
        .background(.white, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(game.score) of \(game.course.goal)")
    }

    @ViewBuilder private var pause: some View {
        if game.finished {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 25, weight: .bold)).foregroundStyle(SonaPalette.teal).frame(width: 44, height: 44)
                .accessibilityLabel("Finished")
        } else {
            Button { game.togglePause() } label: {
                Image(systemName: game.paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 19, weight: .bold))
                    .frame(width: 44, height: 44).background(.white, in: Circle())
            }
            .accessibilityLabel(game.paused ? "Resume game" : "Pause game")
            .accessibilityIdentifier("studio-sports-pause")
        }
    }

    private var arena: some View {
        Color.clear.aspectRatio(1.5, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let size = geometry.size
                    let scale = size.width / 360
                    SportsScene(theme: theme, game: game)
                        .frame(width: 360, height: 240)
                        .scaleEffect(scale, anchor: .topLeading)
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                        .contentShape(Rectangle())
                        .gesture(touch(in: size))
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                if game.paused {
                    ZStack {
                        theme.ink.opacity(0.55)
                        Button { game.togglePause() } label: {
                            Label("Resume", systemImage: "play.fill")
                                .font(.system(.headline, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.52)
                                .padding(.horizontal, 16).frame(minHeight: 52)
                                .background(SonaPalette.yellow, in: Capsule())
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 23))
            .overlay(RoundedRectangle(cornerRadius: 23).stroke(theme.ink.opacity(0.12), lineWidth: 1))
            .shadow(color: theme.ink.opacity(0.12), radius: 4, y: 3)
    }

    private func touch(in size: CGSize) -> some Gesture {
        func point(_ location: CGPoint) -> SportPoint {
            SportPoint(360 * location.x / max(1, size.width), 240 * location.y / max(1, size.height))
        }
        func dragged(_ value: DragGesture.Value) -> Bool {
            hypot(value.translation.width, value.translation.height) > 9
        }
        return DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { touch in
                guard scene == .active && !game.paused else { return }
                if initialScore == nil { initialScore = game.canPoint || game.canAct ? game.score : -1 }
                guard initialScore == game.score else { return }
                if kind == .volley || dragged(touch) { game.point(at: point(touch.location)) }
            }
            .onEnded { touch in
                defer { initialScore = nil }
                guard scene == .active && !game.paused && initialScore == game.score else { return }
                let p = point(touch.location)
                switch kind {
                case .putt, .bowling:
                    game.point(at: p)
                    if dragged(touch) { game.play() }
                case .volley: break // The first touch or slide already moved the paddle.
                case .skate: game.play()
                case .hoops:
                    if p.y >= 194 || dragged(touch) { game.point(at: p) }
                    else { game.play() }
                }
            }
    }

    private var hint: String {
        if game.finished {
            switch kind {
            case .putt: return "Every flag reached!"
            case .bowling: return game.pins.rolls == 1 ? "Strike! All the pins are down." : "You cleared the lane!"
            case .volley: return "What a rally! You returned every ball."
            case .skate: return "You landed every jump!"
            case .hoops: return "You made every basket!"
            }
        }
        if game.paused { return "Game paused. Your score is safe." }
        switch kind {
        case .putt:
            let g = game.golf
            if g.sunk > 0 { return g.strokes == 1 ? "Hole in one!" : "In the cup!" }
            if g.moving { return g.rebounds > 0 ? "Off the bumper!" : "Rolling toward the flag…" }
            if voiceOver { return "Putt to follow the clear path. Each flag may take a few shots." }
            if !g.ready { return "Tap a spot ahead of the ball, or try a hint." }
            if g.aim != g.cup { return "Putt to the marker, or tap a new spot." }
            if !g.clear(from: g.ball, to: g.cup) { return "Tap a spot around the bumper, or try a hint." }
            return "Putt toward the flag. Drag and release to aim your own shot."
        case .bowling:
            let g = game.pins
            if g.rolling { return g.lastHit > 0 ? "Down they go!" : "Here comes the ball!" }
            if g.rolls > 0 && g.lastHit == 0 { return "Almost! Choose a pin and roll again." }
            if voiceOver { return "Your shot is aimed at a standing pin. Roll to bowl." }
            if g.score > 0 { return "Pick another pin and roll!" }
            return "Tap a pin and roll, or swipe up the lane."
        case .volley:
            let lane = game.volley.destination + 1
            if game.volley.successful { return "Great return!" }
            if game.volley.retrying && game.volley.waiting { return "Take your time. Move to lane \(lane)." }
            return "Move under the ball. Pick lane \(lane)!"
        case .skate:
            let g = game.skate
            switch g.state {
            case .start: return game.score == 0 ? "Ride, then jump from the yellow strip!" : "Ready for the next jump?"
            case .retry: return "Try again. We’ll stop at the yellow strip."
            case .linedUp: return "You’re lined up. Jump now!"
            case .finished, .landing: return "Great landing!"
            case .braking: return "Let’s give it another go."
            case .riding:
                if g.earned { return "You got it!" }
                if g.buffered { return "Jump queued. Get ready!" }
                if g.airborne { return g.spinning ? "What a flip!" : "Flying high!" }
                return g.inZone ? "Jump now!" : "Jump when you reach the yellow strip."
            }
        case .hoops:
            let g = game.hoops
            if g.shooting { return g.made ? "Swish!" : "Up it goes!" }
            if let short = g.short {
                return short ? "A little short. Your next shot is lined up!" : "So close! Your next shot is lined up."
            }
            if g.lockedOn && g.inside { return "You’re lined up. Shoot!" }
            if g.manual { return "Move the dot into the box, then shoot." }
            return "Shoot when the gold dot is inside the green box."
        }
    }

    @ViewBuilder private var controls: some View {
        if kind == .volley {
            HStack(spacing: 5) {
                ForEach(0..<game.volley.count, id: \.self) { i in
                    let target = game.volley.destination == i
                    Button { game.play(lane: i) } label: {
                        Text(String(i + 1)).font(.system(.headline, design: .rounded).weight(.heavy))
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, minHeight: 47)
                            .background(target ? SonaPalette.yellow : Color.white, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .stroke(target ? theme.ink : theme.ink.opacity(0.12), lineWidth: target ? 2 : 1))
                    }
                    .accessibilityLabel(target ? "Lane \(i + 1), ball lands here" : "Lane \(i + 1)")
                    .accessibilityValue(game.volley.lane == i ? "Your lane" : "")
                    .accessibilityIdentifier("studio-sports-lane-\(i)")
                    .disabled(!game.canAct)
                }
            }.environment(\.layoutDirection, .leftToRight)
        } else if typeSize.isAccessibilitySize {
            VStack(spacing: 7) { tools }
        } else {
            HStack(spacing: 7) { tools }
        }
    }

    @ViewBuilder private var tools: some View {
        switch kind {
        case .putt:
            button("Hint", "lightbulb.fill", available: game.canPoint) { game.useGuide() }
            button("Putt", "flag.fill", primary: true, available: game.canAct) { game.play() }
        case .bowling:
            button("Aim", "scope", available: game.canAct) { game.useGuide() }
                .accessibilityLabel("Aim at next pin")
            let curve = game.pins.curve
            let symbol = curve == 0 ? "arrow.up" : (curve > 0 ? "arrow.turn.up.right" : "arrow.turn.up.left")
            button("Spin", symbol, available: game.canAct) { game.hook() }
                .accessibilityValue(curve == 0 ? "Straight" : (curve > 0 ? "Curves right" : "Curves left"))
            button("Roll", "circle.fill", primary: true, available: game.canAct) { game.play() }
        case .skate:
            let g = game.skate
            let riding = g.state == .riding || g.state == .linedUp
            let word = g.airborne ? "Flip" : (riding ? "Jump" : (g.state == .retry ? "Try again" : "Ride"))
            let canJump = !g.buffered && !g.spinning && (!g.airborne || g.velocity > 0)
            if !game.wait && !g.retrying && !g.airborne {
                button("Wait for me", "hand.raised.fill", available: game.canAct) { game.useGuide() }
            }
            button(word, riding ? "arrow.up" : "play.fill", primary: true, available: game.canAct && canJump) { game.play() }
        case .hoops:
            button("Line up", "scope", available: game.canAct) { game.useGuide() }
            button("Shoot", "arrow.up.right", primary: true, available: game.canAct, highlight: game.hoops.inside) { game.play() }
        case .volley: EmptyView()
        }
    }

    private func button(_ word: String, _ icon: String, primary: Bool = false, available: Bool,
                        highlight: Bool = false, perform: @escaping () -> Void) -> some View {
        let tone = primary ? (highlight ? SonaPalette.yellow : SonaPalette.teal) : Color.white
        return Button(action: perform) {
            HStack(spacing: 5) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: icon).font(.system(.subheadline, design: .rounded).weight(.bold))
                }
                Text(word).font(.system(.body, design: .rounded).weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(available && primary && !highlight ? Color.white : theme.ink)
            .padding(.horizontal, 5).padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 47)
            .background(available ? tone : SonaPalette.mint.opacity(0.65), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(theme.ink.opacity(0.12), lineWidth: 1))
            .shadow(color: theme.ink.opacity(0.12), radius: 1, y: 2)
        }
        .accessibilityIdentifier("studio-sports-" + word.lowercased().replacingOccurrences(of: " ", with: "-"))
        .disabled(!available)
    }
}

@MainActor private struct SportsScene: View {
    let theme: SportsTheme
    let game: StudioSportsMatch
    private var kind: StudioSportCourse.Kind { game.course.kind }
    private var backdrop: String { "/assets/crafted/customize-" + theme.step.world + "-v2.webp" }
    private var level: StudioLevel { theme.level }

    var body: some View {
        ZStack {
            NativeSetupArtworkImage(path: backdrop, contentMode: .fill)
                .frame(width: 360, height: 240)
                .scaleEffect(1.07)
                .offset(x: Double(level.scene.layout) * 4 - 6 - (kind == .skate ? game.skate.travel * 0.022 : 0))
                .clipped()
            Canvas { context, _ in
                let b = SportBrush(context, theme.colors, level)
                b.weather()
                switch kind {
                case .putt: b.fairway(game.golf)
                case .bowling: b.alley(game.pins)
                case .volley: b.court(game.volley)
                case .skate: b.park(game.skate)
                case .hoops: b.arena(game.hoops)
                }
            }
            banner
            buddy
            Canvas { context, _ in
                let b = SportBrush(context, theme.colors, level)
                switch kind {
                case .putt: b.putting(game.golf)
                case .bowling: b.rolling(game.pins)
                case .volley: b.returning(game.volley)
                case .skate: b.skateboard(game.skate)
                case .hoops: b.shooting(game.hoops)
                }
            }
            if game.finished {
                theme.ink.opacity(0.38)
                Canvas { context, _ in
                    let b = SportBrush(context, theme.colors, level)
                    b.glow(.init(180, 120), 110, .white.opacity(0.95))
                    b.burst(.init(180, 120), 99)
                    for i in 0..<game.course.goal {
                        let x = 180 + (Double(i) - Double(game.course.goal - 1) / 2) * 38
                        b.reward(at: .init(x, 194), size: 18)
                    }
                }
                character(true, at: .init(180, 104), height: 134)
            }
        }
    }

    private var badge: some View {
        StudioVehicle(picture: level.scene.motif, paints: theme.paints, palette: theme.colors,
                      filled: true, decals: theme.activity.decals)
    }

    @ViewBuilder private var banner: some View {
        if kind == .putt {
            badge.frame(width: 93, height: 69).opacity(0.19).position(x: 180, y: 123)
        } else {
            let w = kind == .bowling ? 38.0 : 52.0
            let x = kind == .bowling ? 21.0 : 40.0
            ZStack {
                Canvas { context, _ in
                    let b = SportBrush(context, theme.colors, level)
                    let ribbon = b.path([.zero, .init(w, 0), .init(w, w * 0.82), .init(w * 0.5, w), .init(0, w * 0.82), .zero])
                    b.fill(ribbon, b.ice)
                    b.line(ribbon, b.indigo.opacity(0.48), 2.2)
                    b.fill(b.box(0, 0, w, 6), b.accent)
                }
                badge.frame(width: w * 0.97)
            }
            .frame(width: w, height: w)
            .shadow(color: theme.ink.opacity(0.19), radius: 2, y: 2)
            .position(x: x, y: w * 0.5)
        }
    }

    @ViewBuilder private var buddy: some View {
        if !game.finished {
            switch kind {
            case .putt:
                let g = game.golf
                character(g.sunk > 0, at: g.caddy, height: 53)
                    .opacity((g.ball - g.caddy).length < 30 ? 0.35 : 1)
            case .bowling:
                character(game.pins.lastHit > 0, at: .init(33, 183), height: 73)
            case .volley:
                character(game.volley.successful, at: .init(game.volley.paddleX, 181), height: 57)
            case .skate:
                let g = game.skate
                let tilt = g.airborne ? -g.velocity / 1900 : (g.state == .braking ? -0.17 : 0.0)
                character(g.airborne, at: g.board - SportPoint(0, 46), height: 71, rotation: tilt)
            case .hoops:
                character(game.hoops.made, at: .init(39, 145), height: 79)
            }
        }
    }

    private func character(_ happy: Bool, at point: SportPoint, height: Double, rotation: Double = 0) -> some View {
        let path = "/assets/crafted/buddy-" + theme.activity.buddy + (happy ? "-cheer.webp" : "-rest.webp")
        return NativeSetupArtworkImage(path: path)
            .frame(width: height, height: height)
            .shadow(color: theme.ink.opacity(0.22), radius: 2, y: 2)
            .rotationEffect(.radians(rotation))
            .position(point.cg)
    }
}
#endif
