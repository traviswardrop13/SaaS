#if DEBUG || SONA_STUDIO
import SwiftUI
import AVFoundation
import ImageIO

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

/// A local sticker only changes rendering. No picture, file path or selection
/// becomes part of the authored program, JS state, share file or practice log.
private struct ScriptPortrait {
    let image: CGImage
    let actorID: String?

    init?(png: Data?, actorID: String?) {
        guard let png, png.count <= 4 * 1024 * 1024,
              png.starts(with: [137,80,78,71,13,10,26,10]),
              let source = CGImageSourceCreateWithData(png as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              let fields = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w = fields[kCGImagePropertyPixelWidth] as? Int, (1...4096).contains(w),
              let h = fields[kCGImagePropertyPixelHeight] as? Int, (1...4096).contains(h) else { return nil }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                        kCGImageSourceThumbnailMaxPixelSize:768,
                                        kCGImageSourceCreateThumbnailWithTransform:true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else { return nil }
        self.image = image
        self.actorID = actorID
    }
}

private struct ScriptPortraitKey: EnvironmentKey {
    static let defaultValue: ScriptPortrait? = nil
}

private struct ScriptMusicKey: EnvironmentKey {
    static let defaultValue: Binding<Bool>? = nil
}

private extension EnvironmentValues {
    var scriptPortrait: ScriptPortrait? {
        get { self[ScriptPortraitKey.self] }
        set { self[ScriptPortraitKey.self] = newValue }
    }
    var scriptMusic: Binding<Bool>? {
        get { self[ScriptMusicKey.self] }
        set { self[ScriptMusicKey.self] = newValue }
    }
}

extension View {
    func studioScriptDrawing(png: Data?, actorID: String? = nil) -> some View {
        environment(\.scriptPortrait, ScriptPortrait(png:png,actorID:actorID))
    }

    /// A parent may share one opt-in across rounds. Without it every new
    /// scene is silent until an explicit press of its Music control.
    func studioScriptMusic(_ enabled: Binding<Bool>) -> some View {
        environment(\.scriptMusic, enabled)
    }
}

enum StudioScriptCasting {
    static func preferred(in state: StudioOriginal.State, actorID: String? = nil,
                          moves:[StudioOriginal.Event] = []) -> String? {
        if let actorID, state.actors.contains(where: { $0.id == actorID }) { return actorID }
        // Keep the same identity even if a script temporarily hides the hero.
        for id in ["hero","player","avatar","pilot","buddy","friend","rider","guide","pet"] {
            if state.actors.contains(where: { $0.id == id }) { return id }
        }
        let active = Set(moves.map(\.id))
        func weight(_ actor:StudioOriginal.Actor) -> Double {
            let input: Double = active.contains(actor.id) ? 48 : 0
            let drawing: Double = (actor.art ?? []).isEmpty ? 0 : 15
            return actor.size + input + drawing
        }
        return state.actors.filter(\.visible).max { weight($0) < weight($1) }?.id
    }
}

/// The movement clock runs independently of speech, scoring and win state.
/// A new move, Undo, Reset or leaving the scene discards the old flight.
struct StudioScriptFlight {
    struct Pose {
        let point: CGPoint
        let degrees: Double
    }
    let cues: [StudioOriginal.Motion]
    let start: TimeInterval
    let duration: TimeInterval

    init?(_ cues: [StudioOriginal.Motion]?, start: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard let cues, (1...4).contains(cues.count),
              Set(cues.map(\.id)).count == cues.count,
              cues.allSatisfy({ m in
                  guard (120...990).contains(m.ms), (0...100).contains(m.fromX),
                        (0...100).contains(m.fromY) else { return false }
                  switch m.kind {
                  case "arc": return (1...45).contains(m.power)
                  case "spring": return m.power == 0
                  case "shake": return (1...8).contains(m.power)
                  case "spin": return m.power != 0 && (-2...2).contains(m.power)
                  default: return false
                  }
              }),
              let ms = cues.map(\.ms).max() else { return nil }
        self.cues = cues
        self.start = start
        duration = Double(ms) / 1000
    }

    static func pose(_ cue: StudioOriginal.Motion, x:Double, y:Double, elapsed:Double) -> Pose {
        let fromX = Double(cue.fromX), fromY = Double(cue.fromY)
        let t = min(1, max(0, elapsed*1000 / Double(max(1,cue.ms))))
        var px = x, py = y, degrees = 0.0
        if t < 1 || cue.kind == "spin" {
            switch cue.kind {
            case "arc":
                // Ballistic flight with constant vertical acceleration.
                let lift = min(Double(cue.power),fromY,y)
                px = fromX + (x-fromX)*t
                py = fromY + (y-fromY)*t - 4*lift*t*(1-t)
            case "spring":
                let s = 1 - (cos(12*t) + 0.5*sin(12*t))*exp(-6*t)
                px = fromX + (x-fromX)*s
                py = fromY + (y-fromY)*s
            case "shake":
                px += Double(cue.power)*sin(6 * .pi*t)*(1-t)*(1-t)
            case "spin":
                degrees = 360*Double(cue.power)*t*t*(3-2*t)
            default: break
            }
        }
        return Pose(point:CGPoint(x:min(100,max(0,px)),y:min(100,max(0,py))),degrees:degrees)
    }
}

/// Short, original, band-limited bell sounds. The entire score is synthesized
/// into one bounded mono buffer. No stream, audio session changes or recording.
enum StudioScriptTone {
    static let rate = 22_050

    static func wave(_ score: StudioOriginal.Music) -> Data? {
        let chord = score.kind == "chord"
        guard chord || score.kind == "melody",
              (1...(chord ? 4:8)).contains(score.notes.count),
              !chord || Set(score.notes).count == score.notes.count,
              score.notes.allSatisfy({ (48...84).contains($0) }),
              (60...(chord ? 600:240)).contains(score.ms) else { return nil }
        let count = score.notes.count
        let frames = (chord ? 1:count) * score.ms * rate / 1000
        let keys = score.notes.map { 2 * Double.pi * 440 * pow(2,(Double($0)-69)/12) }
        var data = Data(capacity:44+2*frames)
        func add<T: FixedWidthInteger>(_ value:T) {
            var le = value.littleEndian
            withUnsafeBytes(of:&le) { data.append(contentsOf:$0) }
        }
        data.append(contentsOf:"RIFF".utf8)
        add(UInt32(36+2*frames))
        data.append(contentsOf:"WAVEfmt ".utf8)
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(rate)); add(UInt32(rate*2)); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf:"data".utf8)
        add(UInt32(2*frames))
        for frame in 0..<frames {
            if frame % 512 == 0, Task.isCancelled { return nil }
            let index = chord ? 0 : min(count-1,frame*count/frames)
            let first = chord ? 0 : (index*frames + count-1)/count
            let last = chord ? frames : ((index+1)*frames + count-1)/count
            let t = Double(frame-first) / Double(rate)
            let edge = min(1,Double(frame-first)/72,Double(last-1-frame)/300)
            var sample = 0.0
            for key in index..<(chord ? count : index+1) {
                let phase = keys[key]*t
                sample += sin(phase) + 0.19 * sin(phase*2) + 0.055 * sin(phase*3)
            }
            let gain = (chord ? 1/Double(count) : 1) * exp(-4*t) * edge
            add(Int16(sample * gain * 14_000))
        }
        return data
    }
}

@MainActor private final class ScriptInstrument: ObservableObject {
    private var pending: Task<Void,Never>?
    private var player: AVAudioPlayer?

    func play(_ score: StudioOriginal.Music, volume: Float) {
        stop()
        guard volume.isFinite, volume > 0 else { return }
        // Cancel obsolete PCM generation too, so rapid tapping has a bound.
        pending = Task { [weak self] in
            let job = Task.detached(priority:.userInitiated) { StudioScriptTone.wave(score) }
            let wave = await withTaskCancellationHandler(operation:{ await job.value },onCancel:{ job.cancel() })
            guard let self, !Task.isCancelled, let wave, let tone = try? AVAudioPlayer(data:wave) else { return }
            tone.volume = min(1,volume)*0.70
            if tone.play() { self.player = tone }
        }
    }

    func stop() {
        pending?.cancel()
        pending = nil
        player?.stop()
        player = nil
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
    var poses: [String:CGPoint] = [:]
    private var unit: CGFloat { max(1,bounds.height) / 100 }

    func diameter(_ actor: StudioOriginal.Actor) -> CGFloat {
        max(min(26,unit * 12), CGFloat(actor.size) * unit)
    }

    func center(_ actor: StudioOriginal.Actor) -> CGPoint {
        let point = poses[actor.id] ?? CGPoint(x:actor.x,y:actor.y)
        let inset = diameter(actor) * 0.52 + min(6, 2.4 * unit)
        return CGPoint(
            x: min(bounds.width-inset, max(inset, bounds.width * point.x / 100)),
            y: min(bounds.height-inset, max(inset, bounds.height * point.y / 100))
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

private extension StudioOriginal.Actor {
    // Some drawn characters use a different emoji as their VM placeholder.
    // Match the named role, layer count and base geometry from imagine-art.js.
    // These survive painting, moving and exporting a project. A regular rocket
    // or an unrelated illustration must keep its original name.
    var moveLabel: String {
        guard let layers = art, let base = layers.first,
              ["hero","pal","gift","friend","object"].contains(id) else { return icon }
        switch (icon, layers.count, base.kind) {
        case ("🚀",15,"rect") where base.points == [22,50,56,35]: return "the astronaut"
        case ("🐚",15,"oval") where base.points == [49,46,39,35]: return "the mermaid"
        case ("🪄",15,"oval") where base.points == [22,47,20,21]: return "the fairy"
        case ("🦖",15,"poly") where base.points == [5,53,24,65,41,54,53,79,25,83,10,74]: return "the dinosaur"
        case ("🦖",15,"poly") where base.points == [2,40,11,14,31,16,50,3,69,16,89,14,98,40,50,82]: return "the triceratops"
        case ("💎",14,"rect") where base.points == [7,35,86,56]: return "the treasure chest"
        case ("⚡",14,"poly") where base.points == [28,43,3,26,8,49,29,64]: return "the lightning sprite"
        default: return icon
        }
    }
}

private extension StudioOriginal.State {
    func number(_ piece:CastMember) -> Int? {
        let label = piece.moveLabel
        let same = actors.filter { $0.visible && $0.icon == piece.icon && $0.moveLabel == label }
        guard same.count > 1, let index = same.firstIndex(where: { $0.id == piece.id }) else { return nil }
        return index+1
    }

    func icon(_ id:String, drawing:String? = nil) -> String {
        if drawing == id { return "your character" }
        guard let piece = actors.first(where: { $0.id == id }) else { return "" }
        guard let number = number(piece) else { return piece.moveLabel }
        return "\(piece.moveLabel) \(number)"
    }

    func name(_ event: Move, drawing:String? = nil) -> String {
        switch event.type {
        case "drop": return "Move \(icon(event.id,drawing:drawing)) to \(icon(event.target,drawing:drawing))"
        case "swipe": return "Swipe \(icon(event.id,drawing:drawing)) \(event.target)"
        default: return "Tap \(icon(event.id,drawing:drawing))"
        }
    }
}

@MainActor private final class ScriptSession: ObservableObject {
    let source: String
    let book: Bool
    let opening: SceneState?
    let hasMusic: Bool
    let hasAuthoredMotion: Bool
    let principal: String?
    @Published private(set) var flight: StudioScriptFlight?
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
        hasAuthoredMotion = !book && source.range(of:#"(->|;)\s*(arc|spring|spin|shake)\s+"#,options:.regularExpression) != nil
        hasMusic = !book && source.range(of:#"(->|;)\s*(chord|melody)\s+"#,options:.regularExpression) != nil
        let actions = opening.flatMap { book ? nil : StudioOriginal.events(source,state:$0) } ?? []
        principal = opening.flatMap { StudioScriptCasting.preferred(in:$0,moves:actions) }
        frame = opening
        moves = actions
    }

    func role(_ portrait: ScriptPortrait?) -> String? {
        guard let portrait else { return nil }
        let selected = portrait.actorID.flatMap { value in
            opening?.actors.contains(where:{$0.id == value}) == true ? value : nil
        } ?? principal
        guard let id=selected else {return nil}
        // Do not cover a region whose color or identity the game changes.
        let key=NSRegularExpression.escapedPattern(for:id)
        let pattern=#"(?:->|;)\s*(?:paint|icon)\s+"# + key + #"\s"#
        return source.range(of:pattern,options:.regularExpression)==nil ? id:nil
    }

    func stopMotion() {
        if flight != nil { flight = nil }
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
        flight = StudioScriptFlight(state.motion)
        frame = state
        moves = state.won ? [] : StudioOriginal.events(source,state:state)
        stuck = !state.won && moves.isEmpty
    }

    func undo() {
        guard let previous = history.popLast() else { return }
        display(previous.settled)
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
              let next = StudioOriginal.act(source,state:frame,event:move)
        else { return false }
        if next.settled != frame.settled {
            if history.count >= 64 { history.removeFirst() }
            history.append(frame.settled)
        } else if next.music == nil && next.motion == nil {
            return false
        }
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
    @Environment(\.scriptPortrait) private var portrait
    @Environment(\.scriptMusic) private var sharedMusic
    @StateObject private var instrument = ScriptInstrument()
    @State private var localMusic = false
    private var music: Binding<Bool> { sharedMusic ?? $localMusic }
    private var allowedVolume: Float { volume ?? (sound == nil ? 0.75 : 0) }
    private var drawing: String? { session.role(portrait) }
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
                        if session.hasMusic { musicControls(frame) }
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
                saveFrame?(won ? session.frame?.settled : nil)
                onReady(won)
            }
        }
        .onChange(of:phase) { if $0 != .active { pause() } }
        .onChange(of:volume) { value in
            instrument.stop()
            if value == 0 { sound?.stop() }
        }
        .onChange(of:music.wrappedValue) { if !$0 { instrument.stop() } }
        .onChange(of:reduceMotion) { if $0 { session.stopMotion() } }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)) { _ in pause() }
        #if canImport(SonaFamilyAccess)
        .nativeReminderAudioOwner(instrument) { $0.stop() }
        #endif
        #endif
        .onDisappear { pause() }
    }

    private func pause() {
        if !session.book { sound?.stop() }
        instrument.stop()
        session.stopMotion()
        session.deselect()
    }

    private func send(_ move:Move) {
        guard phase == .active else { return }
        let animated = !reduceMotion && !session.hasAuthoredMotion
        let accepted = withAnimation(animated ? .spring(response:0.4,dampingFraction:0.79) : nil) {
            session.perform(move)
        }
        guard accepted, let frame = session.frame else { return }
        if session.hasMusic {
            instrument.stop()
            if let score = frame.music, music.wrappedValue {
                instrument.play(score,volume:allowedVolume)
            }
        } else if let sound {
            let note = QuestBand.Note(key:frame.won ? 4 : (session.history.count-1)%4,
                                      instrument:frame.won ? 1 : 0,duration:0.25)
            sound.play(note,volume:volume,generation:sound.generation)
        }
    }

    private func instruction(_ frame:SceneState) -> String {
        if frame.won { return frame.message == session.history.last?.message ? "You did it!" : frame.message }
        if session.stuck { return "Try Undo or start again." }
        if let hint = session.hint { return frame.name(hint,drawing:drawing) }
        if let selected = session.selected { return "Choose a move for \(frame.icon(selected,drawing:drawing))." }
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
                        Text(frame.name(event,drawing:drawing))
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

    private func musicControls(_ frame: SceneState) -> some View {
        let enabled = music.wrappedValue
        let audible = allowedVolume.isFinite && allowedVolume > 0
        return HStack(spacing:12) {
            Button {
                if enabled { instrument.stop() }
                music.wrappedValue.toggle()
            } label: {
                Label(enabled ? "Music on" : "Music off",systemImage:enabled ? "speaker.wave.2.fill":"speaker.slash.fill")
                    .frame(maxWidth:.infinity,minHeight:44)
                    .foregroundColor(enabled ? .white:ScriptInk.navy)
                    .background(enabled ? ScriptInk.teal:.white,in:Capsule())
            }
            .accessibilityValue(enabled ? "On" : "Off")
            .accessibilityIdentifier("script-music")
            if let score = frame.music, enabled {
                Button {
                    guard phase == .active else { return }
                    instrument.play(score,volume:allowedVolume)
                } label: {
                    Label("Play again",systemImage:"music.note")
                        .frame(maxWidth:.infinity,minHeight:44)
                        .foregroundColor(ScriptInk.navy)
                        .background(ScriptInk.honey,in:Capsule())
                }
                .disabled(!audible)
                .accessibilityIdentifier("script-play-music")
            }
        }
        .font(.system(.callout,design:.rounded).weight(.bold))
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
                instrument.stop()
                sound?.stop()
                session.undo()
            }
            control("Reset","arrow.counterclockwise",false,enabled:!session.history.isEmpty) {
                instrument.stop()
                sound?.stop()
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
    private struct Hold {
        let id: String?
        let location: CGPoint
    }
    @Environment(\.scriptPortrait) private var portrait
    @GestureState private var drag: Hold?
    @State private var clock: TimeInterval = 0
    private var role: String? { session.role(portrait) }
    private var flight: StudioScriptFlight? { animate ? session.flight : nil }

    private var playable: Bool { !poster && !session.book && !frame.won && phase == .active }
    private var animate: Bool { !poster && phase == .active && !reduced }
    private var cast: [CastMember] { frame.actors.filter(\.visible) }
    private var interactive: Set<String> { playable ? session.activeIDs : [] }

    var body: some View {
        let clip = RoundedRectangle(cornerRadius:poster ? 14:24,style:.continuous)
        return Color.clear.aspectRatio(1.34,contentMode:.fit)
            .overlay(GeometryReader { proxy in
                scene(geometry(StudioScriptGeometry(bounds:proxy.size)))
            })
            .task(id:flight?.start) {
                guard let trip = flight else { return }
                // A bounded visual clock only. Input, win logic and speech
                // progress never depend on a tick or the end of a flight.
                while !Task.isCancelled {
                    let now = ProcessInfo.processInfo.systemUptime
                    clock = now
                    if now - trip.start >= trip.duration { return }
                    do { try await Task.sleep(nanoseconds:16_000_000) } catch { return }
                }
            }
            .clipShape(clip)
            .overlay(clip.strokeBorder(.white.opacity(0.62),lineWidth:poster ? 1:2)
                .allowsHitTesting(false).accessibilityHidden(true))
            .shadow(color:ScriptInk.navy.opacity(poster ? 0:0.13),radius:6,x:0,y:3)
            .accessibilityElement(children:.contain)
            .accessibilityIdentifier("script-scene")
    }

    private func geometry(_ geometry: StudioScriptGeometry) -> StudioScriptGeometry {
        guard let flight else { return geometry }
        var adjusted = geometry
        for cue in flight.cues {
            if let actor = cast.first(where: { $0.id == cue.id }) {
                let pose = StudioScriptFlight.pose(cue,x:actor.x,y:actor.y,elapsed:clock-flight.start)
                adjusted.poses[actor.id] = pose.point
            }
        }
        return adjusted
    }

    private func spin(_ actor: CastMember) -> Angle {
        guard let flight, let cue = flight.cues.first(where:{ $0.id == actor.id && $0.kind == "spin" }) else { return .zero }
        return .degrees(StudioScriptFlight.pose(cue,x:actor.x,y:actor.y,elapsed:clock-flight.start).degrees)
    }

    private func scene(_ geometry:StudioScriptGeometry) -> some View {
        let lead = playable ? drag?.id : nil
        let target = overTarget(geometry, lead)
        let focus = session.selected ?? session.hint?.id
        return ZStack {
            ScriptVista(frame:frame)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if let hint = session.hint {
                guidance(geometry,hint)
            }
            if let flight, clock > flight.start, clock-flight.start < flight.duration {
                trail(geometry, flight:flight, elapsed:clock-flight.start, skipping:lead)
            }
            ForEach(cast,id:\.id) { actor in
                let active = lead == actor.id
                let destination = target == actor.id || session.hint?.type == "drop" && session.hint?.target == actor.id
                let picked = active || focus == actor.id
                let center = geometry.center(actor)
                let weight = geometry.diameter(actor)
                ScriptSticker(actor:actor,diameter:weight,
                              portrait:actor.id == role ? portrait?.image : nil,
                              number:actor.id != role && (focus != nil || session.showMoves) ? frame.number(actor) : nil,
                              moving:animate && !picked,
                              focused:picked, destination:destination,
                              lift:active, actionable:interactive.contains(actor.id))
                    .rotationEffect(active ? .zero : spin(actor))
                    .position(active ? (drag?.location ?? center) : center)
                    .zIndex(active ? 4 : picked || destination ? 2 : 0)
                    .accessibilityHidden(true)
            }
            if playable {
                surface(geometry)
                    .zIndex(5)
            } else if !poster {
                Color.clear.accessibilityElement()
                    .accessibilityLabel(cast.map { frame.icon($0.id,drawing:role) }.joined(separator:", "))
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

    private func trail(_ geometry:StudioScriptGeometry,flight:StudioScriptFlight,elapsed:Double,skipping:String?) -> some View {
        Canvas { canvas, _ in
            for cue in flight.cues where (cue.kind == "arc" || cue.kind == "spring") && cue.id != skipping {
                let duration = Double(cue.ms)/1000
                guard elapsed < duration, let actor = cast.first(where:{ $0.id == cue.id }) else { continue }
                let fade = max(0,min(1,(duration-elapsed)*10))
                for i in 1...6 {
                    let t = elapsed - Double(i)*min(0.03,duration/10)
                    if t <= 0 { break }
                    var previous = geometry
                    previous.poses[actor.id] = StudioScriptFlight.pose(cue,x:actor.x,y:actor.y,elapsed:t).point
                    let point = previous.center(actor)
                    let r = geometry.diameter(actor)*CGFloat(7-i)*0.014
                    let light = Path(ellipseIn:CGRect(x:point.x-r,y:point.y-r,width:2*r,height:2*r))
                    let color = i % 2 == 0 ? ScriptInk.honey : Color.white
                    canvas.fill(light,with:.color(color.opacity(fade*0.85)))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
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
                    let from = live?.id ?? geometry.nearest(value.startLocation,in:cast,ids:interactive)?.id
                    live = Hold(id:from,location:value.location)
                }
                .onEnded { motion in
                    handle(motion.startLocation,motion.location,geometry:geometry,grabbed:drag?.id)
                }
            )
            .accessibilityRepresentation {
                VStack {
                    ForEach(moves.indices,id:\.self) { i in
                        let event = moves[i]
                        Button(frame.name(event,drawing:role)) { send(event) }
                            .accessibilityHint(session.hint == event ? "Try this move next" : "")
                            .accessibilityIdentifier("script-direct-\(i)")
                    }
                }
            }
    }

    private func handle(_ from:CGPoint,_ to:CGPoint,geometry:StudioScriptGeometry,grabbed:String? = nil) {
        let held = cast.first { $0.id == grabbed && interactive.contains($0.id) }
        guard playable, session.frame == frame,
              let actor = held ?? geometry.nearest(from,in:cast,ids:interactive) else { return }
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
    let portrait: CGImage?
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
            Group {
                if let portrait {
                    Image(decorative:portrait,scale:1).resizable().scaledToFit()
                } else {
                    StudioScriptBadge(actor:actor)
                }
            }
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
        .accessibilityLabel(actor.moveLabel)
    }
}

private struct ScriptSparkles: View {
    let animate: Bool
    @State private var finished = false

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
