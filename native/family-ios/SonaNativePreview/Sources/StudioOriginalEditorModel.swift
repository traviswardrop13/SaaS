#if DEBUG || SONA_STUDIO
import Foundation
import Combine

/// Only approved programs and their fixed offline design choices are saved.
/// Verbatim adult prompts have the lifetime of one unlocked editor.
@MainActor final class StudioOriginalDocument: ObservableObject {
    struct Version: Identifiable {
        enum Source { case server, device, shelf, sample, manual }
        let activity: StudioActivity
        let source: Source
        let usage: StudioOriginalUsage?
        // This checked design never becomes part of a shared StudioActivity.
        let offlinePlan: String?
        let number: Int
        var id: String { activity.id }
    }
    @Published private(set) var versions = [Version]()
    @Published private(set) var future = [Version]()
    @Published private(set) var approved = Set<Int>()
    @Published var page = 0
    @Published var revisionIndex: Int?
    @Published var idea = ""
    @Published var kind = "game"
    @Published var sound = ""
    @Published var length = 4
    @Published var error: String?
    @Published private(set) var busy = false
    @Published private(set) var tokenForReset = UUID()
    private var flight: Task<Void,Never>?
    private var token = UUID()
    var current: StudioActivity? { versions.last?.activity }
    var pages: [StudioStep] {
        guard let item = current else { return [] }
        return item.steps + (item.fork?.alternate ?? [])
    }
    var reviewed: Bool { current != nil && !pages.isEmpty && approved.count == pages.count }
    var nextUnchecked: Int? { pages.indices.first(where: { !approved.contains($0) }) }

    func approve(_ index: Int) {
        if pages.indices.contains(index) { approved.insert(index) }
    }

    func selected(_ defaultSound:String, choices:[String]) -> String {
        if let item = current { return item.sound }
        if choices.contains(sound) { return sound }
        return choices.contains(defaultSound) ? defaultSound : (choices.count == 1 ? choices[0] : "")
    }

    func proposal(defaultSound:String, choices:[String], privateLabel:String) throws -> StudioOriginalBrief {
        guard idea.utf16.count <= 600, !StudioManuscript.mentions(privateLabel,in:idea) else { throw StudioOriginalFailure.idea }
        let base = current
        let chosen = selected(defaultSound,choices:choices)
        guard choices.contains(chosen) else { throw StudioOriginalFailure.ineligible }
        let previous = base.flatMap { StudioOriginal.manuscript($0) }
        guard base == nil || previous != nil else { throw StudioOriginalFailure.response }
        guard previous?.containsProfile(privateLabel) != true else {throw StudioOriginalFailure.idea}
        var input = StudioOriginalBrief(kind:base?.kind ?? kind, sound:chosen,
            length:base?.steps.count ?? length, idea:idea.trimmingCharacters(in:.whitespacesAndNewlines),
            previous:previous,pageIndex:revisionIndex)
        if let base { input.localSet = StudioWordRotation.index(of: base) }
        guard StudioOriginal.validate(input) else { throw StudioOriginalFailure.idea }
        return input
    }

    private func resetReview() {
        page = 0
        revisionIndex = nil
        approved = []
        error = nil
        idea = ""
    }

    func clear() {
        tokenForReset = UUID()
        stop()
        resetReview()
        kind = "game"
        length = 4
        sound = ""
        versions = []
        future = []
    }

    func open(_ item:StudioActivity, source:Version.Source = .shelf, usage:StudioOriginalUsage? = nil,
              offlinePlan: String? = nil) {
        guard item.isOriginal, item.isValid else { error = StudioOriginalFailure.response.localizedDescription; return }
        let version = Version(activity:item, source:source, usage:usage, offlinePlan:offlinePlan,
                              number:(versions.last?.number ?? 0) + 1)
        future = []
        versions = Array(versions.suffix(4)) + [version]
        resetReview()
    }

    /// Generated work must still match the adult's exact brief at delivery.
    /// An error leaves the current draft, review marks and prompt untouched.
    func accept(_ item: StudioActivity, for brief: StudioOriginalBrief, privateLabel: String,
                usage: StudioOriginalUsage? = nil, offlinePlan: String? = nil) throws {
        guard item.isOriginal, item.isValid, let manuscript = StudioOriginal.manuscript(item),
              !manuscript.containsProfile(privateLabel), manuscript != brief.previous,
              item.kind != "book" || (item.steps + (item.fork?.alternate ?? [])).allSatisfy({
                  StudioOriginal.hasReadingWord($0.word, in: $0.text)
              }),
              StudioOriginal.compile(brief, manuscript, id: item.id) == item else {
            throw StudioOriginalFailure.response
        }
        open(item, source: offlinePlan != nil ? .manual : usage == nil ? .device : .server,
             usage: usage, offlinePlan: offlinePlan)
    }

    func undo() {
        guard versions.count > 1, !busy else { return }
        future.append(versions.removeLast())
        resetReview()
    }

    func redo() {
        guard !busy, let restored = future.popLast() else { return }
        versions.append(restored)
        resetReview()
    }

    /// Show changes to the playable data, ignoring server IDs and creation costs.
    var changes: [String] {
        guard let item=current, let previous=versions.dropLast().last?.activity else { return [] }
        guard previous.kind == item.kind && previous.sound == item.sound &&
              previous.steps.count == item.steps.count else { return ["Switched from “\(previous.title)”"] }
        let old = previous.steps + (previous.fork?.alternate ?? [])
        var differences = [String]()
        if item.title != previous.title { differences.append("New title") }
        if item.fork?.left != previous.fork?.left || item.fork?.right != previous.fork?.right {
            differences.append("New story choices")
        }
        func lines(_ step:StudioStep, art:Bool)->[String] {
            (step.script ?? "").components(separatedBy:.newlines).map { $0.trimmingCharacters(in:.whitespaces) }
                .filter { !$0.isEmpty && ["scene","put","draw"].contains(String($0.prefix(while:{ !$0.isWhitespace }))) == art }
        }
        for (i,pair) in zip(old,pages).enumerated() where pair.0 != pair.1 {
            var parts = [String]()
            if pair.0.text != pair.1.text { parts.append("text") }
            if lines(pair.0,art:true) != lines(pair.1,art:true) { parts.append("art or layout") }
            if lines(pair.0,art:false) != lines(pair.1,art:false) { parts.append("rules or hints") }
            if parts.isEmpty {continue}
            var label = "Round \(i+1)"
            if let branch=item.fork {
                label = i<2 ? "Page \(i+1)" : i<item.steps.count ? "\(branch.left) · Page \(i+1)" : "\(branch.right) · Page \(i-item.steps.count+3)"
            }
            differences.append(label + " · " + parts.joined(separator:", "))
        }
        return differences.isEmpty ? ["The text, artwork and rules are unchanged."] : differences
    }

    func stop() {
        token = UUID()
        flight?.cancel()
        flight = nil
        busy = false
    }

    /// One operation at a time. Replacing the device user or dismissing the
    /// editor invalidates even a response from a transport ignoring cancellation.
    func run(_ body: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        let id = UUID()
        token = id
        busy = true
        error = nil
        flight = Task { @MainActor [weak self] in
            guard let self, self.token == id else { return }
            defer {
                if self.token == id {
                    self.busy = false
                    self.flight = nil
                }
            }
            do {
                try Task.checkCancellation()
                try await body()
            } catch {
                if !Task.isCancelled && self.token == id {
                    self.error = error.localizedDescription
                }
            }
        }
    }

    #if DEBUG && !SONA_STUDIO_SALES
    struct Sample: Codable {
        var brief: StudioOriginalBrief
        var manuscript: StudioManuscript
    }

    static func samples() -> [Sample] {
        let url = Bundle.main.url(forResource:"StudioOriginals",withExtension:"json",subdirectory:"Content")
            ?? Bundle.main.url(forResource:"StudioOriginals",withExtension:"json")
        guard let url, let data = try? Data(contentsOf:url),
              let list = try? JSONDecoder().decode([Sample].self, from:data) else { return [] }
        return list
    }
    #endif
}

extension StudioOriginalDocument {
    /// Begin an independent project. An assignment is borrowed: never open its
    /// manuscript, include it in undo history or attach it to a writer request.
    @discardableResult
    func personalize(_ item: StudioActivity, shared: [StudioActivity], focus: StudioFocus,
                     choices: [String], today: String, canCreate: Bool) -> Bool {
        guard canCreate, !busy, shared.contains(item), choices.contains(item.sound),
              focus.covers(today), focus.shows(item),
              focus.allowsCreation(kind: item.kind, sound: item.sound), item.isValid else { return false }

        let outline: String
        if item.kind == "book" {
            let pages = item.steps + (item.fork?.alternate ?? [])
            let short = pages.allSatisfy { $0.text.split(whereSeparator: { $0.isWhitespace }).count <= 10 }
            let pace = short ? "Use very short sentences." : "Give each page a small story beat."
            let paths = item.fork == nil
                ? "Add a choice that gives the same adventure two new endings."
                : "Let the reader choose after page two. Give each path a different ending."
            outline = "Write a new picture book. " + pace + " " + paths
        } else {
            let moves = zip(item.steps, item.route).map { step, engine in
                Self.roundHint(step, engine: engine)
            }
            let plan = Set(moves).count == 1 ? "Use \(moves[0]) in every round." :
                moves.enumerated().map { "Round \($0.offset + 1) uses \($0.element)." }.joined(separator: " ")
            outline = "Make a new game. " + plan
        }
        clear()
        kind = item.kind
        sound = item.sound
        length = item.steps.count
        idea = outline + " Invent a new world and a surprise for the hero."
        return true
    }

    /// Only fixed mechanics can cross the boundary. Even actor names, action
    /// targets and hints in an otherwise valid script are untrusted strings.
    private static func roundHint(_ step: StudioStep, engine: String) -> String {
        if let script = step.script {
            var moves: [String] = []
            for line in script.split(whereSeparator: { $0.isNewline }) {
                let words = line.split(maxSplits: 2, whereSeparator: { $0.isWhitespace })
                guard words.count == 3, words[0] == "on" else { continue }
                let action: String
                switch words[1] {
                case "tap": action = "taps"
                case "drop": action = "dragging"
                case "swipe": action = "swipes"
                default: continue
                }
                if !moves.contains(action) { moves.append(action) }
            }
            return moves.joined(separator: " and ")
        }
        switch engine {
        case "find", "dig": return "finding hidden objects"
        case "sequence", "band": return "repeating a pattern"
        case "match": return "matching pairs"
        case "build", "crane", "circuits": return "fitting pieces together"
        case "color": return "coloring"
        case "race", "skate", "sail": return "steering past obstacles"
        case "putt", "hoops", "volley", "bowling": return "aiming at a target"
        case "cook", "bake": return "mixing ingredients"
        case "farm", "pet": return "taking care of something"
        case "fish": return "catching moving objects"
        default: return "following a trail"
        }
    }
}
#endif
