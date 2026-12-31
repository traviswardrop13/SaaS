import Foundation
import SonaSpeechCore

// Intercept every request on this test session, including unexpected URLs.
// A held response lets the reader turn a page while its clip is in flight.
private final class ReaderTransport: URLProtocol, @unchecked Sendable {
    @MainActor static var requests: [URLRequest] = []
    @MainActor static var holdNext = false
    @MainActor static var held: ReaderTransport?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Task { @MainActor in
            Self.requests.append(request)
            if Self.holdNext {
                Self.holdNext = false
                Self.held = self
            } else { reply() }
        }
    }
    override func stopLoading() {
        Task { @MainActor in if Self.held === self { Self.held = nil } }
    }

    @MainActor func reply(keep: Bool = true, timeout: Bool = false) {
        if Self.held === self { Self.held = nil }
        if timeout {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                                       headerFields: ["X-Sona-Voice-Keep": keep ? "1" : "0"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data([UInt8(Self.requests.count), 0]))
        client?.urlProtocolDidFinishLoading(self)
    }
}

// The Swift controllers, burst detectors and word checks are the app's.
// This fake replaces the audio hardware, system recognizer and model playback.
@MainActor private final class Audio: PracticeAudioDriver, NativeFeedPromptProviding, GameSpeechPromptProviding {
    enum Failure: Error { case busy }
    var permission = true, available = true, busy = false, opened = false
    var transcript = ""
    var spoken: [String] = []
    var now = 0.0, timestamp = 0.0
    var checks = 0, requests = 0, opens = 0
    var frame: (@MainActor (PracticeAcousticFrame) -> Void)?
    var unavailable: (@MainActor () -> Void)?
    var interrupt: (@MainActor () -> Void)?
    var receipts: [GameSayingCredit] = []
    var moves = 0, finished = 0, optionalReturns = 0
    var failNextSave = false, holdNextSave = false, pauseLastBite = false
    var saves = 0
    var held: CheckedContinuation<Void, Never>?

    func save() async {
        saves += 1
        if holdNextSave {
            holdNextSave = false
            await withCheckedContinuation { held = $0 }
        } else if held != nil {
            // A second attempt would be queued behind the first in storage.
            while held != nil { try? await Task.sleep(nanoseconds: 1_000_000) }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }

    func release() {
        let callback = held
        held = nil
        callback?.resume()
    }

    func setInterruptionHandler(_ handler: (@MainActor () -> Void)?) { interrupt = handler }
    func requestPermissions() async -> Bool { requests += 1; return permission }
    func playPrompt(_ prompt: PracticePrompt) async throws { precondition(!opened); spoken.append(prompt.text) }
    func stopPlayback() {}
    func openMicrophone(onFrame: @escaping @MainActor (PracticeAcousticFrame) -> Void,
                        onInterruption: @escaping @MainActor () -> Void) async throws {
        precondition(!opened && permission)
        opens += 1
        if busy { throw Failure.busy }
        frame = onFrame; opened = true
    }
    func closeMicrophone() async -> String { frame = nil; opened = false; return "" }
    func startRecognition(words: [String], maxMilliseconds: Double) async -> Bool {
        preconditionFailure("Word gates must use the on-device word check")
    }
    func startWordRecognition(onUnavailable: @escaping @MainActor () -> Void) async -> Bool {
        precondition(opened)
        unavailable = onUnavailable
        return available
    }
    func finishRecognition() async -> PracticeRecognitionResult {
        checks += 1
        return .onDevice(transcript)
    }
    func prepare(plan: GameSpeechGatePlan, includeIntro: Bool) async throws -> [PracticePrompt] { [] }
    func ask(selection: NativeFeedSelection, turn: NativeFeedSelection.Turn, repeatAsk: Bool) async throws -> PracticePrompt? { nil }
    func go(selection: NativeFeedSelection) async -> PracticePrompt? { nil }

    func emit(_ level: Double, frames: Int) {
        var bins = [UInt8](repeating: 0, count: 256)
        for i in 2...4 { bins[i] = 245 }
        for _ in 0..<frames {
            timestamp += 20
            frame?(.init(timestampMilliseconds: timestamp, sampleRate: 48_000,
                         samples: [0.005, -0.005, 0.005, -0.005], spectrumDecibels: [-70, -70],
                         energyRMS: level, shapeSpectrumBytes: bins))
        }
    }
    func quiet() { emit(0.005, frames: 27) }
    func say(_ word: String) {
        transcript = word
        quiet()
        emit(0.15, frames: 10)
        quiet()
    }
    func credit(_ value: GameSayingCredit) async throws {
        await save()
        precondition(NativePracticeOccurrenceScope.current != nil)
        if failNextSave { failNextSave = false; throw Failure.busy }
        if !receipts.contains(value) { receipts.append(value) }
    }
    func feed(_ selection: NativeFeedSelection, alreadyAllowed: Bool = true) -> NativeFeedController {
        NativeFeedController(selection: selection, isCurrent: { true }, credit: { try await self.credit($0) },
            onFeed: { _ in await self.save(); self.moves += 1; return self.moves }, onFinish: { self.finished += 1 },
            onReplay: {}, onExit: {}, driver: self, provider: self, automaticallyAdvance: false,
            nowMilliseconds: { self.now }, waitMilliseconds: { ms in
                if ms >= 850 && self.pauseLastBite && self.moves == selection.turns.count {
                    self.pauseLastBite = false
                    self.interrupt?()
                }
                try Task.checkCancellation()
            },
            permissionAlreadyGranted: { alreadyAllowed }, soundResource: { _ in nil })
    }
    func gate(game: String = "bubbles", word: String = "rabbit", position: String = "i",
              times: Int = 1, help: Bool = false) -> GameSpeechGateController {
        let back: (@MainActor () -> Void)?
        if help { back = { self.optionalReturns += 1 } } else { back = nil }
        return GameSpeechGateController(plan: .init(gameID: game, sound: "R", word: word, position: position, sayTimes: times),
            isCurrent: { true }, creditPlayRep: { try await self.credit($0) },
            onEarnedMove: { self.moves += 1 }, onOptionalReturn: back, driver: self, provider: self,
            automaticallyAdvance: false, nowMilliseconds: { self.now })
    }
}

private struct Fixture: Decodable {
    struct Round: Decodable {
        struct Target: Decodable { let word, position: String }
        let game, age, sound: String
        let targets: [Target]
        let sayings: Int
    }
    let gates: [Round]
    let feed: NativeFeedSelection
}

@MainActor @main struct GameVoiceChecks {
    static var failures = 0, checks = 0
    static func expect(_ passed: Bool, _ label: String) {
        checks += 1
        if !passed { failures += 1; print("FAIL   " + label) }
    }
    @discardableResult
    static func waitFor(_ label: String, _ ready: () -> Bool) async -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + 2
        while !ready() && ProcessInfo.processInfo.systemUptime < end {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        let result = ready()
        expect(result, label)
        return result
    }

    private static func play(_ round: Fixture.Round) async {
        let label = round.game + " age " + round.age
        let audio = Audio()
        precondition(round.sound == "R")
        for (index, target) in round.targets.enumerated() {
            let gate = audio.gate(game: round.game, word: target.word, position: target.position, times: round.sayings)
            gate.startAfterConsent()
            guard await waitFor(label + " starts", { gate.phase == .listening }) else { await gate.close(); return }
            audio.quiet()
            expect(audio.moves == index && gate.sayings == 0, label + " requires sound")
            for rep in 1...round.sayings {
                audio.say(target.word)
                let final = rep == round.sayings
                guard await waitFor(label + " accepts " + target.word, { gate.phase == (final ? .earned : .gap) })
                    else { await gate.close(); return }
                expect(audio.moves == index + (final ? 1 : 0), label + " no early move")
                expect(audio.receipts.last == GameSayingCredit(gateID: gate.plan!.id, sequence: rep, gameID: round.game,
                        sound: "R", word: target.word, position: target.position), label + " receipt")
                if !final {
                    audio.quiet()
                    guard await waitFor(label + " next saying", { gate.phase == .listening }) else { await gate.close(); return }
                }
            }
            expect(!audio.opened, label + " stopped recording before touch")
            await gate.close()
        }
        expect(audio.receipts.count == round.targets.count * round.sayings, label + " sayings")
        print("CHECK  \(label) · \(audio.receipts.count) accepted · \(audio.moves) moves")
    }

    private static func bookTests() async {
        let page = ReadingSpeechMomentPlan(kind: .book, sound: "R", word: "rocket", sayTimes: 2,
                                          consent: .allowed, replayCaption: "The rocket is stuck in mud.")
        guard page.isSupported else { expect(false, "Books accept the two-saying page plan"); return }
        let story = ReadingSpeechMomentPlan(kind: .talkingStory, sound: "R", word: "rabbit", sayTimes: 3)
        expect(story.ask(again: false) == "Can you say... rabbit.", "Talking-story prompt unchanged")
        let audio = Audio()
        var turns = 0, readOnly = 0
        func reader(_ plan: ReadingSpeechMomentPlan) -> ReadingSpeechMomentController {
            ReadingSpeechMomentController(plan: plan, isCurrent: { true },
                creditPlayRep: { try await audio.credit($0) }, onAdvance: { _ in turns += 1 },
                onReadOnly: { _ in readOnly += 1 }, driver: audio,
                modelPrompt: { .init(text: $0, systemSpeech: .init(text: $0)) },
                automaticallyAdvance: false, nowMilliseconds: { audio.now })
        }
        let primer = reader(.init(kind: .book, sound: "R", word: "rocket", sayTimes: 2))
        primer.beginAfterNarration()
        expect(primer.phase == .primer && audio.requests == 0, "Book waits for a grown-up on first use")
        expect(primer.status.lowercased().contains("microphone") && primer.status.contains("?"),
               "The first-use Yes and Not now buttons need an explicit microphone question")
        primer.decline()
        await waitFor("Not now keeps the book read-only") { readOnly == 1 }
        await primer.close()
        expect(audio.opens == 0 && audio.spoken.isEmpty, "Declined: no capture or word prompt")

        let book = reader(page)
        book.beginAfterNarration()
        await waitFor("Book automatically asks after narration") { book.phase == .listening }
        expect(audio.spoken == ["Say rocket, two times."] && audio.requests == 1, "Voice uses the page word and count")
        audio.quiet()
        audio.now += 12_001
        book.advance()
        expect(book.phase == .nudge && audio.receipts.isEmpty && turns == 0, "Silence earns nothing")
        book.retryAfterTap()
        await waitFor("Book can listen again") { book.phase == .listening }
        audio.say("banana")
        await waitFor("A different word leaves the requested page in place") { book.phase == .nudge }
        expect(audio.receipts.isEmpty && turns == 0, "A different word earns nothing")
        book.retryAfterTap()
        await waitFor("Book resets after the different word") { book.phase == .gap }
        audio.quiet()
        await waitFor("First saying ready") { book.phase == .listening }
        audio.say("rocket")
        await waitFor("One saying earns one receipt and the page stays open") { book.phase == .gap && book.sayings == 1 }
        expect(audio.receipts.map(\.sequence) == [1] && turns == 0, "One saying never completes the page")
        book.hearAgain()
        await waitFor("Replay reopens after the caption and the remaining request") { book.phase == .gap }
        expect(Array(audio.spoken.suffix(2)) == [page.replayCaption!, "One more time... rocket."],
               "Replay asks for only the remaining saying")
        expect(audio.receipts.count == 1 && turns == 0, "No credit from replay")
        audio.quiet()
        await waitFor("Second saying ready") { book.phase == .listening }
        audio.say("rocket")
        await waitFor("Two independently verified sayings turn one page") { turns == 1 && !audio.opened }
        expect(audio.receipts == [1, 2].map { GameSayingCredit(gateID: page.id, sequence: $0,
                  gameID: "book", sound: "R", word: "rocket", position: "") }, "One unique play receipt per saying")
        await book.close()
    }

    private static func feedTests(_ selection: NativeFeedSelection) async {
        let declined = Audio(), audio = Audio()
        let first = declined.feed(selection, alreadyAllowed: false)
        first.start()
        expect(first.phase == .permission, "Feed asks for grown-up consent")
        first.notNow()
        await first.close()
        expect(declined.requests == 0 && !declined.opened, "No capture after Not now")

        let feed = audio.feed(selection)
        audio.permission = false
        feed.start()
        await waitFor("Feed reports mic denial") { feed.phase == .unavailable || feed.phase == .waiting }
        expect(feed.phase == .unavailable && feed.status.lowercased().contains("microphone"),
               "Feed should explain missing mic access instead of asking the child to speak")
        feed.pick(selection.turns[0].target)
        expect(audio.moves == 0 && audio.receipts.isEmpty && !audio.opened, "Denied mic and picture tap earn nothing")
        audio.permission = true
        feed.listenAgain()
        await waitFor("Feed recovers after permission is granted") { feed.phase == .listening }
        for i in 1...2 {
            audio.quiet()
            audio.now += 9_000; feed.advance()
            if i == 1 { await waitFor("Feed models again after silence") { feed.phase == .listening } }
        }
        await waitFor("Feed stops after silence") { feed.phase == .waiting && !audio.opened }
        expect(audio.checks == 0 && audio.receipts.isEmpty && audio.moves == 0, "Feed never credits a timeout")
        feed.listenAgain()
        await waitFor("Feed listens again") { feed.phase == .listening }
        audio.say("taco")
        await waitFor("Feed rejects wrong word") { feed.phase == .waiting && !audio.opened }
        expect(!feed.heard && audio.receipts.isEmpty, "Feed cannot consume a wrong answer")
        feed.listenAgain()
        await waitFor("Feed retries the same word") { feed.phase == .listening }
        feed.setForeground(false)
        await waitFor("Feed closes in background") { !audio.opened }
        feed.setForeground(true)
        expect(!audio.opened && feed.phase == .waiting, "No capture on foreground")
        feed.listenAgain()
        audio.pauseLastBite = true
        for (i, turn) in selection.turns.enumerated() {
            guard await waitFor("Feed word \(i)", { feed.phase == .listening }) else { break }
            feed.pick(turn.target)
            expect(audio.moves == i, "Feed tap before voice is locked")
            audio.say(turn.target.word)
            await waitFor("Feed opens picture only after local match") { feed.phase == .choosing && !audio.opened }
            feed.pick(turn.choices.first(where: { $0 != turn.target })!)
            expect(audio.moves == i && feed.phase == .choosing, "Feed wrong picture is not a bite")
            feed.pick(turn.target); feed.pick(turn.target)
        }
        await waitFor("Feed interrupted during last celebration") { feed.phase == .paused }
        feed.listenAgain()
        await waitFor("Feed all five bites") { feed.phase == .finished }
        expect(audio.receipts.count == 5 && audio.moves == 5 && audio.finished == 1 && !audio.opened,
               "Feed five spoken matches and five taps yield one finish")
        await feed.close()

        let service = Audio(), mic = Audio()
        let interrupted = service.feed(selection)
        interrupted.start()
        await waitFor("Feed listening before service failure") { interrupted.phase == .listening }
        service.unavailable?()
        await waitFor("Feed stops when word checker fails") { interrupted.phase == .unavailable && !service.opened }
        interrupted.listenAgain()
        await waitFor("Feed can retry an unavailable word checker without losing this turn") { interrupted.phase == .listening }
        await interrupted.close()
        let busy = mic.feed(selection)
        mic.busy = true; busy.start()
        await waitFor("Feed reports busy mic") { busy.phase == .waiting || busy.phase == .unavailable }
        expect(busy.phase == .unavailable && busy.status.lowercased().contains("microphone"),
               "Feed distinguishes an input failure from an unanswered word")
        mic.busy = false; busy.listenAgain()
        await waitFor("Feed recovers from busy mic") { busy.phase == .listening }
        await busy.close()
    }

    private static func gateTests() async {
        let audio = Audio()
        let gate = audio.gate(times: 2)
        audio.permission = false; gate.startAfterConsent()
        await waitFor("Say & Play mic denial returns") { gate.phase == .retry || gate.phase == .unavailable }
        expect(gate.phase == .unavailable && gate.status.lowercased().contains("microphone"),
               "Say & Play shows mic recovery on denial")
        audio.permission = true; gate.startAfterConsent()
        await waitFor("Say & Play mic retry") { gate.phase == .listening }
        audio.quiet()
        audio.now += 13_000; gate.advance()
        await waitFor("Say & Play restarts after silence") { gate.phase == .listening }
        audio.quiet()
        audio.now += 13_000; gate.advance()
        await waitFor("Say & Play silence stops mic") { gate.phase == .retry && !audio.opened }
        expect(audio.checks == 0 && audio.receipts.isEmpty && audio.moves == 0, "Say & Play silence never counts")
        gate.startAfterConsent()
        await waitFor("Say & Play retries") { gate.phase == .listening }
        audio.say("taco")
        await waitFor("Say & Play rejects unrelated word") { gate.phase == .retry && !audio.opened }
        expect(gate.sayings == 0 && audio.receipts.isEmpty, "No credit for a wrong word")
        gate.startAfterConsent()
        await waitFor("Say & Play listens after retry") { gate.phase == .listening }
        audio.failNextSave = true; audio.say("rabbit")
        await waitFor("Save failure offers retry") { gate.phase == .retry && !audio.opened }
        expect(gate.sayings == 0 && audio.moves == 0, "No advance before save")
        gate.startAfterConsent()
        await waitFor("Receipt retried without a new saying") { gate.phase == .listening && gate.sayings == 1 }
        gate.setForeground(false)
        await waitFor("Say & Play pauses") { gate.phase == .paused && !audio.opened }
        gate.setForeground(true)
        expect(gate.phase == .paused && !audio.opened, "Say & Play requires explicit resume")
        gate.startAfterConsent()
        await waitFor("Say & Play resumes") { gate.phase == .listening }
        audio.unavailable?()
        await waitFor("Say & Play closes on service failure") { gate.phase == .unavailable && !audio.opened }
        gate.startAfterConsent()
        if await waitFor("Retry a lost word check after one of two sayings", { gate.phase == .listening }) {
            audio.say("rabbit")
            await waitFor("Retry preserves existing saying") { gate.phase == .earned }
            expect(audio.receipts.map(\.sequence) == [1, 2] && audio.moves == 1, "Retry never doubles a saved saying")
        }
        await gate.close()
        let help = Audio()
        help.available = false
        let optional = help.gate(help: true)
        optional.startAfterConsent()
        await waitFor("Failed optional help returns existing move") { help.optionalReturns == 1 && !help.opened }
        expect(help.moves == 0 && help.receipts.isEmpty, "No bonus move or saying for failed help")
        await optional.close()
    }

    private static func interruptedSaves(_ selection: NativeFeedSelection) async {
        let audio = Audio()
        let gate = audio.gate()
        gate.startAfterConsent()
        await waitFor("Spoken move begins") { gate.phase == .listening }
        audio.holdNextSave = true
        audio.say("rabbit")
        await waitFor("Spoken move save in flight") { audio.held != nil }
        gate.pause()
        gate.startAfterConsent()
        try? await Task.sleep(nanoseconds: 120_000_000)
        audio.release()
        await waitFor("Resume during save delivers the move without another saying") { gate.phase == .earned }
        expect(audio.saves == 1 && audio.moves == 1 && audio.opens == 1, "No double write or extra microphone after an interruption")
        await gate.close()

        let target = selection.turns[0].target
        for duringBite in [false, true] {
            let input = Audio()
            let feed = input.feed(selection)
            feed.start()
            await waitFor("Feed starts before save test") { feed.phase == .listening }
            input.holdNextSave = !duringBite
            input.say(target.word)
            if duringBite {
                await waitFor("Voice saved before bite") { feed.phase == .choosing }
                input.holdNextSave = true
                feed.pick(target)
            }
            await waitFor("Feed save in flight") { input.held != nil }
            feed.pause()
            feed.listenAgain()
            try? await Task.sleep(nanoseconds: 120_000_000)
            input.release()
            await waitFor("Feed resumes after an interrupted " + (duringBite ? "bite" : "word")) {
                feed.phase == (duringBite ? .listening : .choosing)
            }
            expect(input.saves == (duringBite ? 2 : 1) && input.receipts.count == 1 && input.moves == (duringBite ? 1 : 0),
                   "Feed resumes each pending save only once")
            await feed.close()
        }
    }

    private static func narrationTests() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReaderTransport.self]
        config.urlCache = nil
        let session = URLSession(configuration: config)
        let narrator = GameSpeechNarration(session: session)
        defer { narrator.cancelPreloads(); session.invalidateAndCancel() }
        typealias Transport = ReaderTransport

        func hold(_ line: String) async -> Bool {
            Transport.holdNext = true
            narrator.preload(line, voice: "pine")
            return await waitFor("Lookahead starts before the turn for \(line)") { Transport.held != nil }
        }

        let page = "A rocket flies."
        guard await hold(page) else { return }
        // A second preload and a foreground request both join this download.
        narrator.preload(page, voice: "pine")
        Task { @MainActor in Transport.held?.reply() }
        let first = try await narrator.authoredPrompt(page, voice: "pine", volume: 1)
        let replay = try await narrator.authoredPrompt(page, voice: "pine", volume: 0.5)
        expect(Transport.requests.count == 1 && first.encodedAudio != nil &&
               replay.encodedAudio == first.encodedAudio && replay.volume == 0.5,
               "In-flight and completed captions share the clip, not the volume")
        let other = try await narrator.authoredPrompt(page, voice: "birch", volume: 1)
        expect(Transport.requests.count == 2 && other.encodedAudio != nil && other.encodedAudio != first.encodedAudio,
               "A different voice fetches a different clip")

        let word = "Say rocket, two times."
        guard await hold(word) else { return }
        Task { @MainActor in Transport.held?.reply(keep: false) }
        let ephemeral = try await narrator.authoredPrompt(word, voice: "pine", volume: 1)
        let fresh = try await narrator.authoredPrompt(word, voice: "pine", volume: 1)
        expect(Transport.requests.count == 4 && ephemeral.encodedAudio != nil &&
               fresh.encodedAudio != nil && ephemeral.encodedAudio != fresh.encodedAudio,
               "The word prompt uses its preload once when Voice-Keep is zero")

        let slow = "The sun is bright."
        guard await hold(slow) else { return }
        expect(Transport.held!.request.timeoutInterval < 3, "Lookahead has a short deadline")
        Task { @MainActor in Transport.held?.reply(timeout: true) }
        let fallback = try await narrator.authoredPrompt(slow, voice: "pine", volume: 1)
        expect(fallback.systemSpeech?.text == slow && fallback.encodedAudio == nil,
               "A timed-out preload falls back to the same authored line")
        let retry = try await narrator.authoredPrompt(slow, voice: "pine", volume: 1)
        expect(retry.encodedAudio != nil, "A timeout cannot poison later playback")

        guard await hold("Good night.") else { return }
        narrator.cancelPreloads()
        await waitFor("Leaving the reader cancels unfinished requests") { Transport.held == nil }
        let resumed = try await narrator.authoredPrompt("Good night.", voice: "pine", volume: 1)
        expect(resumed.encodedAudio != nil && Transport.requests.count == 8, "A cancelled line can be requested again")
        let ahead = "Rain taps on the roof."
        guard await hold(ahead) else { return }
        Transport.held?.reply(timeout: true)
        // This page is opened well after its download already timed out.
        try await Task.sleep(nanoseconds: 80_000_000)
        let prior = Transport.requests.count
        let ready = try await narrator.authoredPrompt(ahead, voice: "pine", volume: 1)
        expect(ready.systemSpeech?.text == ahead && Transport.requests.count == prior,
               "An already failed preload must not make the reader wait a second time")
        let replayAfterFailure = try await narrator.authoredPrompt(ahead, voice: "pine", volume: 1)
        expect(replayAfterFailure.encodedAudio != nil && Transport.requests.count == prior + 1,
               "An explicit replay can try the voice again")
    }

    static func main() async throws {
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        try await narrationTests()
        await bookTests()
        await interruptedSaves(fixture.feed)
        let checks = fixture.gates.map { round in Task { @MainActor in await play(round) } }
        async let feed: Void = feedTests(fixture.feed)
        await gateTests()
        await feed
        for task in checks { await task.value }
        print("Controller checks: \(Self.checks), failures: \(failures)")
        if failures > 0 { exit(1) }
    }
}
