#if DEBUG || SONA_STUDIO
import SwiftUI

// This view only sends gestures to the bounded interpreter. The app owns
// narration, the microphone and practice credit. Undo cannot touch any of them.
@MainActor struct StudioScriptBoard: View {
    let source: String
    let book: Bool
    let onReady: (Bool) -> Void

    var body: some View {
        ScriptPlayer(source: source, book: book, onReady: onReady)
            .id((book ? "page" : "game") + source)
            .frame(maxWidth: 500)
    }
}

// A winning picture can stay in memory for a final gallery. No callback
// is installed in the editor, and images never participate in speech credit.
private struct ScriptFinishKey: EnvironmentKey {
    static let defaultValue: ((StudioOriginal.State?) -> Void)? = nil
}

extension EnvironmentValues {
    var studioScriptFinish: ((StudioOriginal.State?) -> Void)? {
        get { self[ScriptFinishKey.self] }
        set { self[ScriptFinishKey.self] = newValue }
    }
}

// The same painting without gestures or timers, for the shelf and gallery.
@MainActor struct StudioScriptPoster: View {
    let source: String
    let book: Bool

    var finished: StudioOriginal.State? = nil

    var body: some View {
        ScriptStill(source: source, book: book, finished: finished)
            .id((book ? "page" : "game") + source)
            .accessibilityHidden(true)
    }
}

private typealias CastMember = StudioOriginal.Actor
private typealias Move = StudioOriginal.Event
private typealias SceneState = StudioOriginal.State

/// Resolve targets in the same coordinate system used to draw the pieces.
/// Overlapping 44-point targets go to the nearest center. Every move is
/// also available through ordinary buttons, even with coincident centers.
struct StudioScriptGeometry {
    let bounds: CGSize
    private var unit: CGFloat { max(1,bounds.height) / 100 }

    func diameter(_ actor: StudioOriginal.Actor) -> CGFloat {
        max(min(26,unit * 12), CGFloat(actor.size) * unit)
    }

    func center(_ actor: StudioOriginal.Actor) -> CGPoint {
        let inset = diameter(actor) * 0.52 + min(6, 2.4 * unit)
        return CGPoint(
            x: min(bounds.width-inset, max(inset, bounds.width * CGFloat(actor.x) / 100)),
            y: min(bounds.height-inset, max(inset, bounds.height * CGFloat(actor.y) / 100))
        )
    }

    func hitBox(_ actor: StudioOriginal.Actor) -> CGRect {
        let radius = max(22, diameter(actor) * 0.59)
        return CGRect(x:center(actor).x-radius, y:center(actor).y-radius, width:2*radius, height:2*radius)
    }

    func nearest(_ point:CGPoint, in actors:[StudioOriginal.Actor], ids:Set<String>) -> StudioOriginal.Actor? {
        var closest: StudioOriginal.Actor?
        var distance = CGFloat.infinity
        for actor in actors where actor.visible && ids.contains(actor.id) {
            let box = hitBox(actor)
            let d = hypot(box.midX-point.x,box.midY-point.y)
            if d <= box.width * 0.5 && d <= distance {
                closest = actor
                distance = d
            }
        }
        return closest
    }

    func drop(_ id:String, at point:CGPoint, state:StudioOriginal.State,
              actions:[StudioOriginal.Event]) -> StudioOriginal.Event? {
        let targets = actions.filter { $0.type == "drop" && $0.id == id }
        guard let target = nearest(point, in:state.actors, ids:Set(targets.map(\.target))) else { return nil }
        return targets.first { $0.target == target.id }
    }

    func motion(_ id:String, from:CGPoint, to:CGPoint, state:StudioOriginal.State,
                actions:[StudioOriginal.Event]) -> StudioOriginal.Event? {
        let dx = to.x-from.x, dy = to.y-from.y
        if let event = drop(id, at:to, state:state, actions:actions) { return event }
        guard hypot(dx,dy) >= max(16,min(30,unit * 9)) else { return nil }
        let dir = abs(dx) > abs(dy) ? (dx < 0 ? "left" : "right") : (dy < 0 ? "up" : "down")
        return actions.first { $0.type == "swipe" && $0.id == id && $0.target == dir }
    }
}

private extension StudioOriginal.State {
    func number(_ piece:CastMember) -> Int? {
        let same = actors.filter { $0.visible && $0.icon == piece.icon }
        guard same.count > 1, let index = same.firstIndex(where: { $0.id == piece.id }) else { return nil }
        return index+1
    }

    func icon(_ id:String) -> String {
        guard let piece = actors.first(where: { $0.id == id }) else { return "" }
        guard let number = number(piece) else { return piece.icon }
        return "\(piece.icon) \(number)"
    }

    func name(_ event: Move) -> String {
        switch event.type {
        case "drop": return "Move \(icon(event.id)) to \(icon(event.target))"
        case "swipe": return "Swipe \(icon(event.id)) \(event.target)"
        default: return "Tap \(icon(event.id))"
        }
    }
}

@MainActor private final class ScriptSession: ObservableObject {
    let source: String
    let book: Bool
    let opening: SceneState?
    private(set) var history: [SceneState] = []
    @Published private(set) var frame: SceneState?
    @Published private(set) var moves: [Move] = []
    @Published private(set) var hint: Move?
    @Published private(set) var selected: String?
    @Published private(set) var stuck = false
    @Published var showMoves = false

    init(source:String,book:Bool) {
        self.source = source
        self.book = book
        let opening = StudioOriginal.start(source,book:book)
        self.opening = opening
        frame = opening
        if let opening, !book { moves = StudioOriginal.events(source,state:opening) }
    }

    var activeIDs: Set<String> {
        var ids = Set(moves.map(\.id))
        if let selected {
            for event in moves where event.type == "drop" && event.id == selected {
                ids.insert(event.target)
            }
        }
        return ids
    }

    var choices: [Move] {
        if let selected { return moves.filter { $0.id == selected } }
        return showMoves ? moves : []
    }

    func deselect() {
        hint = nil
        selected = nil
        showMoves = false
    }

    private func display(_ state:SceneState) {
        deselect()
        frame = state
        moves = state.won ? [] : StudioOriginal.events(source,state:state)
        stuck = !state.won && moves.isEmpty
    }

    func undo() {
        guard let previous = history.popLast() else { return }
        display(previous)
    }

    func restart() {
        guard let opening else { return }
        history.removeAll()
        display(opening)
    }

    func reveal() {
        guard let frame, !frame.won else { return }
        if hint != nil { deselect(); return }
        deselect()
        guard let move = StudioOriginal.hint(source,state:frame), moves.contains(move) else {
            stuck = true
            return
        }
        hint = move
    }

    func tap(_ id:String) -> Move? {
        if let selected, let action = moves.first(where: {
            $0.type == "drop" && $0.id == selected && $0.target == id
        }) { return action }
        if let action = moves.first(where: { $0.type == "tap" && $0.id == id }) { return action }
        guard moves.contains(where: { $0.id == id }) else { return nil }
        let same = selected == id
        deselect()
        if !same { selected = id }
        return nil
    }

    @discardableResult func perform(_ move:Move) -> Bool {
        guard !book, let frame, !frame.won, moves.contains(move),
              let next = StudioOriginal.act(source,state:frame,event:move), next != frame
        else { return false }
        if history.count >= 64 { history.removeFirst() }
        history.append(frame)
        display(next)
        return true
    }
}

@MainActor private struct ScriptStill: View {
    @StateObject private var session: ScriptSession

    let finished: StudioOriginal.State?

    init(source:String,book:Bool,finished:StudioOriginal.State?) {
        self.finished = finished
        _session = StateObject(wrappedValue:ScriptSession(source:source,book:book))
    }

    var body: some View {
        Group {
            if let frame = finished ?? session.frame {
                ScriptStage(session:session,frame:frame,poster:true) { _ in }
            } else {
                Color.clear.aspectRatio(1.34,contentMode:.fit)
            }
        }
    }
}

private enum ScriptInk {
    static let navy = Color(red:0.09,green:0.18,blue:0.28)
    static let teal = Color(red:0.025,green:0.39,blue:0.41)
    static let honey = Color(red:1,green:0.82,blue:0.35)
    static let mint = Color(red:0.8,green:0.96,blue:0.9)
}

@MainActor private struct ScriptPlayer: View {
    @StateObject private var session: ScriptSession
    @Environment(\.scenePhase) private var phase
    @Environment(\.studioQuestSound) private var sound
    @Environment(\.studioQuestVolume) private var volume
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.studioScriptFinish) private var saveFrame
    let onReady: (Bool)->Void

    init(source:String,book:Bool,onReady:@escaping (Bool)->Void) {
        _session = StateObject(wrappedValue:ScriptSession(source:source,book:book))
        self.onReady = onReady
    }

    var body: some View {
        Group {
            if let frame = session.frame {
                VStack(spacing:9) {
                    if !session.book { prompt(frame) }
                    ScriptStage(session:session,frame:frame,poster:false,send:send)
                    if !session.book {
                        alternatives(frame)
                        controls(frame)
                    }
                }
                .buttonStyle(.plain)
                .disabled(phase != .active)
            } else {
                Label("This scene couldn’t open.",systemImage:"rectangle.slash")
                    .font(.body.weight(.semibold))
                    .padding()
            }
        }
        .onChange(of:session.frame?.won) { won in
            if let won, !session.book {
                saveFrame?(won ? session.frame : nil)
                onReady(won)
            }
        }
        .onChange(of:phase) { if $0 != .active { pause() } }
        .onChange(of:volume) { if $0 == 0 { sound?.stop() } }
        .onDisappear { pause() }
    }

    private func pause() {
        if !session.book { sound?.stop() }
        session.deselect()
    }

    private func send(_ move:Move) {
        guard phase == .active else { return }
        let accepted = withAnimation(reduceMotion ? nil : .spring(response:0.4,dampingFraction:0.79)) {
            session.perform(move)
        }
        if accepted, let sound, let frame = session.frame {
            let note = QuestBand.Note(key:frame.won ? 4 : (session.history.count-1)%4,
                                      instrument:frame.won ? 1 : 0,duration:0.25)
            sound.play(note,volume:volume,generation:sound.generation)
        }
    }

    private func instruction(_ frame:SceneState) -> String {
        if frame.won { return frame.message == session.history.last?.message ? "You did it!" : frame.message }
        if session.stuck { return "Try Undo or start again." }
        if let hint = session.hint { return frame.name(hint) }
        if let selected = session.selected { return "Choose a move for \(frame.icon(selected))." }
        return frame.message
    }

    private func prompt(_ frame:SceneState) -> some View {
        HStack(spacing:8) {
            if frame.won || session.hint != nil {
                Image(systemName:frame.won ? "checkmark.seal.fill":"lightbulb.fill")
                    .font(.title2)
                    .foregroundColor(ScriptInk.teal)
                    .accessibilityHidden(true)
            }
            Text(instruction(frame))
                .font(.system(.body,design:.rounded).weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity)
                .accessibilityAddTraits(.isHeader)
            if frame.score != 0 {
                Label("\(frame.score)",systemImage:"star.fill")
                    .font(.system(.subheadline,design:.rounded).weight(.heavy))
                    .padding(.horizontal,10).padding(.vertical,7)
                    .background(ScriptInk.honey,in:Capsule())
                    .accessibilityLabel("Game stars, \(frame.score)")
            }
        }
        .foregroundColor(ScriptInk.navy)
        .padding(.vertical,8).padding(.horizontal,11)
        .background(frame.won ? ScriptInk.mint : Color.white,in:RoundedRectangle(cornerRadius:16))
        .accessibilityIdentifier("script-instructions")
    }

    @ViewBuilder private func alternatives(_ frame:SceneState) -> some View {
        let choices = session.choices
        if !choices.isEmpty {
            LazyVGrid(columns:[GridItem(.adaptive(minimum:typeSize.isAccessibilitySize ? 240:132),spacing:7)],spacing:7) {
                ForEach(choices.indices,id:\.self) { i in
                    let event = choices[i]
                    Button { send(event) } label: {
                        Text(frame.name(event))
                            .font(.system(.callout,design:.rounded).weight(.bold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal:false,vertical:true)
                            .frame(maxWidth:.infinity,minHeight:44)
                            .padding(.horizontal,4)
                            .foregroundColor(.white)
                            .background(ScriptInk.teal,in:RoundedRectangle(cornerRadius:14))
                    }
                    .accessibilityIdentifier("script-move-\(i)")
                }
            }
        }
    }

    private func controls(_ frame:SceneState) -> some View {
        HStack(spacing:7) {
            control(session.selected == nil && !session.showMoves ? "Moves" : "Close","hand.tap.fill",
                    session.selected != nil || session.showMoves,enabled:!frame.won && !session.moves.isEmpty) {
                let closed = !session.showMoves && session.selected == nil
                session.deselect()
                session.showMoves = closed
            }
            control("Hint","lightbulb.fill",session.hint != nil,enabled:!frame.won && !session.stuck) {
                session.reveal()
            }
            control("Undo","arrow.uturn.backward",false,enabled:!session.history.isEmpty) {
                session.undo()
            }
            control("Reset","arrow.counterclockwise",false,enabled:!session.history.isEmpty) {
                session.restart()
            }
        }
    }

    private func control(_ title:String,_ icon:String,_ selected:Bool,enabled:Bool,
                         action:@escaping ()->Void) -> some View {
        Button {
            guard phase == .active else { return }
            action()
        } label: {
            VStack(spacing:3) {
                Image(systemName:icon).font(.system(size:16,weight:.bold))
                Text(title).font(.system(.caption,design:.rounded).weight(.bold))
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .frame(maxWidth:.infinity,minHeight:46)
            .foregroundColor(selected ? .white : (enabled ? ScriptInk.navy : ScriptInk.navy.opacity(0.52)))
            .background(selected ? ScriptInk.teal : Color.white,in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(ScriptInk.navy.opacity(0.11)))
        }
        .disabled(!enabled)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("script-\(title.lowercased())")
    }
}

private struct ScriptHitShape: Shape {
    let circles: [CGRect]
    func path(in rect:CGRect) -> Path {
        var path = Path()
        for circle in circles { path.addEllipse(in:circle) }
        return path
    }
}

@MainActor private struct ScriptStage: View {
    @ObservedObject var session: ScriptSession
    let frame: SceneState
    let poster: Bool
    let send: (Move) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @GestureState private var drag: DragGesture.Value?

    private var playable: Bool { !poster && !session.book && !frame.won && phase == .active }
    private var animate: Bool { !poster && phase == .active && !reduced }
    private var cast: [CastMember] { frame.actors.filter(\.visible) }
    private var interactive: Set<String> { playable ? session.activeIDs : [] }

    var body: some View {
        let clip = RoundedRectangle(cornerRadius:poster ? 14:24,style:.continuous)
        return Color.clear.aspectRatio(1.34,contentMode:.fit)
            .overlay(GeometryReader { proxy in
                scene(StudioScriptGeometry(bounds:proxy.size))
            })
            .clipShape(clip)
            .overlay(clip.strokeBorder(.white.opacity(0.62),lineWidth:poster ? 1:2)
                .allowsHitTesting(false).accessibilityHidden(true))
            .shadow(color:ScriptInk.navy.opacity(poster ? 0:0.13),radius:6,x:0,y:3)
            .accessibilityElement(children:.contain)
            .accessibilityIdentifier("script-scene")
    }

    private func scene(_ geometry:StudioScriptGeometry) -> some View {
        let lead = grabbed(geometry)
        let target = overTarget(geometry, lead)
        let focus = session.selected ?? session.hint?.id
        return ZStack {
            ScriptVista(frame:frame)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if let hint = session.hint {
                guidance(geometry,hint)
            }
            ForEach(cast,id:\.id) { actor in
                let active = lead == actor.id
                let destination = target == actor.id || session.hint?.type == "drop" && session.hint?.target == actor.id
                let picked = active || focus == actor.id
                let center = geometry.center(actor)
                let weight = geometry.diameter(actor)
                ScriptSticker(actor:actor, diameter:weight,
                              number:focus != nil || session.showMoves ? frame.number(actor) : nil,
                              moving:animate && !picked,
                              focused:picked, destination:destination,
                              lift:active, actionable:interactive.contains(actor.id))
                    .position(active ? (drag?.location ?? center) : center)
                    .zIndex(active ? 4 : picked || destination ? 2 : 0)
                    .accessibilityHidden(true)
            }
            if playable {
                surface(geometry)
                    .zIndex(5)
            } else if !poster {
                Color.clear.accessibilityElement()
                    .accessibilityLabel(cast.map(\.icon).joined(separator:", "))
            }
            if frame.won && !poster {
                ScriptSparkles(animate:animate)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(3)
            }
        }
        .frame(width:geometry.bounds.width,height:geometry.bounds.height)
    }

    private func grabbed(_ geometry:StudioScriptGeometry) -> String? {
        guard let drag, playable else { return nil }
        return geometry.nearest(drag.startLocation,in:cast,ids:interactive)?.id
    }

    private func overTarget(_ geometry:StudioScriptGeometry,_ origin:String?) -> String? {
        guard let origin, let drag else { return nil }
        return geometry.drop(origin,at:drag.location,state:frame,actions:session.moves)?.target
    }

    private func surface(_ geometry:StudioScriptGeometry) -> some View {
        let actors = cast.filter { interactive.contains($0.id) }
        let shape = ScriptHitShape(circles:actors.map(geometry.hitBox))
        let moves = session.moves
        return Color.clear
            .contentShape(shape)
            .gesture(DragGesture(minimumDistance:0)
                .updating($drag) { value,live,transaction in
                    transaction.disablesAnimations = true
                    live = value
                }
                .onEnded { motion in
                    handle(motion.startLocation,motion.location,geometry:geometry)
                }
            )
            .accessibilityRepresentation {
                VStack {
                    ForEach(moves.indices,id:\.self) { i in
                        let event = moves[i]
                        Button(frame.name(event)) { send(event) }
                            .accessibilityHint(session.hint == event ? "Try this move next" : "")
                            .accessibilityIdentifier("script-direct-\(i)")
                    }
                }
            }
    }

    private func handle(_ from:CGPoint,_ to:CGPoint,geometry:StudioScriptGeometry) {
        guard playable, session.frame == frame,
              let actor = geometry.nearest(from,in:cast,ids:interactive) else { return }
        if hypot(to.x-from.x,to.y-from.y) < 14 {
            if let action = session.tap(actor.id) { send(action) }
        } else if let action = geometry.motion(actor.id,from:from,to:to,state:frame,actions:session.moves) {
            send(action)
        }
    }

    private func guidance(_ geometry:StudioScriptGeometry,_ event:Move) -> some View {
        Canvas { context, size in
            guard let start = cast.first(where:{ $0.id == event.id }) else { return }
            let point = geometry.center(start)
            let end: CGPoint
            switch event.type {
            case "drop":
                guard let finish = cast.first(where:{ $0.id == event.target }) else { return }
                end = geometry.center(finish)
            case "swipe":
                let dx:CGFloat = event.target == "left" ? -1 : event.target == "right" ? 1 : 0
                let dy:CGFloat = event.target == "up" ? -1 : event.target == "down" ? 1 : 0
                end = CGPoint(x:point.x+dx*size.width*0.32,y:point.y+dy*size.height*0.38)
            default: return
            }
            let angle = atan2(end.y-point.y,end.x-point.x)
            var path = Path()
            path.move(to:point)
            path.addLine(to:end)
            context.stroke(path,with:.color(ScriptInk.navy.opacity(0.42)),style:StrokeStyle(lineWidth:6,lineCap:.round))
            context.stroke(path,with:.color(.white),style:StrokeStyle(lineWidth:3,lineCap:.round,dash:[5,8]))
            let center = CGPoint(x:(point.x+end.x)*0.5,y:(point.y+end.y)*0.5)
            var arrow = Path()
            for sign:CGFloat in [-1,1] {
                arrow.move(to:center)
                arrow.addLine(to:CGPoint(x:center.x-10*cos(angle+sign*0.75),y:center.y-10*sin(angle+sign*0.75)))
            }
            context.stroke(arrow,with:.color(ScriptInk.navy),style:StrokeStyle(lineWidth:7,lineCap:.round))
            context.stroke(arrow,with:.color(.white),style:StrokeStyle(lineWidth:3,lineCap:.round))
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct ScriptSticker: View {
    let actor: CastMember
    let diameter: CGFloat
    let number: Int?
    let moving: Bool
    let focused: Bool
    let destination: Bool
    let lift: Bool
    let actionable: Bool

    var body: some View {
        ZStack {
            if focused || destination {
                Circle().fill((destination ? ScriptInk.mint : ScriptInk.honey).opacity(0.65))
                    .overlay(Circle().stroke(.white,lineWidth:3))
                    .overlay(Circle().stroke(ScriptInk.navy.opacity(0.7),lineWidth:1).padding(-2))
                    .padding(-6)
                    .shadow(color:ScriptInk.navy.opacity(0.15),radius:4,y:3)
            }
            if moving && actor.fx != "still" {
                TimelineView(.animation(minimumInterval:1.0/30)) { tick in
                    let phase = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:12)
                    glyph(phase * .pi / 6, moving:true)
                }
            } else {
                glyph(0,moving:false)
            }
            if let number {
                Text("\(number)")
                    .font(.system(size:12,weight:.bold,design:.rounded))
                    .foregroundColor(.white)
                    .frame(width:20,height:20)
                    .background(ScriptInk.navy,in:Circle())
                    .overlay(Circle().strokeBorder(.white,lineWidth:1.5))
                    .offset(x:diameter*0.34,y:-diameter*0.34)
            }
        }
        .frame(width:diameter,height:diameter)
        .scaleEffect(lift ? 1.12 : destination ? 1.08 : 1)
        .allowsHitTesting(false)
    }

    private func glyph(_ time:Double,moving:Bool) -> some View {
        let angle = time + actor.x * 0.03
        let wave = moving ? CGFloat(sin(angle*4)):0
        let x:CGFloat = actor.fx == "drift" ? 0.11 * diameter * wave:0
        let y:CGFloat = actor.fx == "bob" ? 0.066 * diameter * wave:0
        let size:CGFloat = actor.fx == "pulse" ? 1 + 0.07*wave:1
        return ZStack {
            // A persistent glow keeps this cue visible with Reduce Motion.
            if actor.fx == "pulse" && !focused && !destination {
                Circle()
                    .fill(RadialGradient(colors:[.white,ScriptInk.honey.opacity(0.82),.clear],
                                         center:.center,startRadius:0,endRadius:diameter*0.5))
                    .scaleEffect(1.5 + 0.14*wave)
                Circle().stroke(.white.opacity(0.85),lineWidth:max(1,diameter*0.026))
                    .scaleEffect(1.09 + 0.12*wave)
            }
            StudioScriptBadge(actor:actor)
                .frame(width:diameter,height:diameter)
                .shadow(color:.white.opacity(actionable ? 0.96:0.44),radius:1.8)
                .shadow(color:ScriptInk.navy.opacity(lift ? 0.34:0.25),radius:lift ? 7:2,y:lift ? 8:2.8)
                .rotationEffect(.radians(actor.fx == "spin" && moving ? angle*2 : 0))
                .scaleEffect(size)
                .offset(x:x,y:y)
        }
    }
}

/// The stage, editor and shelf all render the same ordered layers. The
/// authored shapes live in their own 100 by 100 coordinate system.
struct StudioScriptBadge: View {
    let actor: StudioOriginal.Actor

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width,proxy.size.height)
            Group {
                if let layers = actor.art, !layers.isEmpty {
                    Canvas { canvas, size in
                        canvas.scaleBy(x:size.width/100,y:size.height/100)
                        for layer in layers {
                            let p = layer.points.map { CGFloat($0) }
                            var path = Path()
                            switch layer.kind {
                            case "rect" where p.count == 4:
                                path.addRect(CGRect(x:p[0],y:p[1],width:p[2],height:p[3]))
                            case "oval" where p.count == 4:
                                let box = CGRect(x:p[0]-p[2],y:p[1]-p[3],width:2*p[2],height:2*p[3])
                                path.addEllipse(in:box)
                            case "poly" where (6...16).contains(p.count) && p.count.isMultiple(of:2):
                                path.move(to:CGPoint(x:p[0],y:p[1]))
                                for i in stride(from:2,to:p.count,by:2) {
                                    path.addLine(to:CGPoint(x:p[i],y:p[i+1]))
                                }
                                path.closeSubpath()
                            default: continue
                            }
                            canvas.fill(path,with:.color(ScriptPigment(layer.color).color))
                        }
                    }
                    .clipped()
                } else {
                    Text(verbatim:actor.icon).font(.system(size:side*0.91)).fixedSize()
                }
            }
            .frame(width:side,height:side)
            .position(x:proxy.size.width*0.5,y:proxy.size.height*0.5)
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(actor.icon)
    }
}

private typealias SparkState<T> = SwiftUI.State<T>
private struct ScriptSparkles: View {
    let animate: Bool
    @SparkState private var finished = false

    var body: some View {
        GeometryReader { proxy in
            ForEach(0..<18,id:\.self) { i in
                piece(i,size:proxy.size)
            }
        }
        .onAppear {
            guard animate else { return }
            withAnimation(.easeOut(duration:0.92)) { finished = true }
        }
    }

    private func piece(_ i:Int,size:CGSize) -> some View {
        let angle = Double(i)*2*Double.pi/18
        let spread:CGFloat = finished || !animate ? 0.46:0.12
        let color = [Color.white,ScriptInk.honey,ScriptInk.mint,Color.orange][i%4]
        return Image(systemName:i%3 == 0 ? "star.fill" : "sparkle")
            .font(.system(size:i%3 == 0 ? 16:10,weight:.bold))
            .foregroundColor(color)
            .shadow(color:ScriptInk.navy.opacity(0.18),radius:2)
            .rotationEffect(.degrees(finished ? 48 : 0))
            .position(x:size.width*(0.5+spread*CGFloat(cos(angle))),
                      y:size.height*(0.5+spread*CGFloat(sin(angle))))
            .opacity(finished ? 0.75:1)
    }
}

private struct ScriptPigment {
    let r,g,b: Double
    init(_ text:String) {
        let rgb = UInt32(text,radix:16) ?? 0x328C96
        r = Double((rgb >> 16) & 0xff) / 255
        g = Double((rgb >> 8) & 0xff) / 255
        b = Double(rgb & 0xff) / 255
    }
    var color: Color { Color(red:r,green:g,blue:b) }
    var dark: Bool { r*0.22 + g*0.7 + b*0.08 < 0.46 }
}

// Paint the whole page in the program's own two colors. The palette, actor
// arrangement and props drive the lighting and terrain, including book pages.
private struct ScriptVista: View {
    let frame: SceneState

    var body: some View {
        Canvas { context, size in
            guard size.height > 0, size.width > 0 else { return }
            let w = size.width, h = size.height
            let sky = ScriptPigment(frame.sky), land = ScriptPigment(frame.ground)
            let icons = frame.actors.filter(\.visible).map(\.icon).joined()
            let space = icons.contains("🛸") || icons.contains("🪐") || icons.contains("🚀")
            let sea = ["🐳","🐬","🐟","🐚","⛵","🐙","🏝️","🦈"].contains(where:icons.contains)
            let seed = frame.actors.reduce(7) { ($0 + $1.id.utf8.reduce(0) { $0+Int($1) }) % 101 }
            let lightX = w * (seed%2 == 0 ? 0.26:0.76)
            func point(_ x:CGFloat,_ y:CGFloat) -> CGPoint { CGPoint(x:w*x,y:h*y) }
            func disk(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat) -> Path {
                Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2))
            }
            let bounds = Path(CGRect(origin:.zero,size:size))
            context.fill(bounds,with:.color(sky.color))
            context.fill(bounds,with:.linearGradient(Gradient(colors:[
                ScriptInk.navy.opacity(sky.dark ? 0.34:0.05),
                .white.opacity(sky.dark ? 0.14:0.48)
            ]), startPoint:.zero,endPoint:point(0,0.84)))
            context.fill(bounds,with:.radialGradient(Gradient(colors:[
                (sky.dark ? Color.white:ScriptInk.honey).opacity(sky.dark ? 0.17:0.33),.clear
            ]),center:CGPoint(x:lightX,y:h*0.28),startRadius:0,endRadius:w*0.57))

            if sky.dark || space {
                for i in 0..<52 {
                    let x = CGFloat((seed*7+i*113)%617) / 617 * w
                    let y = CGFloat((i*i*17+seed*13)%599) / 599 * h * 0.8
                    let r = h * (i%6 == 0 ? 0.0068:0.0035)
                    context.fill(disk(x,y,r),with:.color(.white.opacity(i%2 == 0 ? 0.8:0.42)))
                    if i%7 == 0 {
                        var star = Path()
                        star.move(to:CGPoint(x:x-3*r,y:y))
                        star.addLine(to:CGPoint(x:x+3*r,y:y))
                        star.move(to:CGPoint(x:x,y:y-3*r))
                        star.addLine(to:CGPoint(x:x,y:y+3*r))
                        context.stroke(star,with:.color(.white.opacity(0.8)),lineWidth:1)
                    }
                }
                if space {
                    for i in 0..<3 {
                        context.stroke(disk(lightX,h*0.95,w*0.39+CGFloat(i)*w*0.095),
                                       with:.color(.white.opacity(0.14)),lineWidth:h*0.004)
                    }
                }
            } else {
                for i in 0..<3 {
                    let x = CGFloat([-0.01,0.45,0.95][i]) * w
                    let y = CGFloat([0.33,0.14,0.45][i]) * h + CGFloat(seed%11)*h*0.005
                    let unit = h * CGFloat([0.78,0.52,1.0][i])
                    var cloud = Path()
                    for offset in -2...2 {
                        let radius = unit * (0.066 - 0.017 * CGFloat(abs(offset)))
                        cloud.addPath(disk(x+unit*CGFloat(offset)*0.051,y-radius*0.75,radius))
                    }
                    context.fill(cloud,with:.color(.white.opacity(0.28)))
                }
            }

            for layer in 0..<3 {
                let base = CGFloat([0.65,0.74,0.85][layer])
                let amplitude:CGFloat = sea ? 0.026 : space ? 0.073:0.12
                let phase = CGFloat(seed)*0.075 + CGFloat(layer)*1.94
                var ribbon = Path()
                for j in 0...58 {
                    let t = CGFloat(j)/58
                    let angle:CGFloat = t * (sea ? 17:5) + phase
                    let height = base + sin(angle) * amplitude + cos(angle*1.8)*amplitude*0.24
                    if j == 0 { ribbon.move(to:point(t,height)) }
                    else { ribbon.addLine(to:point(t,height)) }
                }
                ribbon.addLine(to:point(1,1.1))
                ribbon.addLine(to:point(0,1.1))
                ribbon.closeSubpath()
                let alpha = [0.46,0.80,1.0][layer]
                context.fill(ribbon,with:.color(land.color.opacity(alpha)))
                context.fill(ribbon,with:.linearGradient(Gradient(colors:[
                    .white.opacity(0.14),ScriptInk.navy.opacity(0.16+Double(layer)*0.06)
                ]),startPoint:point(0,base-amplitude),endPoint:point(0,1)))
                context.stroke(ribbon,with:.color(.white.opacity(sea ? 0.55:0.22)),
                               lineWidth:h*(sea ? 0.008:0.004))
            }
            for i in 0..<23 {
                let x = w * CGFloat((i*91+seed*17)%677) / 677
                let y = h * (0.81 + CGFloat((i*i*71+seed*5)%487)/487*0.18)
                let r = h * (i%4 == 0 ? 0.009:0.005)
                let l = r*(sea ? 5:1.6)
                context.fill(Path(ellipseIn:CGRect(x:x-l,y:y-r,width:l*2,height:r)),
                             with:.color(.white.opacity(0.17)))
            }
        }
    }
}
#endif
