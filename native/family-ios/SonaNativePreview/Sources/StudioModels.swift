#if DEBUG || SONA_STUDIO
import Foundation
import JavaScriptCore

struct StudioInterest: Codable, Equatable {
    let tag: String
    let aliases: [String]
    let buddy, world, item: String
}

struct StudioWord: Codable, Equatable {
    let word, emoji: String
}

struct StudioStory: Codable, Equatable {
    let title: String
    let lines: [[String]]
    var branch: [String]? = nil
}

struct StudioCatalog: Codable, Equatable {
    var stories: [String: StudioStory]? = nil
    var moreStories: [String:StudioStory]? = nil
    let interests: [StudioInterest]
    let words: [String: [StudioWord]]

    static let shared: StudioCatalog = {
        guard let file = studioResource("StudioCatalog", "json"),
              let data = try? Data(contentsOf: file),
              let catalog = try? JSONDecoder().decode(StudioCatalog.self, from: data)
        else { return StudioCatalog(interests: [], words: [:]) }
        return catalog
    }()
}

// The server and the device agree on a small, non-executable set of game
// primitives. Nothing in a downloaded world can specify code or a resource URL.
struct StudioDesign: Codable, Equatable {
    var vehicle = "rocket"
    var palette = "sunset"
    var difficulty = "regular"
    var mission = "explore"
    var hero = "auto"

    static let modes = ["world", "color", "trail", "race", "build"]
    private static let paintSets: [String: [String]] = [
        "sunset": ["FF7354", "2BBAC3", "FFAD4B", "A775EB", "9CE8F4", "FFDD62", "34466C", "FFF8E6"],
        "lagoon": ["2EABEE", "2BD4BB", "506DE4", "FF8860", "98F1F1", "FFDA4F", "253C74", "F4FFFA"],
        "berry": ["F05892", "9273ED", "54CEE0", "FF9873", "F5BBE9", "FFDF74", "4D356F", "FFF6FA"],
        "mint": ["2EC49B", "54ABEE", "FA8456", "9AC846", "B9F5C9", "FFDC59", "225167", "F9FFF3"],
    ]
    var colors: [String] { Self.paintSets[palette] ?? Self.paintSets["sunset"]! }
    static func accepts(_ design: StudioDesign?, play: String, kind: String) -> Bool {
        if ["find", "sequence", "match"].contains(play) { return design == nil }
        guard kind == "game", modes.contains(play), let design else { return false }
        return ["rocket", "rover", "sub", "train", "plane", "boat"].contains(design.vehicle)
            && paintSets[design.palette] != nil
            && ["easy", "regular", "tricky"].contains(design.difficulty)
            && ["explore", "rescue", "deliver"].contains(design.mission)
            && (design.hero == "auto" || StudioCatalog.shared.interests.contains { $0.buddy == design.hero })
    }

    static let pictures: [String:String] = [
        "space": "rocket", "lightning": "rocket", "robots": "robot", "science": "robot",
        "dinosaurs": "dino", "dragons": "dino", "puppies": "puppy", "cats": "cat",
        "lions": "cat", "forest": "flower", "gardens": "flower", "butterflies": "butterfly",
        "rainbows": "flower", "bees": "flower", "ocean": "fish", "beach": "fish",
        "fish": "fish", "mermaids": "fish", "dolphins": "fish", "sharks": "fish",
        "whales": "fish", "pirates": "boat", "boats": "boat", "trains": "train",
        "airplanes": "plane", "cars": "rover", "trucks": "rover", "construction": "rover",
        "princesses": "castle", "castles": "castle", "fairies": "castle", "unicorns": "unicorn",
        "magic": "castle", "music": "guitar", "guitars": "guitar", "pizza": "pizza",
        "soccer": "soccer", "sports": "soccer", "bugs": "butterfly", "horses": "unicorn",
    ]
}

/// A blueprint can describe a level. It cannot name a Swift type, file, script,
/// URL, voice target or award. Only installed, tested rules run on this device.
enum StudioEngine {
    static let garden = ["cook","farm","pet","fish","bake"]
    static let sports = ["volley","bowling","putt","skate","hoops"]
    static let quest = ["crane","dig","circuits","band","sail"]
    static let classic = ["build","color","trail","race","match","sequence","find"]
    static let all = garden + sports + quest + classic
    static let names = ["cook":"Chef’s kitchen","farm":"Garden grower","pet":"Pet care",
        "fish":"Fishing pond","bake":"Bakery","volley":"Volley","bowling":"Bowling",
        "putt":"Mini golf","skate":"Skate park","hoops":"Hoops","crane":"Crane yard",
        "dig":"Fossil dig","circuits":"Circuit lab","band":"Band practice","sail":"Sailing",
        "build":"Workshop","color":"Paint","trail":"Trail","race":"Race","match":"Pairs",
        "sequence":"Pattern","find":"Find"]
    static let icons = ["cook":"flame.fill","farm":"leaf.fill","pet":"pawprint.fill",
        "fish":"drop.fill","bake":"star.circle.fill","volley":"circle.grid.cross.fill","bowling":"circle.grid.3x3.fill",
        "putt":"flag.fill","skate":"bolt.fill","hoops":"circle.grid.cross.fill","crane":"building.2.fill",
        "dig":"magnifyingglass","circuits":"bolt.circle.fill","band":"music.note","sail":"wind",
        "build":"hammer.fill","color":"paintpalette.fill","trail":"map.fill","race":"flag.fill",
        "match":"square.on.square.fill","sequence":"waveform","find":"magnifyingglass"]
}

struct StudioScene: Codable, Equatable {
    var motif: String
    var weather: String
    var pose: String
    var layout: Int
    var key: Int
    static let motifs = ["rocket","rover","sub","train","plane","boat","dino","cat","castle","flower","fish","robot","puppy","soccer","unicorn","butterfly","pizza","guitar"]
    var isValid: Bool {
        Self.motifs.contains(motif) && ["clear","rain","snow","stars","sunset","mist"].contains(weather)
            && ["rest","cheer","sit","peek","run"].contains(pose)
            && (0...3).contains(layout) && (1...999999).contains(key)
    }
}

struct StudioLevel: Codable, Equatable {
    var engine: String
    var goal: Int
    var variant: Int
    var seed: Int
    var obstacle: String
    var reward: String
    var scene: StudioScene
    var isValid: Bool {
        StudioEngine.all.contains(engine) && (2...5).contains(goal) && (0...2).contains(variant)
            && (1...999999).contains(seed) && ["none","wind","fog","rocks","current"].contains(obstacle)
            && ["gem","egg","badge","seed","star","shell"].contains(reward) && scene.isValid
    }
}

struct StudioFork: Codable, Equatable {
    let left, right: String
    let alternate: [StudioStep]
}

struct StudioRules: Codable, Equatable {
    var goal: Int?
    var reward: String?
    var obstacle: String?
    static let rewards = ["gem","egg","badge","seed","star","shell"]
    static let obstacles = ["none","wind","fog","rocks","current"]
    var empty: Bool { goal == nil && reward == nil && obstacle == nil }
    var isValid: Bool {
        !empty && (goal.map { (2...5).contains($0) } ?? true)
            && (reward.map(Self.rewards.contains) ?? true)
            && (obstacle.map(Self.obstacles.contains) ?? true)
    }
    func tune(_ level: inout StudioLevel, easy: Bool) {
        level.goal = min(easy ? 3 : 5, goal ?? level.goal)
        level.reward = reward ?? level.reward
        level.obstacle = easy ? "none" : obstacle ?? level.obstacle
    }
}

struct StudioBrief: Codable, Equatable {
    var kind: String
    var sound: String
    var interests: [String]
    var tone: String
    var length: Int
    var play: String
    var revision: Int
    var design: StudioDesign? = nil
    var engines: [String]? = nil
    var rules: StudioRules? = nil
    func matchesRoute(_ item:StudioActivity) -> Bool {
        guard item.route.starts(with:engines ?? []) else { return false }
        guard rules != nil || engines != nil else { return true }
        guard hasValidDesign, let levels = item.levels, levels.count == length else { return false }
        return levels.allSatisfy { level in
            var copy = level
            (rules ?? StudioRules()).tune(&copy,easy:design?.difficulty == "easy")
            return copy == level
        }
    }
    var hasValidDesign: Bool {
        guard StudioDesign.accepts(design, play: play, kind: kind) else { return false }
        if let rules, play != "world" || kind != "game" || !rules.isValid { return false }
        guard let engines else { return true }
        return play == "world" && kind == "game" && !engines.isEmpty && engines.count <= length
            && engines.allSatisfy(StudioEngine.all.contains)
    }
}

struct StudioStep: Codable, Equatable {
    let text, word, emoji, item, world: String
    var scene: StudioScene? = nil
    var script: String? = nil
}

struct StudioActivity: Codable, Equatable, Identifiable {
    let id, kind, title, sound, buddy, world, play: String
    let interests: [String]
    let steps: [StudioStep]
    var design: StudioDesign? = nil
    var levels: [StudioLevel]? = nil
    var fork: StudioFork? = nil

    var isOriginal: Bool {
        play == "script" || steps.contains { $0.script != nil } || (fork?.alternate.contains { $0.script != nil } ?? false)
    }

    func reading(alternate: Bool) -> StudioActivity {
        guard let fork else { return self }
        let chosen = alternate ? Array(steps.prefix(2)) + fork.alternate : steps
        return StudioActivity(id: id, kind: kind, title: title, sound: sound, buddy: buddy, world: world,
                              play: play, interests: interests, steps: chosen, design: design, levels: levels)
    }

    var worldDesign: StudioDesign { design ?? StudioDesign() }

    // Decals are catalog choices. The local artwork only stores a slot number.
    var decals: [String] {
        var seen = Set<String>()
        return interests.compactMap { tag in StudioCatalog.shared.interests.first { $0.tag == tag }?.item }
            .filter { seen.insert($0).inserted }
    }

    // Reconstruct the itinerary from a known mode, never from remote actions.
    var route: [String] {
        if let levels, levels.count == steps.count { return levels.map(\.engine) }
        guard play == "world" else { return Array(repeating: play, count: steps.count) }
        return steps.count == 4 ? ["build", "color", "trail", "race"]
            : ["build", "color", "match", "trail", "sequence", "race"]
    }

    func picture(at index: Int) -> String {
        let vehicle = worldDesign.vehicle
        let slot: Int
        var first = [String]()
        if play == "world", route.indices.contains(index), route[index] == "color" {
            first = [vehicle]
            slot = route.prefix(index).filter { $0 == "color" }.count
        } else if play == "color" {
            slot = index
        } else { return vehicle }
        var used = Set<String>()
        let motifs = interests.compactMap { StudioDesign.pictures[$0] }
        let pictures = (first + motifs + [vehicle, "dino", "robot", "castle", "fish", "cat", "flower"])
            .filter { used.insert($0).inserted }
        return pictures.indices.contains(slot) ? pictures[slot] : vehicle
    }

    // Treat decoded files just like network results. Nothing from an activity
    // can be used as a URL, an arbitrary practice cue or a resource path.
    var isValid: Bool {
        if isOriginal { return StudioOriginal.read(self) }
        let catalog = StudioCatalog.shared
        let themes = catalog.interests
        func caption(_ line: String, limit: Int) -> Bool {
            line.trimmingCharacters(in: .whitespacesAndNewlines) == line &&
            line.contains(where: \.isLetter) &&
            line.utf16.count <= limit &&
            line.range(of: #"[^a-zA-Z '‘’“”,.!?…—–-]"#, options: .regularExpression) == nil &&
            line.range(of: #"(?i)\b(?:www|https?|pikachu|pokemon|secret|password|cured?|diagnosis|therapy|address|phone|email|treatment|grade|online|chat|internet|medication|death|dead|guns?|kill|blood|naked|violence|hate|stupid|ugly|ugliest|bad kid|bluey|disney|paw patrol|spider[ -]?man|batman|minecraft|mario|elsa|superman)\b|[a-z]\.[a-z]"#, options: .regularExpression) == nil
        }
        guard UUID(uuidString: id) != nil, ["game","book"].contains(kind),
              caption(title, limit: 52), StudioDesign.accepts(design, play: play, kind: kind),
              design == nil || buddy == (design?.hero == "auto" ? themes.first { $0.tag == interests.first }?.buddy : design?.hero),
              [4,6].contains(steps.count), Set(steps.map(\.word)).count == steps.count,
              (1...5).contains(interests.count), Set(interests).count == interests.count,
              interests.allSatisfy({ item in themes.contains(where: { $0.tag == item }) }),
              themes.contains(where: { $0.buddy == buddy }),
              themes.contains(where: { $0.world == world }),
              let bank = catalog.words[sound] else { return false }
        if let levels {
            guard kind == "game", play == "world", levels.count == steps.count,
                  levels.allSatisfy(\.isValid), zip(levels,steps).allSatisfy({ $0.scene == $1.scene }) else { return false }
        }
        if let fork {
            guard kind == "book", fork.alternate.count == steps.count - 2,
                  caption(fork.left, limit: 36), caption(fork.right, limit: 36),
                  fork.left.lowercased() != fork.right.lowercased(),
                  fork.alternate.last?.text != steps.last?.text,
                  fork.alternate.map(\.word) == Array(steps.dropFirst(2)).map(\.word) else { return false }
        }
        return (steps + (fork?.alternate ?? [])).allSatisfy { step in
            (step.scene?.isValid ?? true) && caption(step.text, limit: 150) &&
            bank.contains(StudioWord(word: step.word, emoji: step.emoji)) &&
            step.text.lowercased().split(whereSeparator: { !$0.isLetter }).contains(Substring(step.word)) &&
            themes.contains(where: { $0.item == step.item }) &&
            themes.contains(where: { $0.world == step.world })
        }
    }
}

private func studioResource(_ name: String, _ ext: String) -> URL? {
    Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Content") ??
    Bundle.main.url(forResource: name, withExtension: ext)
}

// Both adults use the same small deterministic vocabulary matcher. This is a
// bundled, read-only script. No web view, network, bridge, or evaluated input.
// User strings are only arguments. Each call gets an isolated short-lived VM.
enum StudioParser {
    private static let script: String? = studioResource("StudioBrief", "txt").flatMap {
        try? String(contentsOf: $0, encoding: .utf8)
    }

    fileprivate static func object<T: Encodable>(_ value: T) -> Any? {
        guard let bytes = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONSerialization.jsonObject(with: bytes)
    }

    fileprivate static func call<T: Decodable>(_ name: String, _ arguments: [Any]) -> T? {
        guard let script, let context = JSContext() else { return nil }
        context.evaluateScript("var window = {};")
        context.evaluateScript(script)
        guard let result = context.objectForKeyedSubscript("window")?.objectForKeyedSubscript("SonaBrief")?
                .invokeMethod(name, withArguments: arguments)?.toDictionary(),
              context.exception == nil, let bytes = try? JSONSerialization.data(withJSONObject: result) else { return nil }
        return try? JSONDecoder().decode(T.self, from: bytes)
    }

    static func parse(_ message: String, previous: StudioBrief?, catalog: StudioCatalog, defaults: StudioBrief) -> StudioBrief {
        guard let bank = object(catalog), let initial = object(defaults) else { return defaults }
        return call("parse", [String(message.prefix(600)), previous.flatMap(object) ?? NSNull(), bank, initial]) ?? defaults
    }

    fileprivate static func sample(_ brief: StudioBrief) -> StudioActivity? {
        guard let input = object(brief), let bank = object(StudioCatalog.shared) else { return nil }
        return call("guided", [input, bank, UUID().uuidString.lowercased()])
    }
}

enum StudioSamples {
    static func make(_ brief: StudioBrief) -> StudioActivity {
        // A missing preview resource cannot unlock or publish anything.
        StudioParser.sample(brief) ?? StudioActivity(id: "", kind: brief.kind, title: "Preview unavailable",
            sound: brief.sound, buddy: "fox", world: "sky", play: brief.play, interests: [], steps: [])
    }
}

/// Review-only navigation. Both paths share pages one and two. No speech or
/// practice state is created by paging through a book in the adult preview.
struct ReviewStoryPage: Hashable {
    private(set) var index = 0
    private(set) var alternate = false

    enum Turn { case next, back, choose(Bool), otherEnding, restart }

    func turning(_ turn: Turn, in book: StudioActivity) -> Self {
        switch turn {
        case .next:
            guard book.steps.indices.contains(index+1), index != 1 || book.fork == nil else { return self }
            return Self(index: index+1, alternate: alternate)
        case .back:
            return Self(index: max(0, index-1), alternate: index > 2 && alternate)
        case .choose(let right):
            guard index == 1, book.fork != nil else { return self }
            return Self(index: 2, alternate: right)
        case .otherEnding:
            guard index == book.steps.count-1, book.fork != nil else { return self }
            return Self(index: 2, alternate: !alternate)
        case .restart:
            return Self()
        }
    }
}

// Only the two signed, bundled interpreters are evaluated. Generated programs
// cross the JSCore boundary as data. There are no native bindings to the web,
// sensors, files, account, payments, audio, activities or speech controller.
struct StudioOriginalBrief: Codable, Equatable {
    // Never put a profile's rotation or assignment on a service request.
    private enum CodingKeys: CodingKey { case kind, sound, length, idea, previous, pageIndex }
    var localSet = 0

    var kind: String
    var sound: String
    var length: Int
    var idea: String
    var previous: StudioManuscript? = nil
    var pageIndex: Int? = nil

    func label(_ i:Int)->String {
        if kind=="game" {return "Round \(i+1)"}
        guard let m=previous, i>=2 else {return "Page \(i+1)"}
        return i<length ? "\(m.left) · Page \(i+1)" : "\(m.right) · Page \(i-length+3)"
    }
}
/// Only authored choices may occupy each page. Both paths use the same
/// targets. A revision reopens the exact sequence saved in the activity.
enum StudioWordRotation {
    private static let packs = Dictionary(uniqueKeysWithValues: StudioCatalog.shared.words.map { sound, words in
        (sound, makeGroups(sound: sound, words: words))
    })

    private static func makeGroups(sound: String, words: [StudioWord]) -> [[StudioWord]] {
        // The manuscript filter reserves "video". Keep the original
        // catalog intact for existing six-step and guided projects.
        var bank = words.filter { $0.word != "video" }
        guard bank.count >= 6 else { return [] }
        var result = [Array(bank.prefix(4))]
        if sound == "R", bank.count == 7 {
            // Existing extra targets from Rory and the Rainbow.
            bank += [StudioWord(word: "ribbon", emoji: "🎀"),
                     StudioWord(word: "raccoon", emoji: "🦝"),
                     StudioWord(word: "river", emoji: "🏞️")]
            result += [Array(bank[4...7]), [bank[8], bank[9], bank[2], bank[3]]]
        } else {
            result.append([bank[4], bank[5], bank[2], bank[3]])
        }

        // Keep legacy indices above. The four columns correspond to the
        // arrival, turn, help and ending in Review/imagine-book.js. Small
        // banks have a second line for a word in a different story role.
        let columns = [[0,4,8], [1,5,9], [2, bank.count >= 7 ? 6 : 4], [3, bank.count >= 8 ? 7 : 5]]
        var choices = [[StudioWord]()]
        for column in columns {
            choices = choices.flatMap { prefix in
                column.compactMap { i -> [StudioWord]? in
                    guard bank.indices.contains(i), !prefix.contains(bank[i]) else { return nil }
                    return prefix + [bank[i]]
                }
            }
        }
        result += choices.filter { !result.contains($0) }
        return result
    }

    static func groups(_ sound: String) -> [[StudioWord]] { packs[sound] ?? [] }

    static func index(of item: StudioActivity) -> Int {
        guard item.isOriginal, item.steps.count == 4 else { return 0 }
        return groups(item.sound).firstIndex { $0.map(\.word) == item.steps.map(\.word) } ?? 0
    }

    // The active profile's shelf is newest first. No extra practice history,
    // child identifier, or prompt has to be written to disk.
    static func next(sound: String, saved: [StudioActivity], assignedWords: [String], privateLabel: String = "") -> Int {
        let sets = groups(sound)
        let allowed = Set(assignedWords.map { $0.lowercased() })
        let recent = saved.filter { $0.isOriginal && $0.sound == sound }.map { Set($0.steps.map(\.word)) }
        var best = 0
        var bestRank: [Int] = []
        for (index, pack) in sets.enumerated() {
            let words = Set(pack.map(\.word))
            guard allowed.isEmpty || words.isSubset(of: allowed) else { continue }
            // A profile called Rose or River must not get stuck requesting
            // a draft that will always fail the final identity check.
            if !privateLabel.isEmpty && StudioManuscript.mentions(privateLabel, in: words.joined(separator: " ")) {
                continue
            }
            // Prefer unseen packs, then the least recently saved one.
            // Break ties by avoiding words from the newest activity first.
            let rank = [recent.firstIndex(of: words) ?? recent.count] +
                recent.map { -words.intersection($0).count }
            if bestRank.lexicographicallyPrecedes(rank) {
                best = index
                bestRank = rank
            }
        }
        // Games with no matching pack still take their spoken targets from
        // the active assignment. Books require the full stock bank.
        return best
    }

    static func catalog(sound: String, set: Int) -> StudioCatalog? {
        let base = StudioCatalog.shared
        guard set != 0 else { return base }
        let sets = groups(sound)
        guard sets.indices.contains(set) else { return nil }
        var words = base.words
        words[sound] = sets[set]
        return StudioCatalog(interests: base.interests, words: words)
    }
}

struct StudioManuscript: Codable, Equatable {
    struct Page: Codable, Equatable { var text: String; var script: String }
    var title: String
    var pages: [Page]
    var left: String
    var right: String
}
/// Apply the same local identity check before exporting, importing or
/// requesting a revision. A manuscript can contain text inside event rules.
extension StudioManuscript {
    private static func tokens(_ value:String)->Set<String> {
        let folded=value.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX"))
        return Set(folded.components(separatedBy:CharacterSet.letters.inverted).filter { $0.count>=2 })
    }

    static func mentions(_ label:String,in text:String)->Bool {
        let names=tokens(label).subtracting(["player"])
        return !names.isEmpty && !names.isDisjoint(with:tokens(text))
    }

    func containsProfile(_ label:String)->Bool {
        var captions=[title,left,right]
        for page in pages {
            captions.append(page.text)
            for action in page.script.components(separatedBy:CharacterSet(charactersIn:";\n\r>")) {
                let parts=action.split(whereSeparator:{ $0.isWhitespace })
                if parts.first=="say" { captions.append(parts.dropFirst().joined(separator:" ")) }
                if parts.first=="put",parts.count>1 { captions.append(String(parts[1])) }
                if parts.first=="var",parts.count>1 { captions.append(String(parts[1])) }
            }
        }
        return Self.mentions(label,in:captions.joined(separator:" "))
    }
}
struct StudioOriginalUsage: Codable, Equatable {
    var inputTokens: Int
    var outputTokens: Int
    var estimatedMicros: Int
}
enum StudioOriginal {
    // Match readingWord in SonaFamilyRules. A possessive or a hyphenated
    // compound may pass the manuscript parser but cannot be highlighted.
    // Apply this to newly generated work, keeping older saved books readable.
    static func hasReadingWord(_ word: String, in caption: String) -> Bool {
        caption.lowercased().split(whereSeparator: { $0.isWhitespace }).contains { part in
            let token = part.filter { ("a"..."z").contains($0) || $0 == "'" }
            return String(token).trimmingCharacters(in: CharacterSet(charactersIn: "'")) == word.lowercased()
        }
    }

    struct Request: Codable, Equatable { let system: String; let prompt: String }
    struct Event: Codable, Equatable, Hashable {
        let type: String
        let id: String
        let target: String
    }
    struct Shape: Codable, Equatable, Hashable {
        let kind: String
        let color: String
        let points: [Double]
    }
    struct Actor: Codable, Equatable, Identifiable {
        let id: String
        let icon: String
        let x: Double
        let y: Double
        let size: Double
        let visible: Bool
        let fx: String
        var art: [Shape]? = nil
    }
    // Transient direction for one accepted move. The VM already committed the
    // result before sending it to us. Playback never feeds a position back.
    struct Motion: Codable, Equatable {
        let id, kind: String
        let fromX, fromY, power, ms: Int
    }
    struct Music: Codable, Equatable {
        let kind: String
        let notes: [Int]
        let ms: Int
    }
    struct State: Codable, Equatable {
        let sky: String
        let ground: String
        let actors: [Actor]
        let score: Int
        let won: Bool
        let message: String
        let memory: [String:Int]
        var motion: [Motion]? = nil
        var music: Music? = nil

        var settled: Self {
            var saved = self
            saved.motion = nil
            saved.music = nil
            return saved
        }
    }
    private struct EventList: Decodable { let events:[Event] }
    private static let scripts:[String] = ["StudioScript","StudioOriginal"].compactMap { name in
        guard let file=studioResource(name,"txt") else {return nil}
        return try? String(contentsOf:file,encoding:.utf8)
    }
    // One private JS runtime per calling thread. Calls pass no global state,
    // including on actor hops, so the parser is safe to reuse across drafts.
    private final class Runtime {
        let context: JSContext
        let library: JSValue
        let vm: JSValue
        let bank: JSValue
        init?() {
            guard scripts.count == 2, let context=JSContext() else {return nil}
            context.evaluateScript("var window={};")
            for code in scripts {
                context.evaluateScript(code)
                guard context.exception == nil else {return nil}
            }
            guard let w=context.objectForKeyedSubscript("window"),
                  let library=w.objectForKeyedSubscript("SonaOriginal"), !library.isUndefined,
                  let vm=w.objectForKeyedSubscript("SonaScript"), !vm.isUndefined,
                  let bank=JSValue(object:StudioParser.object(StudioCatalog.shared),in:context) else {return nil}
            self.context=context;self.library=library;self.vm=vm;self.bank=bank
        }
        static var current:Runtime? {
            let key="sona.original.runtime.v1"
            let cache=Thread.current.threadDictionary
            if let old=cache[key] as? Runtime {return old}
            guard let runtime=Runtime() else {return nil}
            cache[key]=runtime
            return runtime
        }
        func catalog(_ sound: String, _ set: Int) -> JSValue? {
            if set == 0 { return bank }
            guard let value = StudioWordRotation.catalog(sound: sound, set: set),
                  let object = StudioParser.object(value) else { return nil }
            return JSValue(object: object, in: context)
        }
        func invoke(_ method:String,_ arguments:[Any],board:Bool=false)->JSValue? {
            context.exception=nil
            let result=(board ? vm : library).invokeMethod(method,withArguments:arguments)
            if context.exception != nil { context.exception=nil; return nil }
            guard let result,!result.isNull,!result.isUndefined else {return nil}
            return result
        }
        func call<T:Decodable>(_ method:String,_ arguments:[Any],board:Bool=false)->T? {
            guard let val=invoke(method,arguments,board:board)?.toDictionary(),
                JSONSerialization.isValidJSONObject(val),
                let data=try? JSONSerialization.data(withJSONObject:val) else {return nil}
            return try? JSONDecoder().decode(T.self,from:data)
        }
    }
    static func words(_ brief:StudioOriginalBrief)->[String] {
        guard let b=StudioParser.object(brief),let r=Runtime.current,
              let bank=r.catalog(brief.sound, brief.localSet) else {return []}
        return r.invoke("words",[b,bank])?.toArray() as? [String] ?? []
    }
    static func request(_ brief:StudioOriginalBrief)->Request? {
        guard let b=StudioParser.object(brief),let r=Runtime.current,
              let bank=r.catalog(brief.sound, brief.localSet) else {return nil}
        return r.call("request",[b,bank])
    }
    static func validate(_ brief:StudioOriginalBrief)->Bool {
        guard let b=StudioParser.object(brief),let r=Runtime.current,
              let bank=r.catalog(brief.sound, brief.localSet) else {return false}
        return r.invoke("validate",[b,bank])?.toBool() == true
    }
    static func read(_ activity:StudioActivity)->Bool {
        guard let obj=StudioParser.object(activity),let r=Runtime.current,
              let bank=r.catalog(activity.sound, StudioWordRotation.index(of: activity)) else {return false}
        return r.invoke("read",[obj,bank])?.toBool() == true
    }
    static func manuscript(_ activity:StudioActivity)->StudioManuscript? {
        guard activity.isOriginal,read(activity),let obj=StudioParser.object(activity),let r=Runtime.current else {return nil}
        return r.call("manuscript",[obj])
    }
    static func replacing(_ page:StudioManuscript.Page,in brief:StudioOriginalBrief)->StudioManuscript? {
        guard let b=StudioParser.object(brief),let p=StudioParser.object(page),let r=Runtime.current,
              let bank=r.catalog(brief.sound, brief.localSet) else {return nil}
        return r.call("replacePage",[b,p,bank])
    }
    static func compile(_ brief:StudioOriginalBrief,_ manuscript:StudioManuscript,id:String=UUID().uuidString.lowercased())->StudioActivity? {
        guard let b=StudioParser.object(brief),let m=StudioParser.object(manuscript),let r=Runtime.current,
              let bank=r.catalog(brief.sound, brief.localSet) else {return nil}
        return r.call("compile",[b,m,bank,id])
    }
    static func isSolvable(_ source: String) -> Bool {
        Runtime.current?.invoke("playability", [source], board:true)?
            .objectForKeyedSubscript("status")?.toString() == "clear"
    }
    static func scriptError(_ source:String,book:Bool)->String? {
        guard let error=Runtime.current?.invoke("inspect",[source,book],board:true)?.objectForKeyedSubscript("error")?.toString(), !error.isEmpty else { return nil }
        return error
    }
    static func start(_ source:String,book:Bool)->State? {
        Runtime.current?.call("start",[source,book],board:true)
    }
    static func act(_ source:String,state:State,event:Event)->State? {
        guard let s=StudioParser.object(state),let e=StudioParser.object(event) else {return nil}
        return Runtime.current?.call("act",[source,s,e],board:true)
    }
    static func hint(_ source:String,state:State)->Event? {
        guard let s=StudioParser.object(state) else {return nil}
        return Runtime.current?.call("hint",[source,s],board:true)
    }
    static func events(_ source:String,state:State)->[Event] {
        guard let s=StudioParser.object(state) else {return []}
        let list:EventList?=Runtime.current?.call("events",[source,s],board:true)
        return list?.events ?? []
    }
}

#endif
