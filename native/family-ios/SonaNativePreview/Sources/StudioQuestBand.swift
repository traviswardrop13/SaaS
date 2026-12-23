#if DEBUG || SONA_STUDIO
import SwiftUI
#if os(iOS)
import AVFoundation
#endif

@MainActor struct QuestConcert: View {
    let theme: QuestTheme
    let onReady: (Bool) -> Void
    @State private var game: QuestBand
    @State private var audition: Audition?
    @State private var beat: Int?
    @GestureState private var touching = false
    @State private var finger: Int?
    @State private var slow = false
    @State private var encore = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @Environment(\.studioQuestSound) private var sound
    @Environment(\.studioQuestVolume) private var volume

    private struct Audition {
        let id = UUID()
        let notes: [QuestBand.Note]
        let generation: Int?
    }

    init(theme: QuestTheme, onReady: @escaping (Bool) -> Void) {
        self.theme = theme; self.onReady = onReady
        _game = State(initialValue:QuestBand(theme.rules))
    }

    private var instrument: String { ["Marimba","Bottles","Drums"][game.instrument] }
    private var playing: QuestBand.Note? {
        guard let audition, let beat, audition.notes.indices.contains(beat) else { return nil }
        return audition.notes[beat]
    }
    private var keyWidth: CGFloat { 321/CGFloat(game.keys) }
    private var preview: Bool { audition != nil }
    private var muted: Bool { (volume ?? 0) <= 0 || sound == nil }
    private var instruction: String {
        if preview { return muted ? "Watch the lights. Tap a key to join in." : "Listen along. Tap a key to join in." }
        if let key = game.target {
            return game.missed ? "Try number \(key+1) next." : "Play the numbers in order. Start with \(key+1)."
        }
        if game.recording.isEmpty { return "Make your own tune! Try a new instrument." }
        return game.recording.count == 1 ? "One note! Add another." : "Your last \(game.recording.count) notes are ready to play."
    }

    var body: some View {
        VStack(spacing:11) {
            QuestHeading(theme:theme,title:game.solved ? "Your own band" : "Play the tune",
                         detail:instruction,progress:game.progress)
            QuestStage {
                scenery
                score
                keyboard
            }
            HStack(spacing:9) {
                QuestControl(title:preview ? "Stop" : muted ? "Watch" : "Play",
                             symbol:preview ? "stop.fill" : "play.fill",selected:true) {
                    if preview { cancel() } else { hear() }
                }
                .accessibilityIdentifier("quest-band-play")
                QuestControl(title:instrument,symbol:"arrow.triangle.2.circlepath") {
                    cancel()
                    game.instrument = (game.instrument + 1)%3
                }
                .accessibilityHint("Change instrument")
                if game.solved && !game.recording.isEmpty {
                    QuestControl(title:"Clear tune",symbol:"trash",compact:true) {
                        cancel()
                        game.clear()
                    }
                }
            }
            if game.solved && !game.recording.isEmpty {
                HStack(spacing:9) {
                    QuestControl(title:"Undo note",symbol:"arrow.uturn.backward",compact:true) {
                        cancel()
                        game.undo()
                    }
                    QuestControl(title:"Slow",symbol:"tortoise.fill",selected:slow) {
                        cancel()
                        slow.toggle()
                    }
                    .accessibilityAddTraits(slow ? .isSelected : [])
                    QuestControl(title:"Twice",symbol:"repeat",selected:encore) {
                        cancel()
                        encore.toggle()
                    }
                    .accessibilityAddTraits(encore ? .isSelected : [])
                }
            }
        }
        .task(id:audition?.id) { await perform() }
        .onChange(of:phase) { if $0 != .active { cancel() } }
        .onChange(of:volume) { _ in cancel() }
        .onChange(of:game.solved,perform:onReady)
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)) { _ in cancel() }
        #endif
        .onDisappear { cancel() }
    }

    private func cancel() {
        audition = nil
        beat = nil
        sound?.stop()
    }

    private func hear() {
        guard phase == .active else { return }
        cancel()
        let arranged = game.solved && !game.recording.isEmpty
        let notes = game.arrangement(slow:arranged && slow,encore:arranged && encore)
        audition = Audition(notes:notes,generation:sound?.generation)
    }

    private func perform() async {
        guard let sequence = audition else { return }
        for (index,note) in sequence.notes.enumerated() {
            guard !Task.isCancelled, phase == .active, audition?.id == sequence.id,
                  sound?.generation == sequence.generation else { break }
            beat = index
            if let token = sequence.generation { sound?.play(note,volume:volume,generation:token) }
            do { try await Task.sleep(nanoseconds:UInt64(note.duration*1_000_000_000)) }
            catch { break }
        }
        if audition?.id == sequence.id { beat = nil; audition = nil }
    }

    private func strike(_ key: Int) {
        guard phase == .active else { return }
        if audition != nil { cancel() }
        if let sound {
            sound.play(.init(key:key,instrument:game.instrument,duration:game.beat),
                       volume:volume,generation:sound.generation)
        }
        game.play(key,at:ProcessInfo.processInfo.systemUptime)
    }

    private var scenery: some View {
        ZStack {
            Image(theme.backdrop).resizable().scaledToFill().frame(width:360,height:240)
            QuestWeather(scene:theme.scene)
            LinearGradient(colors:[QuestInk.deep.opacity(0.25),QuestInk.deep.opacity(0.82)],startPoint:.top,endPoint:.bottom)
            theme.buddy(game.solved || preview).frame(width:65,height:67)
                .rotationEffect(.degrees(reduced || beat == nil ? 0 : (beat ?? 0)%2 == 0 ? 6 : -6))
                .animation(reduced ? nil : .easeInOut(duration:0.18),value:beat)
                .position(x:42,y:49)
            theme.motif.frame(width:63,height:57)
                .rotationEffect(.degrees(-8)).position(x:317,y:52)
        }
        .frame(width:360,height:240).clipped().accessibilityHidden(true)
    }

    private var score: some View {
        let composing = !game.recording.isEmpty
        let notes = composing ? game.recording : game.score
        let slot: CGFloat = composing ? 21 : 39
        return ZStack {
            RoundedRectangle(cornerRadius:18)
                .fill(QuestInk.deep.opacity(0.86))
                .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(.white.opacity(0.48),lineWidth:1.5))
                .frame(width:213,height:66)
            if !composing {
                ForEach(0..<4,id:\.self) { i in
                    Capsule().fill(.white.opacity(0.27)).frame(width:192,height:1.5)
                        .offset(y:CGFloat(i)*9-14)
                }
            }
            ForEach(notes.indices,id:\.self) { i in
                let note = notes[i]
                let current = preview ? beat.map { $0 % notes.count == i } == true : !composing && i == game.progress
                let done = !composing && i < game.progress
                let x = composing ? CGFloat(i%8)-3.5 : CGFloat(i)-CGFloat(notes.count-1)/2
                let y = composing ? (i<8 ? -13.0 : 13.0) : 10.0-Double(note.key)*5
                ZStack {
                    Circle().fill(tint(note.key))
                    if done && !preview {
                        Image(systemName:"checkmark").font(.system(size:14,weight:.black))
                    } else {
                        Text("\(note.key+1)")
                            .font(.system(size:composing ? 13 : 18,weight:.heavy,design:.rounded))
                    }
                }
                .foregroundStyle(QuestInk.deep)
                .frame(width:slot*0.79,height:slot*0.79)
                .overlay(Circle().strokeBorder(current ? QuestInk.gold : .white,lineWidth:current ? 3 : 1.5))
                .shadow(color:current ? QuestInk.gold : .clear,radius:5)
                .scaleEffect(current && !reduced ? 1.15 : 1)
                .offset(x:slot*x,y:y)
            }
        }
        .position(x:180,y:49)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel((composing ? "Your tune, " : "Play ") + notes.map { String($0.key+1) }.joined(separator:", "))
    }

    private var keyboard: some View {
        ZStack {
            RoundedRectangle(cornerRadius:23)
                .fill(LinearGradient(colors:[theme.color(6),QuestInk.deep],startPoint:.top,endPoint:.bottom))
                .overlay(RoundedRectangle(cornerRadius:23).strokeBorder(QuestInk.pearl.opacity(0.5),lineWidth:2))
                .frame(width:341,height:132)
            HStack(spacing:0) {
                ForEach(0..<game.keys,id:\.self) { key in
                    pad(key).frame(width:keyWidth,height:127)
                }
            }
            .frame(width:321,height:127)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance:0)
                    .updating($touching) { _, held, _ in held = true }
                    .onChanged { value in
                        let point = value.location
                        guard point.x >= 0, point.x < 321, point.y >= 0, point.y < 127 else {
                            finger = nil
                            return
                        }
                        let key = min(game.keys-1,Int(point.x/keyWidth))
                        guard key != finger else { return }
                        finger = key
                        strike(key)
                    }
                    .onEnded { _ in finger = nil }
            )
            .onChange(of:touching) { if !$0 { finger = nil } }
            .accessibilityRepresentation {
                HStack {
                    ForEach(0..<game.keys,id:\.self) { key in
                        Button("\(instrument), \(key+1)") { strike(key) }
                            .accessibilityHint(game.target == key ? "Play this note next" : "")
                            .accessibilityIdentifier("quest-note-\(key)")
                    }
                }
            }
        }.position(x:180,y:160)
    }

    private func tint(_ key: Int) -> Color {
        [Color(red:1,green:0.66,blue:0.67),QuestInk.gold,QuestInk.aqua,
         Color(red:0.71,green:0.77,blue:1),Color(red:0.95,green:0.71,blue:0.97)][key]
    }

    private func pad(_ key: Int) -> some View {
        let active = (finger ?? playing?.key) == key
        let next = !preview && game.target == key
        let width = min(80,keyWidth-7)
        return ZStack {
            switch playing?.instrument ?? game.instrument {
            case 1: bottle(key,width:width)
            case 2: drum(key,width:width)
            default: marimba(key,width:width)
            }
            Text("\(key+1)")
                .font(.system(size:23,weight:.heavy,design:.rounded))
                .foregroundStyle(QuestInk.deep)
                .frame(width:34,height:34)
                .background(QuestInk.pearl,in:Circle())
                .overlay(Circle().strokeBorder(next ? QuestInk.gold : .white,lineWidth:3))
                .offset(y:(playing?.instrument ?? game.instrument) == 1 ? 22 : 7)
        }
        .shadow(color:active ? .white : next ? QuestInk.gold.opacity(0.92) : .clear,radius:active ? 10 : 5)
        .scaleEffect(active && !reduced ? 0.91 : 1)
        .offset(y:active && !reduced ? 4 : 0)
        .animation(reduced ? nil : .spring(response:0.19,dampingFraction:0.63),value:active)
    }

    private func marimba(_ key: Int, width: CGFloat) -> some View {
        let h = 115.0 - Double(key)*8
        return ZStack {
            RoundedRectangle(cornerRadius:12)
                .fill(LinearGradient(colors:[.white,tint(key),tint(key).opacity(0.77)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(tint(key),lineWidth:3))
            VStack {
                Circle().fill(QuestInk.deep.opacity(0.55)).frame(width:7,height:7)
                Spacer()
                Circle().fill(QuestInk.deep.opacity(0.55)).frame(width:7,height:7)
            }.padding(.vertical,8)
        }
        .frame(width:width,height:h)
        .background(RoundedRectangle(cornerRadius:12).fill(QuestInk.deep).offset(y:4))
    }

    private func bottle(_ key: Int, width: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius:6).fill(tint(key).opacity(0.7))
                .frame(width:24,height:48).offset(y:-28)
            Capsule().fill(tint(key)).frame(width:32,height:11).offset(y:-47)
            RoundedRectangle(cornerRadius:17).fill(.white.opacity(0.3))
                .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(tint(key),lineWidth:3))
                .frame(width:width-5,height:76).offset(y:17)
            VStack {
                Spacer()
                RoundedRectangle(cornerRadius:13).fill(tint(key))
                    .frame(width:width-11,height:35+CGFloat(key)*8)
            }.frame(height:102)
            Capsule().fill(.white.opacity(0.81)).frame(width:5,height:25)
                .offset(x:-width/2+12,y:1)
        }
    }

    private func drum(_ key: Int, width: CGFloat) -> some View {
        let h = 80.0 - Double(key)*7
        return ZStack {
            RoundedRectangle(cornerRadius:14).fill(tint(key))
                .frame(width:width,height:h)
            HStack(spacing:width*0.12) {
                ForEach(0..<4,id:\.self) { i in
                    Capsule().fill(QuestInk.deep.opacity(0.36))
                        .frame(width:3,height:h*0.72).rotationEffect(.degrees(i%2==0 ? -11 : 11))
                }
            }
            Ellipse().fill(QuestInk.pearl)
                .overlay(Ellipse().strokeBorder(QuestInk.gold,lineWidth:4))
                .frame(width:width,height:30).offset(y:-h/2+4)
        }
        .offset(y:9)
    }
}
#endif
