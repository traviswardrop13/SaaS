import Combine
import Foundation
import SonaSpeechCore

/// One owner for a Daily Adventure visit. The existing reading turn checks
/// the word locally, carries its quiet gap, and saves the saying before the
/// view is allowed to change pages or hand audio over to the game.
@MainActor final class DailyStoryVoice: ObservableObject {
    enum Phase: Equatable {
        case idle, narrating, primer, asking, listening, checking, accepted
        case retry, denied, paused, unavailable
    }
    @Published private(set) var phase = Phase.idle
    var isRequestingPermission: Bool { turn?.phase == .waiting }
    var needsToSave: Bool { turn?.needsToSave == true }

    private let pages: [NativeReadingPageInput]
    private let access: NativeReadingAccess
    private let voice: GameSpeechNarration
    private let driver: PracticeAudioDriver
    private let carry = ReadingSpeechAcousticCarry()
    private let receipts: [UUID]
    private var page: Int?
    private var generation = UUID()
    private var narration: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var turn: ReadingSpeechMomentController?
    private var observation: AnyCancellable?

    convenience init(story: DailyStory, access: NativeReadingAccess,
                     voice: GameSpeechNarration? = nil, driver: PracticeAudioDriver? = nil) {
        self.init(pages: story.pages.map {
            .init(title: story.title, sound: story.sound, caption: $0.text, word: $0.word)
        }, access: access, voice: voice, driver: driver)
    }

    init(pages: [NativeReadingPageInput], access: NativeReadingAccess,
         voice: GameSpeechNarration? = nil, driver: PracticeAudioDriver? = nil) {
        self.pages = pages
        self.receipts = pages.map { _ in UUID() }
        self.access = access
        self.voice = voice ?? GameSpeechNarration()
        #if os(iOS)
        self.driver = driver ?? ApplePracticeAudioDriver()
        #else
        precondition(driver != nil, "A test audio driver is required")
        self.driver = driver!
        #endif
    }

    func start(page index: Int) {
        guard access.isCurrent() else { stop(); return }
        guard pages.indices.contains(index) else { stop(); phase = .unavailable; return }
        guard index != page || phase == .idle else { return }
        page = index
        read(index)
    }

    func allowMicrophone() {
        guard phase == .primer, access.isCurrent() else { return }
        turn?.allowMicrophone()
    }

    func replay() {
        guard let page, access.isCurrent(), phase != .accepted, phase != .checking,
              phase != .paused, !needsToSave else { return }
        read(page)
    }

    func retry() {
        guard let page, access.isCurrent() else { return }
        if phase == .retry, let turn { turn.retryAfterTap() }
        else if phase == .denied || phase == .unavailable { read(page) }
    }

    func pause() {
        guard ![.idle, .paused, .accepted, .denied, .primer, .unavailable].contains(phase) else { return }
        if let turn { turn.pause() }
        else { release() }
        phase = .paused
    }

    func resume() {
        guard phase == .paused, let page, access.isCurrent() else { return }
        // Retain the reader's pending save across interruption. An accepted
        // word must never be presented as a second practice requirement.
        if let turn, turn.needsToSave || turn.sayings > 0 { turn.retryAfterTap() }
        else { read(page) }
    }

    func stop() {
        release()
        page = nil
        phase = .idle
    }

    func close() async {
        stop()
        await closing?.value
    }

    private func release(cancelPreloads: Bool = true) {
        generation = UUID()
        observation = nil
        if cancelPreloads { voice.cancelPreloads() }
        let prior = closing, output = narration, input = turn
        narration = nil
        turn = nil
        guard output != nil || input != nil else { return }
        output?.cancel()
        driver.stopPlayback()
        driver.setInterruptionHandler(nil)
        closing = Task { [driver] in
            await prior?.value
            await output?.value
            if let input { await input.close() }
            else { _ = await driver.closeMicrophone() }
        }
    }

    private func current(_ id: UUID) -> Bool {
        generation == id && access.isCurrent()
    }

    private func read(_ index: Int) {
        release(cancelPreloads: false)
        let id = generation, prior = closing
        phase = .narrating
        narration = Task { [weak self] in
            await prior?.value
            guard let self, self.current(id), !Task.isCancelled else { return }
            self.closing = nil
            self.driver.setInterruptionHandler { [weak self] in
                if self?.current(id) == true { self?.pause() }
            }
            await self.narrate(index, id: id)
        }
    }

    private func narrate(_ index: Int, id: UUID) async {
        let input = pages[index]
        do {
            let cue = try await access.selection(input)
            guard current(id), !Task.isCancelled else { return }
            guard let word = cue.word, word == input.word, cue.sound == input.sound.uppercased(),
                  !input.caption.isEmpty else { phase = .unavailable; return }
            let plan = ReadingSpeechMomentPlan(id: receipts[index], kind: .talkingStory,
                sound: cue.sound, word: word, position: cue.position, sayTimes: 1,
                consent: access.consent(), voiceID: cue.voiceID, volume: cue.volume,
                voiceOn: cue.voiceOn, replayCaption: input.caption)
            guard plan.isSupported else { phase = .unavailable; return }
            if cue.voiceOn && cue.volume > 0 {
                voice.preload(plan.ask(again: false), voice: cue.voiceID)
                if pages.indices.contains(index + 1) {
                    voice.preload(pages[index + 1].caption, voice: cue.voiceID)
                }
                let line = try await voice.authoredPrompt(input.caption, voice: cue.voiceID,
                                                          volume: cue.volume, timeout: 2.4)
                guard current(id), !Task.isCancelled else { return }
                try await driver.playPrompt(line)
            }
            guard current(id), !Task.isCancelled else { return }
            beginWord(plan, id: id)
        } catch {
            guard current(id), !Task.isCancelled else { return }
            phase = .unavailable
        }
    }

    // The standard reader waits another 1.3 s after .heard to animate a page
    // turn. The adventure owns that animation. Publish once the word has
    // actually been saved and the input tap has closed, before that delay.
    private func accept(_ id: UUID) {
        guard current(id), turn?.phase == .heard, turn?.sayings == 1 else { return }
        release(cancelPreloads: false)
        phase = .accepted
    }

    private func beginWord(_ plan: ReadingSpeechMomentPlan, id: UUID) {
        let model = ReadingSpeechMomentController(plan: plan,
            isCurrent: { [weak self] in self?.current(id) == true },
            creditPlayRep: { [weak self] credit in
                guard let self, self.current(id), credit.gateID == plan.id,
                      credit.sequence == 1 else { throw CancellationError() }
                try await self.access.credit(credit)
            },
            onAdvance: { [weak self] reason in
                if case .heard = reason { self?.accept(id) }
            },
            onReadOnly: { [weak self] scope in
                guard let self, self.current(id) else { return }
                self.phase = scope == .visit ? .denied : .unavailable
            },
            onMicrophoneAllowed: access.rememberPermission,
            acousticCarry: carry, driver: driver, voice: voice)
        turn = model
        observation = model.$phase.sink { [weak self] next in
            guard let self, self.current(id) else { return }
            switch next {
            case .primer: self.phase = .primer
            case .waiting, .speaking, .opening, .gap: self.phase = .asking
            case .listening: self.phase = .listening
            case .checking, .saving: self.phase = .checking
            case .heard:
                // @Published sends during willSet. Validate the stored state
                // on the next main actor turn, including pause and exit.
                Task { [weak self] in self?.accept(id) }
            case .paused: self.phase = .paused
            case .nudge: self.phase = .retry
            case .unavailable: self.phase = .unavailable
            case .closed, .readOnly: break
            }
        }
        model.beginAfterNarration()
    }
}
