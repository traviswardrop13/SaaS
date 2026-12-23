import Foundation
import Combine

enum ReviewFlag: String, Codable, CaseIterable, Identifiable {
    case words, direction, art, controls, choice, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .words: return "Wording"
        case .direction: return "Instructions"
        case .art: return "Artwork"
        case .controls: return "Controls"
        case .choice: return "Choices"
        case .other: return "Other"
        }
    }
}

enum ReviewVerdict: String, Codable {
    case open, revisit, reviewed
}

/// The offline trial has 50 paired examples. Each version keeps its own
/// evidence and structured notes. Only the reviewer can set a review mark.
@MainActor final class ReviewStore: ObservableObject {
    private struct Note: Codable, Equatable {
        var seen = Set<Int>()
        var completed = Set<Int>()
        var flags = [Int: Set<ReviewFlag>]()
        var reviewed = false

        var verdict: ReviewVerdict {
            if !flags.isEmpty { return .revisit }
            return reviewed ? .reviewed : .open
        }
    }

    private static let ids = (1...50).map { String(format: "%02d", $0) }
    // The longest book has two shared pages followed by two four-page paths.
    private static let pages = 0..<10
    private static let storageKey = "sona.trial.review.v1"
    private let defaults: UserDefaults
    @Published private var notes: [String: Note]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let data = defaults.data(forKey: Self.storageKey) ?? Data()
        let stored = (try? JSONDecoder().decode([String: Note].self, from: data)) ?? [:]
        notes = stored.filter { _, note in
            note.seen.allSatisfy(Self.pages.contains) && note.completed.isSubset(of: note.seen)
                && note.flags.keys.allSatisfy(Self.pages.contains)
        }
    }

    private func key(_ id: String, _ earlier: Bool) -> String {
        (earlier ? "earlier." : "newer.") + id
    }

    private func note(_ id: String, _ earlier: Bool) -> Note {
        notes[key(id, earlier)] ?? Note()
    }

    private func update(_ id: String, _ earlier: Bool, _ change: (inout Note) -> Void) {
        guard Self.ids.contains(id) else { return }
        let original = note(id, earlier)
        var next = original
        change(&next)
        if !next.flags.isEmpty { next.reviewed = false }
        guard next != original else { return }
        notes[key(id, earlier)] = next == Note() ? nil : next
        if let data = try? JSONEncoder().encode(notes) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    func verdict(_ id: String, earlier: Bool = false) -> ReviewVerdict {
        note(id, earlier).verdict
    }

    func count(_ verdict: ReviewVerdict, earlier: Bool = false) -> Int {
        Self.ids.filter { note($0, earlier).verdict == verdict }.count
    }

    func flags(_ id: String, earlier: Bool = false, page: Int) -> Set<ReviewFlag> {
        note(id, earlier).flags[page] ?? []
    }

    func flaggedPages(_ id: String, earlier: Bool = false) -> [Int] {
        note(id, earlier).flags.keys.sorted()
    }

    func flip(_ flag: ReviewFlag, id: String, earlier: Bool = false, page: Int) {
        guard Self.pages.contains(page) else { return }
        update(id, earlier) { item in
            var issues = item.flags[page] ?? []
            if !issues.insert(flag).inserted { issues.remove(flag) }
            item.flags[page] = issues.isEmpty ? nil : issues
        }
    }

    func mark(_ id: String, earlier: Bool = false, reviewed: Bool) {
        update(id, earlier) { $0.reviewed = reviewed }
    }

    func visit(_ id: String, earlier: Bool = false, page: Int) {
        guard Self.pages.contains(page) else { return }
        update(id, earlier) { $0.seen.insert(page) }
    }

    func complete(_ id: String, earlier: Bool = false, page: Int) {
        guard Self.pages.contains(page) else { return }
        update(id, earlier) {
            $0.seen.insert(page)
            $0.completed.insert(page)
        }
    }

    func seen(_ id: String, earlier: Bool = false) -> Set<Int> {
        note(id, earlier).seen
    }

    func completed(_ id: String, earlier: Bool = false) -> Set<Int> {
        note(id, earlier).completed
    }

    // Build the report from known IDs and fixed labels only. No local keys,
    // prompts, titles, personal details or editable strings enter this file.
    private func report(earlier: Bool) -> [String: Any] {
        let counts = ["open": count(.open, earlier: earlier),
                      "revisit": count(.revisit, earlier: earlier),
                      "reviewed": count(.reviewed, earlier: earlier)]
        let projects: [[String: Any]] = Self.ids.compactMap { id in
            let item = note(id, earlier)
            guard item != Note() else { return nil }
            let flags: [[String: Any]] = item.flags.keys.sorted().map { page in
                let issues = item.flags[page, default: []].map(\.rawValue).sorted()
                return ["page": page + 1, "issues": issues]
            }
            return ["id": id, "verdict": item.verdict.rawValue, "flags": flags,
                    "seen": item.seen.sorted().map { $0 + 1 },
                    "completed": item.completed.sorted().map { $0 + 1 }]
        }
        return ["counts": counts, "projects": projects]
    }

    func export() -> Data {
        let titles = Dictionary(uniqueKeysWithValues: ReviewFlag.allCases.map { ($0.rawValue, $0.title) })
        let report: [String: Any] = [
            "schemaVersion": 1, "flagTitles": titles,
            "pageNumbers": "Start at 1. Books list shared pages, then the left path, then the right path.",
            "newer": self.report(earlier: false), "earlier": self.report(earlier: true)
        ]
        return (try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }
}
