/// Exercise the former Home examples as typed requests. These are test inputs only.
extension StudioCatalogIdeas {
    struct Starter {
        let title: String
        let prompt: String
    }

    static func starters(kind: String, sound: String) -> [String] {
        suggestions(kind: kind, sound: sound).map(\.prompt)
    }

    static func suggestions(kind: String, sound: String) -> [Starter] {
        guard StudioCatalog.shared.words[sound]?.isEmpty == false else { return [] }
        switch kind {
        case "game":
            return [
                .init(title: "Build a dinosaur race for \(sound)", prompt: "Build a dinosaur race for \(sound). Swipe to the finish!"),
                .init(title: "Make a space game for \(sound)", prompt: "Make a space game for \(sound). Tap and drag with a robot."),
                .init(title: "Build a whale game for \(sound)", prompt: "Build a game for \(sound). Tap to help a whale in the ocean."),
                .init(title: "Make a dragon game for \(sound)", prompt: "Build a castle game for \(sound). Drag a purple dragon.")
            ]
        case "book":
            return [
                .init(title: "Write a puppy story for \(sound)", prompt: "Write a book for \(sound) about a puppy solving a forest mystery."),
                .init(title: "Write a unicorn book for \(sound)", prompt: "Write a book for \(sound) about a unicorn party at a castle."),
                .init(title: "Write a turtle story for \(sound)", prompt: "Write a book for \(sound) about a turtle rescue under the sea."),
                .init(title: "Make a robot book for \(sound)", prompt: "Write a book for \(sound) about a robot racing through space.")
            ]
        default:
            return []
        }
    }
}
