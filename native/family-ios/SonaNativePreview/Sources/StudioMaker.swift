#if DEBUG || SONA_STUDIO
import Foundation

/// Overrides belong to a single draft. They win over natural-language choices
/// only for the fields the adult actually touched. Never store the message.
struct StudioMaker: Equatable {
    static let modes = ["world", "color", "build", "trail", "race", "book", "find", "match", "sequence"]
    static let vehicles = ["rocket", "rover", "sub", "boat", "plane", "train"]
    static let palettes = ["sunset", "lagoon", "berry", "mint"]
    static let heroes = ["auto"] + Set(StudioCatalog.shared.interests.map(\.buddy)).sorted()
    var mode: String?
    var sound: String?
    var length: Int?
    var tone: String?
    var vehicle: String?
    var palette: String?
    var difficulty: String?
    var mission: String?
    var hero: String?
    var removed = Set<String>()
    var suggested: [String] = []
    var engines: [String]?
    var rules: StudioRules?

    static func name(_ value: String) -> String {
        switch value {
        case "world": return "Adventure world"
        case "color": return "Coloring book"
        case "build": return "Workshop"
        case "trail": return "Trace a trail"
        case "race": return "Race"
        case "book": return "Storybook"
        case "find": return "Treasure hunt"
        case "match": return "Matching pairs"
        case "sequence": return "Repeat a pattern"
        case "auto": return "Auto"
        case "sub": return "Submarine"
        case "dino": return "Dinosaur"
        case "deliver": return "Delivery"
        case "explore": return "Exploration"
        case "adventure": return "Bold"
        default: return value.capitalized
        }
    }

    static func hasDesign(_ mode: String) -> Bool {
        StudioDesign.modes.contains(mode)
    }

    static func seed(_ source: StudioActivity, sound: String) -> StudioBrief {
        StudioBrief(kind: source.kind, sound: sound, interests: source.interests, tone: "adventure",
                    length: source.steps.count, play: source.play, revision: 0, design: source.design, engines: source.levels?.map(\.engine))
    }

    func applying(to parsed: StudioBrief) -> StudioBrief {
        var brief = parsed
        let choice = mode ?? (brief.kind == "book" ? "book" : brief.play)
        brief.kind = choice == "book" ? "book" : "game"
        brief.play = choice == "book" ? "find" : choice
        brief.length = length ?? brief.length
        let stages = Array((engines ?? brief.engines ?? []).prefix(brief.length))
        brief.engines = choice == "world" && !stages.isEmpty ? stages : nil
        let preferences = rules ?? brief.rules ?? StudioRules()
        brief.rules = choice == "world" && !preferences.empty ? preferences : nil
        brief.tone = tone ?? brief.tone
        brief.sound = sound ?? brief.sound
        for idea in suggested where !brief.interests.contains(idea) && brief.interests.count < 5 {
            brief.interests.append(idea)
        }
        brief.interests.removeAll { removed.contains($0) }
        if Self.hasDesign(choice) {
            var d = brief.design ?? StudioDesign()
            d.hero = hero ?? d.hero
            d.vehicle = vehicle ?? d.vehicle
            d.palette = palette ?? d.palette
            d.difficulty = difficulty ?? d.difficulty
            d.mission = mission ?? d.mission
            brief.design = d
        } else {
            brief.design = nil
        }
        return brief
    }
}
#endif
