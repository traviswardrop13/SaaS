#if DEBUG || SONA_STUDIO
import SwiftUI

/// The parent provides only an already earned turn. A completed challenge
/// enables its next button. Nothing here can start a microphone or issue reps.
@MainActor struct StudioRideBoard: View {
    let activity: StudioActivity
    let index: Int
    let simple: Bool
    let paints: [String:Int]
    let onReady: (Bool) -> Void

    var body: some View {
        let kit = RideTheme(activity: activity, index: index, simple: simple, paints: paints)
        Group {
            switch activity.route[index] {
            case "build": AssemblyGame(theme: kit, onReady: onReady)
            case "trail": TrailGame(theme: kit, onReady: onReady)
            case "race": RaceGame(theme: kit, onReady: onReady)
            default: EmptyView()
            }
        }
        .id("\(activity.id)-\(index)")
        .buttonStyle(.plain)
        .frame(maxWidth: 500)
    }
}

private struct RideTheme {
    let activity: StudioActivity
    let index: Int
    let simple: Bool
    let paints: [String:Int]
    var design: StudioDesign { activity.worldDesign }
    var stage: Int { activity.play == "world" ? 0 : index }
    var backdrop: String { "customize-" + activity.steps[index].world }
    var level: Int {
        if simple || design.difficulty == "easy" { return 0 }
        return design.difficulty == "tricky" ? 2 : 1
    }
    var accent: Color {
        switch design.palette {
        case "berry": return Color(red: 0.55, green: 0.17, blue: 0.48)
        case "sunset": return Color(red: 0.70, green: 0.28, blue: 0.10)
        case "mint": return SonaPalette.teal
        default: return Color(red: 0.10, green: 0.35, blue: 0.66)
        }
    }
    var finalTurn: Bool { index + 1 == activity.steps.count }
    var finish: String {
        if !finalTurn {
            return activity.route[index] == "trail" ? "You found the way!" : "You finished this lap!"
        }
        switch design.mission {
        case "rescue": return "You brought your friend home!"
        case "deliver": return "Delivery complete!"
        default: return "You found every treasure!"
        }
    }
    func prize(_ i: Int, total: Int) -> String {
        if i + 1 == total {
            if design.mission == "deliver" { return finalTurn ? "🏡" : "📦" }
            if design.mission == "rescue" {
                // Preserve the requested friend, separate from the vehicle's driver.
                let friends = ["puppies":"🐶", "cats":"🐱", "dinosaurs":"🦕", "dragons":"🐲",
                               "penguins":"🐧", "mermaids":"🧜‍♀️", "whales":"🐳", "dolphins":"🐬",
                               "turtles":"🐢", "bunnies":"🐰", "horses":"🐴", "robots":"🤖", "unicorns":"🦄"]
                return activity.interests.compactMap { friends[$0] }.first ?? "✨"
            }
        }
        return activity.steps[(index+i) % activity.steps.count].item
    }

    @MainActor func marker(_ i: Int, total: Int, size: CGFloat) -> some View {
        Text(prize(i, total: total)).font(.system(size: size))
    }
    @MainActor func ride(_ picture: String? = nil) -> some View {
        StudioVehicle(picture: picture ?? design.vehicle, paints: paints, palette: design.colors, filled: true, decals:activity.decals)
            .accessibilityHidden(true)
    }
}

private struct RideCaption: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(SonaPalette.ink)
            Text(detail).font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(SonaPalette.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct RideScene<Content: View>: View {
    let theme: RideTheme
    let ratio: CGFloat
    let content: (CGSize) -> Content

    var body: some View {
        GeometryReader { box in
            ZStack {
                Image(theme.backdrop).resizable().scaledToFill()
                    .frame(width: box.size.width, height: box.size.height)
                    .accessibilityHidden(true)
                Color.black.opacity(0.12)
                content(box.size)
            }
            .frame(width: box.size.width, height: box.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white, lineWidth: 3))
            .shadow(color: Color.black.opacity(0.10), radius: 5, y: 3)
        }
        .aspectRatio(ratio, contentMode: .fit)
    }
}

@MainActor private struct AssemblyGame: View {
    let theme: RideTheme
    let onReady: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var kit: StudioRideKit
    @State private var choice: Int?
    @State private var miss: Int?
    @GestureState private var dragged: Int?
    @GestureState private var pointer: CGPoint = .zero
    @Namespace private var table

    init(theme: RideTheme, onReady: @escaping (Bool)->Void) {
        self.theme = theme
        self.onReady = onReady
        _kit = State(initialValue: StudioRideKit(level: theme.level, stage: theme.stage))
    }

    private var picture: String { theme.activity.picture(at: theme.index) }
    private var selected: Int? { dragged ?? choice }
    private var title: String {
        if kit.solved { return "Your \(picture) is ready!" }
        if miss != nil { return "Try another spot." }
        return selected != nil ? "Where does this piece go?" : "Build your \(picture)"
    }

    var body: some View {
        VStack(spacing: 10) {
            RideCaption(title: title, detail: kit.solved ? "All \(kit.count) pieces fit." : "Pick a piece below, then tap its spot.")
            GeometryReader { geo in
                let width = geo.size.width
                let size = CGSize(width: width, height: width * 0.75)
                let thumb = width * (kit.count == 2 ? 0.44 : kit.count == 4 ? 0.36 : 0.31)
                ZStack(alignment: .topLeading) {
                    assembly(size)
                    if !kit.solved {
                        tray(thumb, width: width)
                            .frame(width: width)
                            .offset(y: size.height + 9)
                    }
                    if let dragged {
                        slice(dragged, width: width)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                            .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                            .position(pointer)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: width, height: geo.size.height, alignment: .topLeading)
                .coordinateSpace(name: table)
            }
            .aspectRatio(kit.solved ? 4.0/3.0 : kit.count == 2 ? 0.89 : kit.count == 4 ? 0.724 : 0.76, contentMode: .fit)
            .frame(maxWidth: 380)
        }
        .onChange(of: kit.solved, perform: onReady)
    }

    // Use the same illustrated backdrop on every piece. Even a corner
    // beside a narrow wing has something recognizable for the child to match.
    private func illustration(width: CGFloat) -> some View {
        ZStack {
            Image(theme.backdrop).resizable().scaledToFill()
                .frame(width: width, height: width * 0.75)
                .opacity(0.78)
            theme.ride(picture)
                .frame(width: width, height: width * 0.75)
                .shadow(color: .black.opacity(0.24), radius: width * 0.013, y: width * 0.01)
        }
        .frame(width: width, height: width * 0.75)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.06))
        .accessibilityHidden(true)
    }

    private func slice(_ piece: Int, width: CGFloat) -> some View {
        let w = width / CGFloat(kit.columns), h = width * 0.75 / CGFloat(kit.rows)
        return illustration(width: width)
            .offset(x: -CGFloat(piece % kit.columns) * w, y: -CGFloat(piece / kit.columns) * h)
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
    }

    private func assembly(_ size: CGSize) -> some View {
        let w = size.width / CGFloat(kit.columns), h = size.height / CGFloat(kit.rows)
        return ZStack {
            RoundedRectangle(cornerRadius: 20).fill(theme.accent.opacity(0.11))
            illustration(width: size.width).opacity(kit.solved ? 1 : theme.level == 0 ? 0.47 : 0.27)
            if !kit.solved {
                ForEach(0..<kit.count, id: \.self) { cell in
                    Button { if let choice { attach(choice, to: cell) } } label: {
                        ZStack {
                            if kit.placed.contains(cell) {
                                slice(cell, width: size.width)
                            } else {
                                let lit = (theme.level == 0 || miss != nil) && selected == cell
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(lit ? theme.accent : SonaPalette.ink.opacity(0.44),
                                                  style: StrokeStyle(lineWidth: lit ? 4 : 2, dash: [6,4]))
                                    .padding(2)
                                if lit { Image(systemName: "plus.circle.fill").foregroundStyle(theme.accent).font(.title) }
                            }
                        }.frame(width: w, height: h).contentShape(Rectangle())
                    }
                    .disabled(kit.placed.contains(cell))
                    .accessibilityLabel("Spot \(cell + 1)")
                    .accessibilityValue(kit.placed.contains(cell) ? "Complete" : "Empty")
                    .accessibilityHint(choice == nil ? "First pick a piece from the tray" : "Place your selected piece")
                    .position(x: (CGFloat(cell % kit.columns)+0.5)*w, y: (CGFloat(cell / kit.columns)+0.5)*h)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func tray(_ thumb: CGFloat, width: CGFloat) -> some View {
        let slots = Array(repeating: GridItem(.fixed(thumb), spacing: 8), count: kit.count == 6 ? 3 : 2)
        let rowHeight = thumb * 0.75
        return LazyVGrid(columns: slots, spacing: 8) {
            ForEach(kit.tray, id: \.self) { cell in
                let locked = kit.placed.contains(cell)
                let chosen = selected == cell
                Button {
                    choice = cell
                    miss = nil
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13).fill(locked ? .clear : Color.white)
                        if locked {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.accent).font(.title2)
                        } else {
                            let scale = min(thumb * CGFloat(kit.columns), rowHeight * CGFloat(kit.rows) / 0.75)
                            slice(cell, width: scale)
                            RoundedRectangle(cornerRadius: 13)
                                .strokeBorder(chosen ? theme.accent : theme.accent.opacity(0.24), lineWidth: chosen ? 3 : 1)
                        }
                    }.frame(width: thumb, height: rowHeight).clipShape(RoundedRectangle(cornerRadius: 13)).contentShape(Rectangle())
                }
                .accessibilityLabel("Piece for spot \(cell + 1)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .disabled(locked)
                .opacity(dragged == cell ? 0.4 : 1)
                .simultaneousGesture(DragGesture(minimumDistance: 9, coordinateSpace: .named(table))
                    .updating($dragged) { _, value, _ in value = cell }
                    .updating($pointer) { gesture, value, _ in value = gesture.location }
                    .onEnded { gesture in
                        guard !locked else { return }
                        let pt = gesture.location
                        guard pt.x >= 0, pt.x < width, pt.y >= 0, pt.y < width * 0.75 else { return }
                        let col = Int(pt.x / width * CGFloat(kit.columns))
                        let row = Int(pt.y / (width * 0.75) * CGFloat(kit.rows))
                        attach(cell, to: row * kit.columns + col)
                    }, including: locked ? .none : .all)
            }
        }
    }

    private func attach(_ piece: Int, to slot: Int) {
        withAnimation(reduced ? nil : .spring(response: 0.33, dampingFraction: 0.76)) {
            kit.put(piece, at: slot)
            choice = piece == slot ? nil : piece
            miss = piece == slot ? nil : slot
        }
    }
}

@MainActor private struct TrailGame: View {
    let theme: RideTheme
    let onReady: (Bool) -> Void
    @State private var trail: StudioRideTrail
    @State private var helping = false
    @State private var missed = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(theme: RideTheme, onReady: @escaping (Bool)->Void) {
        self.theme = theme
        self.onReady = onReady
        _trail = State(initialValue: StudioRideTrail(level: theme.level, stage: theme.stage))
    }

    private var heading: String {
        if trail.solved { return theme.finish }
        if missed { return "Tap a spot next to you." }
        if theme.design.mission == "rescue" { return "Find your friend" }
        if theme.design.mission == "deliver" { return "Follow the delivery route" }
        return "Make a treasure trail"
    }

    var body: some View {
        VStack(spacing: 12) {
            RideCaption(title: heading, detail: trail.solved ? "You made the whole path." : "Tap one step at a time to reach the gold ring.")
            RideScene(theme: theme, ratio: CGFloat(trail.columns) / CGFloat(trail.rows)) { size in
                trailMap(size)
            }
            if !trail.solved {
                HStack {
                    Button {
                        withAnimation(reduced ? nil : .easeInOut(duration: 0.25)) {
                            trail.undo()
                            missed = false
                        }
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward").frame(minHeight: 44)
                    }.disabled(trail.route.count <= 1)
                    Spacer()
                    Text("\(trail.earned) / \(trail.stations.count)")
                        .monospacedDigit()
                        .accessibilityLabel("\(trail.earned) of \(trail.stations.count) stops")
                    Spacer()
                    Button { helping.toggle() } label: {
                        Label(helping ? "Hide hint" : "Hint", systemImage: "lightbulb.fill").frame(minHeight: 44)
                    }
                }
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 5)
            }
        }.onChange(of: trail.solved, perform: onReady)
    }

    private func trailMap(_ size: CGSize) -> some View {
        let w = (size.width - 16) / CGFloat(trail.columns)
        let h = (size.height - 16) / CGFloat(trail.rows)
        let diameter = min(w,h)
        let hint = helping || missed || theme.level == 0 ? trail.hint : nil
        func center(_ cell: Int) -> CGPoint {
            CGPoint(x: 8 + (CGFloat(cell % trail.columns) + 0.5) * w,
                    y: 8 + (CGFloat(cell / trail.columns) + 0.5) * h)
        }
        let paths = Path { line in
            for cell in 0..<trail.count where !trail.blocked.contains(cell) {
                for neighbor in trail.neighbors(of: cell) where neighbor > cell {
                    line.move(to: center(cell))
                    line.addLine(to: center(neighbor))
                }
            }
        }
        let route = Path { line in
            line.move(to: center(trail.route[0]))
            for cell in trail.route.dropFirst() { line.addLine(to: center(cell)) }
        }
        return ZStack {
            paths.stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2,6]))
            route.stroke(theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            route.stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            ForEach(0..<trail.count, id: \.self) { cell in
                if !trail.blocked.contains(cell) {
                    node(cell, size: diameter, hinted: cell == hint)
                        .position(center(cell))
                }
            }
            theme.ride().frame(width: diameter * 1.18, height: diameter * 0.89)
                .shadow(color: .black.opacity(0.3), radius: 3, y: 3)
                .position(center(trail.current))
                .allowsHitTesting(false)
        }
    }

    private func node(_ cell: Int, size: CGFloat, hinted: Bool) -> some View {
        let stop = trail.stations.firstIndex(of: cell)
        let next = stop == trail.earned
        let adjacent = trail.neighbors(of: trail.current).contains(cell)
        let extent = size * (stop == nil ? 0.55 : 0.81)
        let coordinates = "Row \(cell / trail.columns + 1), column \(cell % trail.columns + 1)"
        return Button {
            let origin = trail.current
            withAnimation(reduced ? nil : .easeInOut(duration: 0.24)) {
                trail.walk(cell)
                missed = origin == trail.current
                if !missed { helping = false }
            }
        } label: {
            ZStack {
                Circle().fill(hinted ? SonaPalette.yellow : Color.white.opacity(adjacent || next ? 0.99 : 0.72))
                    .overlay(Circle().strokeBorder(next ? SonaPalette.yellow : .white, lineWidth: next ? 5 : 2))
                    .frame(width: extent, height: extent)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                if let stop {
                    if stop < trail.earned {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: size * 0.42)).foregroundStyle(theme.accent)
                    } else {
                        theme.marker(stop, total: trail.stations.count, size: size * 0.42)
                        if next {
                            Circle().strokeBorder(theme.accent, lineWidth: 2).frame(width: extent + 3, height: extent + 3)
                        }
                    }
                } else if adjacent {
                    Image(systemName: hinted ? "star.fill" : "circle.fill")
                        .font(.system(size: size * (hinted ? 0.29 : 0.14))).foregroundStyle(theme.accent)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .disabled(trail.solved || cell == trail.current)
        .accessibilityLabel(coordinates + (cell == trail.current ? ", your vehicle" : next ? ", gold ring" : ""))
        .accessibilityValue(hinted ? "Recommended step" : adjacent ? "Reachable" : "Farther away")
        .accessibilityHint(adjacent ? "Take a step" : "")
    }
}

@MainActor private struct RaceGame: View {
    let theme: RideTheme
    let onReady: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @State private var race: StudioRideRace

    init(theme: RideTheme, onReady: @escaping (Bool)->Void) {
        self.theme = theme
        self.onReady = onReady
        _race = State(initialValue: StudioRideRace(level: theme.level, stage: theme.stage))
    }

    private var instant: Bool { reduced || voiceOver }
    private var animating: Bool { scene == .active && !instant && race.moving }
    private var heading: String {
        if race.solved { return theme.finish }
        if theme.design.mission == "deliver" { return "Take the parcel home" }
        if theme.design.mission == "rescue" { return theme.finalTurn ? "Bring your friend home" : "Follow the clues" }
        return "Catch the treasures"
    }

    var body: some View {
        VStack(spacing: 12) {
            RideCaption(title: heading, detail: race.solved ? "You did it in your \(theme.design.vehicle)!" :
                            "Tap the lane with the prize to steer.")
            RideScene(theme: theme, ratio: 1.22) { size in
                course(size)
            }
            HStack(spacing: 10) {
                steeringButton(-1)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    ForEach(race.goals.indices, id: \.self) { i in
                        Image(systemName: i < race.collected ? "star.fill" : "star")
                            .foregroundStyle(i < race.collected ? theme.accent : SonaPalette.muted)
                            .font(.system(size: 17, weight: .bold))
                            .scaleEffect(i < race.collected ? 1.12 : 1)
                            .animation(reduced ? nil : .spring(response: 0.36, dampingFraction: 0.52), value: race.collected)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(race.collected) of \(race.goals.count) prizes")
                Spacer(minLength: 0)
                steeringButton(1)
            }
        }
        .task(id: animating) {
            guard animating else { return }
            var last = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled && race.moving {
                do { try await Task.sleep(nanoseconds: 33_333_333) } catch { return }
                guard !Task.isCancelled, scene == .active, !instant else { return }
                let now = ProcessInfo.processInfo.systemUptime
                race.tick(now - last)
                last = now
            }
        }
        .onChange(of: race.solved, perform: onReady)
    }

    private func steeringButton(_ direction: Int) -> some View {
        let lane = race.lane + direction
        return Button { race.steer(lane, instant: instant) } label: {
            Image(systemName: direction < 0 ? "arrow.up" : "arrow.down")
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .frame(width: 52, height: 48)
                .foregroundStyle(.white)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityLabel(direction < 0 ? "Steer up" : "Steer down")
        .disabled(race.solved || !(0..<3).contains(lane))
        .opacity(!race.solved && (0..<3).contains(lane) ? 1 : 0.38)
    }

    /// Distance drives both the dashed tracks and the small moving flecks.
    /// They stop together when the player pauses, and never need their own timer.
    private func scenery(_ size: CGSize) -> some View {
        Canvas { context, rect in
            guard !instant, race.started else { return }
            for i in 0..<16 {
                let depth = Double((i * 7) % 5) / 5.0
                let offset = 0.12 + Double(i) * 0.317 + race.distance * (0.25 + depth)
                let x = rect.width * (1 - offset.truncatingRemainder(dividingBy: 1))
                let y = rect.height * (0.04 + 0.92 * Double((i * 13) % 16) / 16)
                let r = 1.6 + depth * 1.6
                let mark = CGRect(x: x, y: y, width: r * 3.8, height: r)
                context.fill(Path(roundedRect: mark, cornerRadius: r), with: .color(Color.white.opacity(0.28 + depth * 0.42)))
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func course(_ size: CGSize) -> some View {
        let w = size.width, h = (size.height - 24) / 3
        let start = w * 0.20
        let end = w * 0.86
        let travel = (end - start) * race.progress
        let vehicleWidth = min(w * 0.33, h * 1.5)
        let carX = race.solved ? w * 0.66 : start
        let names = ["Top", "Middle", "Bottom"]
        return ZStack {
            ForEach(0..<3, id: \.self) { lane in
                Button {
                    race.steer(lane, instant: instant)
                } label: {
                    Capsule()
                        .fill(theme.accent.opacity(lane == race.lane ? 0.55 : 0.32))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 2))
                        .overlay(
                            Capsule().inset(by: 6)
                                .stroke(.white.opacity(0.65), style: StrokeStyle(lineWidth: 2.5,
                                    lineCap: .round, dash: [6,9], dashPhase: race.distance * (end-start))))
                        .padding(.vertical, 4)
                        .padding(.horizontal, 9)
                        .frame(width: w, height: h)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(names[lane] + " lane" + (race.goal == lane ? ", prize here" : ""))
                .accessibilityValue(race.lane == lane ? "Current lane" : "")
                .disabled(race.solved)
                .position(x: w * 0.5, y: 12 + (CGFloat(lane) + 0.5) * h)
            }
            scenery(size)
            if let goal = race.goal {
                let diameter = min(w * 0.20, h * 0.69)
                ZStack {
                    Circle().fill(.white)
                    Circle().strokeBorder(SonaPalette.yellow, lineWidth: 4)
                    theme.marker(race.collected, total: race.goals.count, size: diameter * 0.56)
                }
                .frame(width: diameter, height: diameter)
                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                .position(x: end - travel, y: 12 + (CGFloat(goal) + 0.5) * h)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            ZStack {
                theme.ride()
                    .rotationEffect(.degrees(instant ? 0 : (Double(race.lane) - race.position) * 7))
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 4)
                if theme.design.mission == "deliver" {
                    Text("📦").font(.system(size: h * 0.31)).offset(x: -vehicleWidth * 0.28, y: -h * 0.19)
                }
                if race.solved {
                    NativeSetupArtworkImage(path: "/assets/crafted/buddy-" + theme.activity.buddy + "-cheer.webp")
                        .frame(width: h, height: h)
                        .offset(x: -vehicleWidth, y: 0)
                }
            }
            .frame(width: vehicleWidth, height: vehicleWidth * 0.75)
            .position(x: carX, y: 12 + (race.position + 0.5) * h)
            .animation(instant ? nil : .easeInOut(duration: 0.45), value: race.solved)
            .allowsHitTesting(false)
        }
    }
}
#endif
