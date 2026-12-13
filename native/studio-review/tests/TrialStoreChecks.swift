import Foundation

// Exercise the persistence boundary without touching a real reviewer's defaults.
private final class TestDefaults: UserDefaults {
    var values: [String: Data] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value as? Data }
    override func data(forKey key: String) -> Data? { values[key] }
}

@main enum TrialStoreChecks {
    @MainActor static func main() throws {
        let defaults = TestDefaults()
        let store = ReviewStore(defaults: defaults)
        precondition(store.count(.open) == 50 && store.count(.open, earlier: true) == 50)
        store.visit("32", page: 9)
        store.visit("32", page: 9)
        store.visit("32", page: 2)
        store.visit("32", earlier: true, page: 2)
        store.complete("21", page: 3)
        store.complete("21", page: 3)
        precondition(store.seen("32") == [2, 9] && store.completed("32").isEmpty)
        precondition(store.seen("32", earlier: true) == [2])
        precondition(store.seen("21") == [3] && store.completed("21") == [3])
        precondition(store.seen("21", earlier: true).isEmpty)
        precondition(store.verdict("21") == .open)

        store.mark("32", reviewed: true)
        store.mark("32", earlier: true, reviewed: true)
        precondition(store.verdict("32") == .reviewed)
        store.flip(.art, id: "32", page: 9)
        store.flip(.choice, id: "32", page: 2)
        store.flip(.words, id: "32", page: 2)
        store.mark("32", reviewed: true)
        precondition(store.verdict("32") == .revisit && store.flaggedPages("32") == [2, 9])
        precondition(store.verdict("32", earlier: true) == .reviewed)
        precondition(store.flags("32", earlier: true, page: 2).isEmpty)
        precondition(store.flags("32", page: 2) == [.choice, .words])
        precondition(store.count(.revisit) == 1 && store.count(.open) == 49)
        precondition(store.count(.reviewed, earlier: true) == 1)

        let copy = ReviewStore(defaults: defaults)
        precondition(copy.flaggedPages("32") == [2, 9] && copy.completed("21") == [3])
        precondition(copy.verdict("32", earlier: true) == .reviewed)
        let report = copy.export()
        precondition(report == store.export())
        let root = try JSONSerialization.jsonObject(with: report) as! [String: Any]
        precondition(Set(root.keys) == ["newer", "earlier", "flagTitles", "schemaVersion", "pageNumbers"])
        let titles = root["flagTitles"] as! [String: String]
        for flag in ReviewFlag.allCases { precondition(titles[flag.rawValue] == flag.title) }
        let newer = root["newer"] as! [String: Any]
        let counts = newer["counts"] as! [String: Int]
        precondition(counts == ["open": 49, "reviewed": 0, "revisit": 1])
        let rows = newer["projects"] as! [[String: Any]]
        precondition(rows.count == 2)
        precondition(rows[0]["completed"] as! [Int] == [4])
        precondition(rows[1]["id"] as! String == "32" && rows[1]["seen"] as! [Int] == [3, 10])
        let flags = rows[1]["flags"] as! [[String: Any]]
        precondition(flags.map { $0["page"] as! Int } == [3, 10])
        precondition(flags[0]["issues"] as! [String] == ["choice", "words"])
        precondition(Set(rows[1].keys) == ["id", "verdict", "seen", "completed", "flags"])

        copy.flip(.choice, id: "32", page: 2)
        precondition(copy.flags("32", page: 2) == [.words])
        copy.flip(.words, id: "32", page: 2)
        precondition(copy.flaggedPages("32") == [9] && copy.verdict("32") == .revisit)
        copy.flip(.art, id: "32", page: 9)
        precondition(copy.verdict("32") == .open && copy.flaggedPages("32").isEmpty)
        copy.mark("32", earlier: true, reviewed: false)
        precondition(ReviewStore(defaults: defaults).count(.open, earlier: true) == 50)
        let before = copy.export()
        copy.visit("untrusted text", page: 1)
        copy.mark("51", reviewed: true)
        copy.flip(.other, id: "00", page: 0)
        copy.complete("32", page: -1)
        copy.visit("32", page: .max)
        precondition(copy.export() == before)
        precondition(!defaults.values.isEmpty)
        for key in defaults.values.keys { defaults.values[key] = Data("broken".utf8) }
        precondition(ReviewStore(defaults: defaults).count(.open) == 50)
        print("PASS review persistence, separate versions, page evidence, flag transitions and JSON export")
    }
}
