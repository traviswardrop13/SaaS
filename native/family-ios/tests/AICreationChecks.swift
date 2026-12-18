import Foundation
#if !DEBUG || !STUDIO_LIFECYCLE_FIXTURES || !SONA_STUDIO || !SONA_STUDIO_SALES || !SONA_STUDIO_JOURNEYS
#error("Run only through tests/ai-creation.py with the in-memory HTTP transport.")
#endif

/// A synthetic provider response passes through the real HTTP request builder,
/// decoder, manuscript compiler, editor and shelf. Nothing leaves this process.
private final class Writer {
    struct Sample: Decodable {
        let brief: StudioOriginalBrief
        let manuscript: StudioManuscript
    }
    struct Payload: Decodable {
        let original: StudioOriginalBrief
        let transaction: String
    }
    let samples: [Sample]
    private(set) var calls = 0
    var status = 200
    var invalid = false
    init() throws {
        let url = Bundle.main.url(forResource: "StudioOriginals", withExtension: "json", subdirectory: "Content")!
        samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: url))
    }

    func intercept(_ request: URLRequest) throws -> (Data, URLResponse) {
        calls += 1
        precondition(request.httpMethod == "POST" && request.url?.path == "/api/studio")
        let bytes = request.httpBody!
        let fields = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        precondition(Set(fields.keys) == ["original", "transaction"])
        let payload = try JSONDecoder().decode(Payload.self, from: bytes)
        precondition(payload.transaction == "synthetic-test-proof")
        let input = payload.original
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        guard status == 200 else { return (Data(), response) }
        let manuscript: StudioManuscript
        if var prior = input.previous, let index = input.pageIndex {
            prior.pages[index].text += " Surprise!"
            manuscript = prior
        } else {
            manuscript = samples.first { $0.brief == input }!.manuscript
        }
        guard let result = StudioOriginal.compile(input, manuscript) else { fatalError("Bad authored fixture") }
        var body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(result)) as! [String: Any]
        if invalid { body["sound"] = "P" }
        let reply: [String: Any] = ["ok": true, "activity": body, "source": "ai",
            "usage": ["inputTokens": 505, "outputTokens": 77, "estimatedMicros": 12]]
        return (try JSONSerialization.data(withJSONObject: reply), response)
    }
}

@main @MainActor struct AICreationChecks {
    static let label = "PrivatePlayer"
    static let household = StudioContext(
        owner: StudioOwner(origin: "app", slot: "", fingerprint: "fixture-only", preview: false), connection: nil)
    static let sibling = StudioContext(
        owner: StudioOwner(origin: "app", slot: "k2", fingerprint: "fixture-only", preview: false), connection: nil)
    static var moves = 0, pages = 0, launches = 0, acceptedTurns = 0

    /// Use the actual device rule evaluator for focus, age and repetition count.
    static func storage(_ focus: StudioFocus, age: Int = 8) throws -> [String: String] {
        func json(_ input: [String: Any]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: input), as: UTF8.self)
        }
        var prefs = try ["sona.profile.v1": json(["childAge": String(age), "onboarded": true,
            "focusSounds": [focus.sound], "targetSound": focus.sound, "wordPosition": focus.position])]
        if !focus.assignedWords.isEmpty {
            prefs["sona.homework.v1"] = try json(["hw": ["id": "test", "due": "2999-01-01",
                "sounds": [focus.sound], "pos": focus.position, "words": focus.assignedWords] as [String: Any]])
        }
        return prefs
    }

    static func launch(_ item: StudioActivity, focus: StudioFocus, age: Int = 8) async throws -> Launch.Phase {
        let values = try storage(focus, age: age)
        let input = try NativeFamilyRules.evaluate(.speechGame, input: ["game": "treasure"], storage: values)
        let base = try JSONDecoder().decode(NativeSpeechGameSelection.self, from: input.value)
        let host = Launch(item, focus: focus, load: { base })
        await host.prepare(NativeReadingAccess(selection: { page in
            let answer = try NativeFamilyRules.evaluate(.bookWord, input: page, storage: values)
            return try JSONDecoder().decode(NativeReadingSelection.self, from: answer.value)
        }))
        if case .game(let actual) = host.phase {
            launches += 1
            precondition(item.steps.count == actual.targets.count && actual.sayings == base.sayings)
            precondition(actual.sound == focus.sound && actual.intro == nil)
            for (index, cue) in actual.targets.enumerated() {
                let gate = GameSpeechGatePlan(gameID: "studio", sound: actual.sound, word: cue.word,
                                              position: cue.position, sayTimes: actual.sayings)
                precondition(gate.isSupported && cue.promptPieces.map(\.text).joined() == cue.word)
                if focus.position == "i" && focus.assignedWords.isEmpty {
                    precondition(cue.word == item.steps[index].word && cue.position == "i")
                } else {
                    precondition(cue.word == base.targets[index].word && cue.position == base.targets[index].position)
                    if !focus.assignedWords.isEmpty { precondition(focus.assignedWords.contains(cue.word)) }
                }
            }
        }
        return host.phase
    }

    static func play(_ item: StudioActivity, shelf: StudioLibrary) async throws {
        let focus = StudioFocus(sound: item.sound, position: "i", assignedWords: [])
        guard let seat = shelf.seat(for: item, owner: household.owner) else { fatalError("Missing playable project") }
        precondition(focus.shows(item) && shelf.chooseIsland(seat))
        let book = item.kind == "book"
        let values = try storage(focus)
        let other = StudioFocus(sound: item.sound == "R" ? "S" : "R", position: "i", assignedWords: [])
        precondition(!other.shows(item))
        let expired = StudioFocus(sound: item.sound, position: "i", assignedWords: [],
            assignment: .init(id: "old", start: "", due: "2026-12-16"))
        precondition(!expired.acceptsCredit(for: item, gameID: book ? "book" : "studio",
            sound: item.sound, day: "2026-12-17"))
        if book {
            let restricted = StudioFocus(sound: item.sound, position: "i", assignedWords: [item.steps[0].word])
            precondition(!restricted.allowsCreation(kind: "book", sound: item.sound))
            precondition(!restricted.shows(item) || item.steps.allSatisfy { $0.word == item.steps[0].word })
            guard case .book = try await launch(item, focus: focus) else { fatalError("Book failed to open") }
            let left = item.reading(alternate: false), right = item.reading(alternate: true)
            precondition(left.steps.prefix(2) == right.steps.prefix(2) && left.steps.last != right.steps.last)
            precondition(left.steps.map(\.word) == right.steps.map(\.word))
        } else {
            guard case .game = try await launch(item, focus: focus) else { fatalError("Game failed to open") }
        }
        for path in book ? [item.reading(alternate: false), item.reading(alternate: true)] : [item] {
            for step in path.steps {
                let code = step.script!
                guard var state = StudioOriginal.start(code, book: book) else { fatalError("Unplayable scene") }
                if book {
                    let answer = try NativeFamilyRules.evaluate(.bookWord, input: path.cueInput(step), storage: values)
                    let cue = try JSONDecoder().decode(NativeReadingSelection.self, from: answer.value)
                    let plan = ReadingSpeechMomentPlan(kind: .book, sound: cue.sound, word: cue.word ?? "",
                        position: cue.position, sayTimes: cue.sayings, consent: .allowed)
                    precondition(plan.isSupported && plan.word.lowercased() == step.word && cue.sound == item.sound)
                    precondition(cue.captionPieces.contains { $0.key == true }, "Missing word in " + step.text)
                    precondition(StudioOriginal.events(code, state: state).isEmpty)
                    pages += 1
                } else {
                    for _ in 0..<20 where !state.won {
                        guard let hint = StudioOriginal.hint(code, state: state),
                              StudioOriginal.events(code, state: state).contains(hint),
                              let next = StudioOriginal.act(code, state: state, event: hint)
                        else { fatalError("Gesture is unreachable in " + item.title) }
                        state = next
                        moves += 1
                    }
                    precondition(state.won && StudioOriginal.events(code, state: state).isEmpty)
                }
                // The receipt is synthetic. Do not infer acoustic accuracy from this test.
                let gate = UUID()
                precondition(focus.acceptsCredit(for: item, gameID: book ? "book" : "studio",
                    sound: item.sound, day: "2026-12-17"))
                precondition(!shelf.earned(gate: gate, sequence: 2, for: seat))
                precondition(shelf.earned(gate: gate, sequence: 1, for: seat),
                    "Receipt failed for \(item.sound) \(item.kind) \(step.word), pack \(StudioWordRotation.index(of: item)); storageFailed=\(shelf.storageFailed), passportSaveFailed=\(shelf.passportSaveFailed)")
                precondition(!shelf.earned(gate: gate, sequence: 1, for: seat))
                acceptedTurns += 1
            }
        }
        precondition(shelf.page(for: seat)!.stars > 0)
        shelf.bind(sibling)
        precondition(shelf.parent.isEmpty && shelf.page(for: seat) == nil)
        precondition(!shelf.earned(gate: UUID(), sequence: 1, for: seat))
        do {
            try shelf.save(item, owner: household.owner)
            fatalError("Stale parent saved in another profile")
        } catch StudioFailure.changed {}
        shelf.bind(household)
        precondition(shelf.page(for: seat) == nil)
        let newSeat = shelf.seat(for: item, owner: household.owner)!
        precondition(shelf.page(for: newSeat)!.stars > 0)
    }

    private static func exercise(_ first: StudioOriginalBrief, hosted: Bool, writer: Writer) async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let owner = household.owner
        func reopen() -> StudioLibrary {
            let fresh = StudioLibrary(root: tmp, api: StudioAPI(fixture: { try writer.intercept($0) }))
            fresh.bind(household)
            precondition(!fresh.storageFailed)
            return fresh
        }
        let startCalls = writer.calls
        let access = StudioImagineAccess(sounds: [first.sound], books: [first.sound], profileLabel: label)
        let isGame = first.kind == "game"
        var shelf = reopen()
        var doc = StudioOriginalDocument()
        doc.kind = first.kind
        doc.length = first.length
        func submit() throws -> StudioOriginalBrief {
            try doc.proposal(defaultSound: first.sound, choices: [first.sound], privateLabel: label)
        }
        func write(_ request: StudioOriginalBrief) async throws {
            if hosted {
                let output = try await shelf.createOriginal(request, transaction: "synthetic-test-proof", owner: owner)
                try doc.accept(output.activity, for: request, privateLabel: label, usage: output.usage)
                precondition(doc.versions.last?.source == .server)
            } else {
                let output = try await access.build(request, prior: doc.versions.last?.offlinePlan)
                if request.sound == "R" {
                    let plan = try JSONSerialization.jsonObject(with: Data(output.plan.utf8)) as! [String: Any]
                    precondition(plan["hero"] as? String == (isGame ? "puppy" : "elephant"), "Lost requested animal theme")
                }
                try doc.accept(output.item, for: request, privateLabel: label, offlinePlan: output.plan)
                precondition(doc.versions.last?.source == .manual)
            }
        }
        for idea in ["Include PrivatePlayer in space.", "Send a game to test@example.com", ""] {
            doc.idea = idea
            do { _ = try submit(); fatalError("Unsafe or empty prompt accepted") }
            catch StudioOriginalFailure.idea {}
        }
        doc.idea = first.idea
        var request = try submit()
        request.localSet = first.localSet
        precondition(request == first)
        try await write(request)
        var previous: StudioActivity?
        for copy in [false, true] {
            if copy {
                let saved = shelf.parent.first!
                let plan = access.checkedPlan(shelf.offlinePlan(for: saved, owner: owner), for: saved)
                precondition((plan != nil) == !hosted)
                doc = StudioOriginalDocument()
                doc.open(saved, offlinePlan: plan)
                if hosted { doc.revisionIndex = isGame ? 1 : doc.pages.count - 1 }
                doc.idea = hosted ? "Add a little surprise." : isGame ? "Make round two a swipe." : "Take them underwater."
                let revision = try submit()
                precondition(revision.localSet == first.localSet)
                if hosted {
                    writer.status = 404
                    do { try await write(revision); fatalError("Unavailable writer succeeded") }
                    catch StudioOriginalFailure.disabled {}
                    writer.status = 200
                    writer.invalid = true
                    do { try await write(revision); fatalError("Mismatched target accepted") }
                    catch StudioOriginalFailure.response {}
                    writer.invalid = false
                    precondition(doc.current == saved && doc.idea == revision.idea && shelf.parent == [saved])
                }
                try await write(revision)
                precondition(doc.current!.id != saved.id && doc.current!.steps + (doc.current!.fork?.alternate ?? []) !=
                    saved.steps + (saved.fork?.alternate ?? []))
                previous = saved
            }
            let item = doc.current!
            precondition(!doc.reviewed && !shelf.parent.contains(item))
            for i in doc.pages.indices {
                precondition(!doc.reviewed)
                doc.approve(i)
            }
            precondition(doc.reviewed && doc.nextUnchecked == nil)
            try shelf.save(item, owner: owner, offlinePlan: doc.versions.last?.offlinePlan)
            let stored = try String(contentsOf: tmp.appendingPathComponent(owner.file), encoding: .utf8)
            for privateText in [first.idea, label, "synthetic-test-proof", "Add a little surprise."] {
                precondition(!stored.contains(privateText))
            }
            shelf = reopen()
            precondition(shelf.parent == [item] + [previous].compactMap { $0 })
            try await play(item, shelf: shelf)
            if !hosted && !copy {
                let data = try StudioPortable.encode(item, privateLabel: label)
                let back = try StudioPortable.check(data, replyTo: nil, privateLabel: label)
                precondition(back.steps == item.steps && back.fork == item.fork)
                if item.sound == "R", item.kind == "book" {
                    let assigned = StudioCatalog.shared.words["R"]!.map(\.word)
                    let plan = StudioFocus(sound: "R", position: "i", assignedWords: assigned)
                    precondition(plan.shows(item) == item.steps.allSatisfy { assigned.contains($0.word) })
                    let next = StudioWordRotation.next(sound: "R", saved: [item], assignedWords: assigned)
                    precondition(StudioWordRotation.groups("R")[next].allSatisfy { assigned.contains($0.word) })
                    let final = StudioFocus(sound: "R", position: "f", assignedWords: [])
                    precondition(!final.shows(item) && !final.allowsCreation(kind: "book", sound: "R"))
                }
            }
            if copy && isGame && item.sound == "R" {
                for (position, assigned) in [("mix", []), ("m", []), ("f", []), ("i", ["rock", "rain"]), ("mix", ["car", "rain"])] {
                    let focus = StudioFocus(sound: "R", position: position, assignedWords: assigned)
                    guard focus.allowsCreation(kind: "game", sound: "R"), focus.shows(item),
                          focus.acceptsCredit(for: item, gameID: "studio", sound: "R", day: "2026-12-17"),
                          case .game = try await launch(item, focus: focus) else { fatalError("Assigned game failed") }
                }
                let early = StudioFocus(sound: "R", position: "i", assignedWords: [])
                guard case .age = try await launch(item, focus: early, age: 3) else { fatalError("Missing age gate") }
            }
        }
        precondition(writer.calls - startCalls == (hosted ? 4 : 0))
        try shelf.erase(owner)
        precondition(reopen().parent.isEmpty)
    }

    static func main() async throws {
        let writer = try Writer()
        for sample in writer.samples {
            try await exercise(sample.brief, hosted: true, writer: writer)
        }
        let banks = StudioCatalog.shared.words.keys.sorted()
        precondition(!banks.isEmpty)
        for sound in banks {
            for kind in ["game", "book"] {
                let idea: String
                if sound == "R" {
                    idea = kind == "game" ? "Make a game about animals." : "A bedtime book about zoo animals."
                } else {
                    idea = kind == "game" ? "A dinosaur race in space." : "A purple dragon and a unicorn find treasure in a castle."
                }
                let sets = StudioWordRotation.groups(sound)
                precondition(sets.count >= 2)
                for (index, group) in sets.enumerated() {
                    let brief = StudioOriginalBrief(localSet: index, kind: kind, sound: sound, length: 4, idea: idea)
                    let expected = group.map(\.word)
                    precondition(StudioOriginal.words(brief) == (kind == "game" ? expected : expected + expected.suffix(2)))
                    try await exercise(brief, hosted: false, writer: writer)
                }
            }
        }
        let sequences = banks.reduce(0) { $0 + StudioWordRotation.groups($1).count }
        print("PASS \(writer.samples.count) synthetic provider projects plus games and books for \(sequences) sequences in \(banks.count) sound banks. Original and edited copies persisted, reopened and played.")
        print("PASS \(launches) game launches, \(moves) gestures, \(pages) narrated page plans, \(acceptedTurns) synthetic turn receipts. No network, microphone or model.")
    }
}
