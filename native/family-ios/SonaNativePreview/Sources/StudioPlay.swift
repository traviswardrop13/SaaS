#if DEBUG || SONA_STUDIO
import SwiftUI
import SonaSpeechCore

// MARK: - Child play casting
#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
/// Only the protected player receives a current passport seat. A book page
/// may be a projection of either ending, so resolve against the saved edition.
private struct StudioPlayCasting: ViewModifier {
    let activity: StudioActivity
    let index: Int
    @Environment(\.studioIslandShortcut) private var shortcut

    @MainActor func resolve(_ shortcut: StudioPassportShortcut?) -> (png:Data, actorID:String?)? {
        guard let shortcut, !shortcut.seat.borrowed, activity.steps.indices.contains(index),
              activity.steps[index].script != nil,
              let owner = shortcut.library.context?.owner,
              shortcut.library.page(for: shortcut.seat) != nil else { return nil }
        let saved = shortcut.seat.activity
        guard activity == saved || activity == saved.reading(alternate:false)
                || activity == saved.reading(alternate:true) else { return nil }
        return shortcut.library.journeyCasting(saved, owner:owner, step:activity.steps[index])
    }

    func body(content: Content) -> some View {
        let cast = resolve(shortcut)
        content.studioScriptDrawing(png:cast?.png, actorID:cast?.actorID)
    }
}
#endif

extension View {
    func studioPlayCasting(_ activity: StudioActivity, at index: Int) -> some View {
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        modifier(StudioPlayCasting(activity:activity, index:index))
        #else
        self
        #endif
    }
}

// MARK: - Child play screens
/// Child-facing runtime. No creator UI or purchase check on this path. The
/// host owns identity/assignment changes and the existing gameRep receipts.
@MainActor struct StudioPlayView: View {
    let activity: StudioActivity
    let reading: NativeReadingAccess?
    let loadGame: @MainActor () async throws -> NativeSpeechGameSelection?
    let onExit: @MainActor () -> Void
    var useAssignedWords: Bool = false
    var initialPaints: StudioPaints = [:]
    var savePaints: @MainActor (StudioPaints) -> Bool = { _ in true }
    var privateArt: @MainActor (Int) -> Data? = { _ in nil }
    @State private var paints: StudioPaints = [:]
    @State private var restored = false
    @State private var gallery = [Int:StudioOriginal.State]()
    @State private var selectedFrame = 0
    @State private var failedSave = false
    @Environment(\.scenePhase) private var scenePhase

    private enum Phase {
        case cover, opening, book, game(NativeSpeechGameSelection), done, age, unavailable
    }
    @State private var phase = Phase.cover
    @State private var attempt = UUID()

    var body: some View {
        Group {
            if let reading, reading.isCurrent(), activity.isValid {
                switch phase {
                case .cover: cover(done: false)
                case .opening:
                    VStack(spacing: 18) {
                        ProgressView("Getting ready…")
                        Button("Go back", action: onExit).frame(minHeight: 44)
                    }.task(id: attempt) { await prepare(reading) }
                case .book:
                    StudioPlayBook(activity: activity, access: reading, privateArt:privateArt, onExit: onExit) { phase = .done }
                case .game(let selection):
                    NativeSayPlayRound(gameID: "studio", selection: selection,
                        isCurrent: reading.isCurrent, credit: reading.credit,
                        onFinish: { phase = .done }, onReplay: nil, onExit: onExit) {
                            StudioPlayBoard(activity: activity, access: reading, selection: selection, paints: $paints,
                                            persist: saveArtwork, capture: { gallery[$0] = $1 }, onExit: onExit)
                        }
                case .done: cover(done: true)
                case .age: unavailable("Let’s try a different sound for now.")
                case .unavailable: unavailable("This activity couldn’t open.", retry: true)
                }
            } else {
                unavailable("This activity is no longer available here.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SonaPalette.paper.ignoresSafeArea())
        .foregroundStyle(SonaPalette.ink)
        .preferredColorScheme(.light)
        .interactiveDismissDisabled()
        .onAppear {
            if !restored { paints = initialPaints; restored = true }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .inactive && restored && paints != initialPaints { saveArtwork() }
        }
        .alert("Your colors couldn’t be saved.", isPresented: $failedSave) {
            Button("Try again") { saveArtwork() }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("You can still play. Your colors may disappear when you leave.")
        }
    }

    private func saveArtwork() {
        guard activity.route.contains("color"), reading?.isCurrent() == true else { return }
        failedSave = !savePaints(paints)
    }

    private func prepare(_ access: NativeReadingAccess) async {
        guard activity.kind == "game" else { phase = .book; return }
        do {
            // The native game chooses the repetition count, difficulty, profile
            // and any assigned position/words. Never replace an assignment.
            guard let base = try await loadGame(), base.sound == activity.sound,
                  base.targets.count >= activity.steps.count else { phase = .unavailable; return }
            var targets = [NativeSpeechGameSelection.Target]()
            let assigned = useAssignedWords || base.targets.contains { $0.position != "i" }
            for (index, step) in activity.steps.enumerated() {
                guard access.isCurrent(), !Task.isCancelled else { return }
                let checked = try await access.selection(activity.pageInput(step))
                guard checked.sound == activity.sound,
                      checked.word?.lowercased() == step.word else { phase = .age; return }
                targets.append(assigned ? base.targets[index] : .init(
                    word: step.word, emoji: step.emoji, position: "i", promptPieces: checked.promptPieces))
            }
            guard access.isCurrent(), !Task.isCancelled else { return }
            // No generated title or caption is ever handed to the voice service.
            phase = .game(.init(title: activity.title, intro: nil, sayings: base.sayings,
                targets: targets, sound: base.sound, voice: base.voice,
                voiceOn: base.voiceOn && base.soundOn != false, soundOn: base.soundOn,
                isSimple: base.isSimple, volume: base.volume))
        } catch {
            if !Task.isCancelled { phase = .unavailable }
        }
    }

    @ViewBuilder private func cover(done: Bool) -> some View {
        if activity.hasJourney {
            StudioWorldMap(activity: activity, paints: paints, done: done, onStart: {
                attempt = UUID()
                phase = .opening
            }, onExit: onExit)
        } else {
            ordinaryCover(done: done)
        }
    }

    private func ordinaryCover(done: Bool) -> some View {
        let game = activity.kind == "game"
        return GeometryReader { box in
            ScrollView {
                VStack(spacing: 22) {
                    if done && game && activity.isOriginal && !gallery.isEmpty {
                        finishedGallery(height:min(365, max(185, box.size.height * 0.36)))
                    } else {
                        StudioPlayScene(activity: activity, index: 0, cover: true, celebrating: done)
                            .frame(height: min(400, max(185, box.size.height * 0.39)))
                    }
                    if done {
                        Text(game ? (activity.isOriginal ? "You did it!" : "Treasure found!") : "The End")
                            .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                            .accessibilityAddTraits(.isHeader)
                        if game && !activity.isOriginal {
                            HStack(spacing: 6) {
                                ForEach(activity.steps.indices, id: \.self) { i in
                                    Text(activity.steps[i].item).font(.system(size: 28))
                                }
                            }
                        }
                    }
                    Text(activity.title)
                        .font(.system(done ? .headline : .largeTitle, design: .rounded).weight(.heavy))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    if !done && game {
                        Text(activity.isOriginal ? "Say a word to unlock each round." : "Say a word to open each puzzle. Collect all \(activity.steps.count) treasures!")
                            .font(.system(.body, design: .rounded).weight(.medium))
                            .foregroundStyle(SonaPalette.muted).multilineTextAlignment(.center)
                    }
                    Button {
                        gallery.removeAll()
                        selectedFrame = 0
                        attempt = UUID()
                        phase = .opening
                    } label: {
                        Label(game ? (done ? "Play again" : "Let’s play") : (done ? "Read again" : "Open story"),
                              systemImage: game ? "play.fill" : "book.fill").studioPrimary()
                    }
                    .accessibilityIdentifier("studio-begin")
                    if done { StudioPassportVisitLink() }
                    Button(game ? "Back to Games" : "Back to Books", action: onExit)
                        .font(.system(.headline, design: .rounded)).frame(minHeight: 44)
                }
                .padding(22).frame(maxWidth: 650, minHeight: box.size.height)
                .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(SonaPressStyle())
    }

    @ViewBuilder private func finishedGallery(height:CGFloat) -> some View {
        let slots = activity.steps.indices.filter { gallery[$0] != nil }
        if let first = slots.first {
            let active = slots.contains(selectedFrame) ? selectedFrame : first
            if let code = activity.steps[active].script {
                StudioScriptPoster(source:code,book:false,finished:gallery[active])
                    .studioPlayCasting(activity, at: active)
                    .frame(height:height)
                    .accessibilityHidden(false)
                    .accessibilityLabel(activity.steps[active].text)
                HStack(spacing:7) {
                    ForEach(slots,id:\.self) { i in
                        Button { selectedFrame = i } label: {
                            if let source=activity.steps[i].script {
                                StudioScriptPoster(source:source,book:false,finished:gallery[i])
                                    .studioPlayCasting(activity, at: i)
                                    .frame(maxWidth:80,minHeight:44)
                                    .padding(2)
                                    .overlay(RoundedRectangle(cornerRadius:15)
                                        .strokeBorder(i == active ? SonaPalette.teal : Color.clear,lineWidth:3))
                            }
                        }
                        .accessibilityLabel("Round \(i+1). " + activity.steps[i].text)
                        .accessibilityAddTraits(i == active ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func unavailable(_ text: String, retry: Bool = false) -> some View {
        VStack(spacing: 20) {
            Text(text).font(.headline).multilineTextAlignment(.center)
            if retry { Button("Try again") { attempt = UUID(); phase = .opening }.frame(minHeight: 44) }
            Button("Go back", action: onExit).buttonStyle(.borderedProminent).tint(SonaPalette.teal)
        }.padding(24)
    }
}

private extension StudioActivity {
    func pageInput(_ step: StudioStep) -> NativeReadingPageInput {
        NativeReadingPageInput(title: title, sound: sound, caption: step.text,
                               word: step.word, captions: steps.map(\.text))
    }
}

/// Captions never enter GameSpeechNarration, including on a replay. In the
/// stock word gate, only Sona's own catalog word is available to model.
@MainActor final class StudioPlayVoice: ObservableObject {
    private let driver = ApplePracticeAudioDriver()
    @Published private(set) var speaking = false
    private var turn = UUID()

    init() { driver.setInterruptionHandler { [weak self] in self?.stop() } }

    @discardableResult
    func read(_ text: String, volume: Float) async -> Bool {
        guard !Task.isCancelled else { return false }
        guard volume > 0, !text.isEmpty else { return true }
        stop()
        let id = turn
        speaking = true
        do {
            try await driver.playPrompt(.init(text: text, systemSpeech: .init(text: text), volume: volume))
        } catch is CancellationError {
            if turn == id { speaking = false }
            return false
        } catch {
            // A device without the narrator can still use the printed story.
        }
        guard turn == id else { return false }
        speaking = false
        return !Task.isCancelled
    }

    func stop() {
        turn = UUID()
        driver.stopPlayback()
        speaking = false
    }
}

@MainActor private struct StudioPlayBook: View {
    let activity: StudioActivity
    let access: NativeReadingAccess
    let privateArt: @MainActor (Int) -> Data?
    let onExit: @MainActor () -> Void
    let onFinish: @MainActor () -> Void

    @State private var page = 0
    @State private var readOnly = false
    @State private var unavailablePage: Int?
    @State private var carry = ReadingSpeechAcousticCarry()
    @State private var selection: NativeReadingSelection?
    @State private var moment: ReadingSpeechMomentPlan?
    @State private var retry = false
    @State private var request = UUID()
    @State private var resume = false
    @StateObject private var voice = StudioPlayVoice()
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedArt: UIImage?
    @State private var alternate = false
    @State private var choosing = false
    private var reading: StudioActivity { activity.reading(alternate:alternate) }
    private var step: StudioStep { reading.steps[page] }
    private var artIndex: Int { alternate && page >= 2 ? page + 4 : page }

    var body: some View {
        GeometryReader { box in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        StudioPlayHeader(activity: activity, index: page, onExit: onExit)
                            .disabled(moment != nil)
                            .id("top")
                        Group {
                            if let image = selectedArt {
                                Image(uiImage:image).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius:24))
                                    .accessibilityLabel(step.word)
                            } else { StudioPlayScene(activity:reading, index:page) }
                        }
                            .frame(height: min(365, max(145, box.size.height * 0.32))).id(page)
                        Text(NativeSpeechEmphasis.formatted(selection?.captionPieces ?? [], fallback: step.text))
                            .font(.system(.title2, design: .rounded).weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.center).padding(.vertical, 5)
                            .accessibilityIdentifier("studio-page-text")
                        controls.id("controls")
                    }
                    .padding(18).frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
                .onChange(of: moment?.id) { key in
                    if key != nil { proxy.scrollTo("controls", anchor: .bottom) }
                }
                .onChange(of: choosing) { active in
                    if active { proxy.scrollTo("controls", anchor:.bottom) }
                }
                .onChange(of: page) { _ in proxy.scrollTo("top", anchor: .top) }
            }
        }
        .task(id: request) { await prepare() }
        .nativeReminderAudioOwner(voice) { $0.stop() }
        .onDisappear { voice.stop() }
        .onChange(of: scenePhase) { phase in
            if phase != .active && moment == nil {
                voice.stop()
                if !choosing { resume = true }
            }
        }
    }

    private func prepare() async {
        let id = request
        guard access.isCurrent(), moment == nil, !resume, !choosing else { return }
        selectedArt = privateArt(artIndex).flatMap { UIImage(data:$0) }
        do {
            let current = try await access.selection(reading.pageInput(step))
            guard id == request, access.isCurrent(), !Task.isCancelled, !resume else { return }
            selection = current
            // A route interruption, background event or explicit Stop must not
            // turn into microphone consent or an automatic listening turn.
            if current.voiceOn {
                let finished = await voice.read(step.text, volume: current.volume)
                guard id == request, !Task.isCancelled else { return }
                if !finished { resume = true; return }
            }
            guard id == request, access.isCurrent(), !Task.isCancelled, !resume else { return }
            guard scenePhase == .active else { resume = true; return }
            guard let word = current.word, !readOnly, unavailablePage != page else { return }
            guard word.lowercased() == step.word, current.sound == activity.sound else {
                retry = true
                return
            }
            moment = .init(kind: .book, sound: current.sound, word: word, position: current.position,
                sayTimes: current.sayings, consent: access.consent(), voiceID: current.voiceID,
                volume: current.volume, voiceOn: current.voiceOn, replayCaption: nil)
        } catch {
            if id == request && !Task.isCancelled { retry = true }
        }
    }

    // Closing the microphone is asynchronous. Only the first callback
    // from the current moment may change this page, even on rapid taps.
    private func consume(_ plan: ReadingSpeechMomentPlan) -> Bool {
        guard moment?.id == plan.id, access.isCurrent() else { return false }
        moment = nil
        return true
    }

    private func go(to index: Int, branch: Bool? = nil) {
        guard access.isCurrent(), index >= 0 else { return }
        voice.stop()
        moment = nil
        if page == 1 && index == 2 && activity.fork != nil && branch == nil {
            choosing = true
            request = UUID()
            return
        }
        if let branch { alternate = branch }
        choosing = false
        if index >= activity.steps.count { onFinish(); return }
        selection = nil; retry = false; resume = false
        if index != page { unavailablePage = nil; selectedArt = nil }
        page = index
        request = UUID()
    }

    @ViewBuilder private var controls: some View {
        if choosing, let fork = activity.fork {
            VStack(spacing:12) {
                Text("What happens next?").font(.system(.headline,design:.rounded))
                    .accessibilityAddTraits(.isHeader)
                if let selection, selection.voiceOn && selection.volume > 0 {
                    Button {
                        if voice.speaking { voice.stop(); return }
                        let nonce = request
                        Task { @MainActor in
                            guard choosing, nonce == request, access.isCurrent(), scenePhase == .active else { return }
                            _ = await voice.read(fork.left + ". Or, " + fork.right + ".",volume:selection.volume)
                        }
                    } label: {
                        Label(voice.speaking ? "Stop" : "Hear both choices",systemImage:voice.speaking ? "stop.fill" : "speaker.wave.2.fill")
                            .font(.headline).frame(minHeight:44)
                    }.accessibilityIdentifier("studio-hear-choices")
                }
                ForEach([false,true],id:\.self) { right in
                    Button {
                        guard choosing, scenePhase == .active else { return }
                        go(to:2,branch:right)
                    } label: {
                        HStack {
                            StudioPlayScene(activity:activity.reading(alternate:right),index:2)
                                .frame(width:82,height:66).accessibilityHidden(true)
                            Text(verbatim:right ? fork.right : fork.left)
                                .font(.system(.headline,design:.rounded)).fixedSize(horizontal:false,vertical:true)
                            Spacer()
                            Image(systemName:"chevron.right")
                        }.padding(10).background(.white,in:RoundedRectangle(cornerRadius:20))
                    }.buttonStyle(SonaPressStyle())
                        .accessibilityIdentifier(right ? "studio-fork-right" : "studio-fork-left")
                }
            }
        } else if let plan = moment {
            ReadingSpeechMomentView(plan: plan, isCurrent: {
                access.isCurrent() && moment?.id == plan.id
            }, creditPlayRep: access.credit, onAdvance: { _ in
                if consume(plan) { go(to: page + 1) }
            }, onReadOnly: { scope in
                guard consume(plan) else { return }
                if scope == .visit { readOnly = true }
                else { unavailablePage = page }
            }, onExit: { if consume(plan) { onExit() } }, onMicrophoneAllowed: access.rememberPermission,
            onSkip: { if consume(plan) { go(to: page + 1) } }, acousticCarry: carry,
            emphasizedWord: NativeSpeechEmphasis.formatted(selection?.promptPieces ?? [], fallback: plan.word))
            .id(plan.id)
        } else if retry || resume {
            Button(retry ? "Try again" : "Resume reading") { go(to: page) }
                .buttonStyle(.borderedProminent).tint(SonaPalette.teal)
        } else if let selection {
            HStack(spacing: 12) {
                if page > 0 {
                    Button { go(to: page - 1) } label: {
                        Image(systemName: "arrow.left").frame(width: 46, height: 52)
                    }.accessibilityLabel("Previous page")
                }
                if selection.voiceOn && selection.volume > 0 {
                    Button {
                        if voice.speaking { voice.stop() }
                        else { go(to: page) }
                    } label: {
                        Image(systemName: voice.speaking ? "stop.fill" : "speaker.wave.2.fill")
                            .frame(width: 46, height: 52)
                    }.accessibilityLabel(voice.speaking ? "Stop narration" : "Read aloud")
                }
                if readOnly || unavailablePage == page || selection.word == nil {
                    Button { go(to: page + 1) } label: {
                        Text(page + 1 == activity.steps.count ? "Finish" : "Turn page").studioPrimary()
                    }
                } else { ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Reading") }
            }.buttonStyle(SonaPressStyle())
        } else { ProgressView().accessibilityLabel("Opening page") }
    }
}

extension View {
    func studioPrimary() -> some View {
        font(.system(.headline, design: .rounded).weight(.bold))
            .foregroundStyle(.white).padding(.horizontal, 15).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(SonaPalette.teal, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// A tracked page marker, or a row of treasures collected by the child.
struct StudioPlayHeader: View {
    let activity: StudioActivity
    let index: Int
    let onExit: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onExit) {
                Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                    .background(Color.white, in: Circle())
            }.accessibilityLabel(activity.kind == "game" ? "Back to Games" : "Back to Books")
            Spacer(minLength: 0)
            if activity.kind == "game" {
                HStack(spacing: 5) {
                    ForEach(activity.steps.indices, id: \.self) { i in
                        ZStack {
                            Circle().fill(i <= index ? SonaPalette.yellow : SonaPalette.mint)
                            if i < index && activity.isOriginal { Image(systemName:"checkmark").font(.caption.bold()) }
                            else if i < index { Text(activity.steps[i].item).font(.system(size: 17)) }
                            else { Image(systemName: i == index ? "star.fill" : "circle").font(.caption) }
                        }.frame(width: 27, height: 27)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(index) of \(activity.steps.count) " + (activity.isOriginal ? "rounds done" : (activity.hasJourney ? "stops done" : "treasures found")))
            } else {
                Text(activity.title).font(.system(.subheadline, design: .rounded).weight(.bold))
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text("\(index + 1) / \(activity.steps.count)").font(.caption.bold())
                    .accessibilityLabel("Page \(index + 1) of \(activity.steps.count)")
            }
        }
    }
}

/// Artwork paths are all local. Use Sona's full-body clay poses, not the
/// round profile badges. The picture and prop trade places as the story moves.
struct StudioPlayScene: View {
    let activity: StudioActivity
    let index: Int
    var cover = false
    var celebrating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    private var pose: String {
        if celebrating { return "cheer" }
        let options = activity.buddy == "fox" ? ["rest", "peek", "cheer"] : ["rest", "run", "sit", "peek"]
        return options[index % options.count]
    }

    var body: some View {
        if let program=activity.steps[index].script {
            if activity.kind == "book" && !cover {
                StudioScriptBoard(source:program,book:true,onReady:{ _ in }).id(program)
                    .studioPlayCasting(activity, at: index)
            } else {
                StudioScriptPoster(source:program,book:activity.kind == "book").id(program)
                    .studioPlayCasting(activity, at: index)
            }
        } else if activity.kind == "book" || (!cover && activity.steps[index].scene != nil) {
            StudioIllustration(activity:activity,index:index,celebrating:celebrating)
        } else if cover && activity.hasJourney {
            StudioWorldScene(activity:activity, index:index, paints:[:], celebrating:celebrating)
        } else { scene }
    }

    private var scene: some View {
        let step = activity.steps[index]
        let world = cover ? activity.world : step.world
        // The story shows the pictured word in this sentence. The hunt
        // shows the treasure the child is looking for on this board.
        let picture = activity.kind == "book" && !cover ? step.emoji : step.item
        return GeometryReader { geo in
            let width = geo.size.width, height = geo.size.height
            let size = min(height * 0.85, width * 0.52)
            let right = !cover && index % 2 == 1
            ZStack {
                Image("customize-" + world).resizable().scaledToFill()
                    .frame(width: width, height: height)
                    .scaleEffect(arrived || reduceMotion ? 1 : 1.06, anchor: right ? .bottomTrailing : .bottomLeading)
                Ellipse().fill(Color.black.opacity(0.18)).frame(width: size * 0.72, height: size * 0.09)
                    .blur(radius: 3).position(x: width * (right ? 0.72 : 0.28), y: height * 0.89)
                NativeSetupArtworkImage(path: "/assets/crafted/buddy-" + activity.buddy + "-" + pose + ".webp")
                    .frame(width: size, height: size, alignment: .bottom)
                    .scaleEffect(x: right ? -1 : 1, y: 1)
                    .position(x: width * (right ? 0.72 : 0.28), y: height * 0.9 - size * 0.5)
                if cover && activity.kind == "game" {
                    NativeSetupArtworkImage(path: celebrating ? "/assets/crafted/road-bigchest-open.webp" : "/assets/crafted/road-bigchest.webp")
                        .frame(width: size * 0.8, height: size * 0.8)
                        .position(x: width * 0.72, y: height * 0.56)
                } else {
                    collectible(picture, size: size * 0.45)
                        .rotationEffect(.degrees(arrived || reduceMotion ? 0 : -15))
                        .position(x: width * (right ? 0.28 : 0.72), y: height * (arrived || reduceMotion ? 0.41 : 0.54))
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.white.opacity(0.55), lineWidth: 2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(activity.buddy.capitalized) in a \(world) scene with \(cover && activity.kind == "game" ? "a treasure chest" : picture)")
        .onAppear { if !reduceMotion { withAnimation(.easeOut(duration: 0.55)) { arrived = true } } }
    }

    private func collectible(_ picture: String, size: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.94))
                .overlay(Circle().strokeBorder(SonaPalette.yellow, lineWidth: 4))
            Text(picture).font(.system(size: size * 0.55))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.16), radius: 4, y: 4)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "sparkles").foregroundStyle(SonaPalette.yellow)
                .font(.system(size: size * 0.38)).shadow(radius: 2)
                .offset(x: 6, y: -8)
        }
    }
}
#endif
