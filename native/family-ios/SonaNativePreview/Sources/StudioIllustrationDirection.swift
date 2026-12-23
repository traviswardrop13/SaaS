#if DEBUG || SONA_STUDIO
import Foundation
import CoreGraphics

/// Turn the short, approved scene description into a cast. Treat every word
/// as a catalog key, never as an image path or an instruction to execute.
struct StudioIllustrationDirection {
    typealias Art = StudioIllustrationAssets

    let book: Bool
    let topic: String
    let prop: String
    let detail: String?
    let floating: Bool
    let airborne: Bool
    let motion: Motion
    let world: String
    let weather: String
    let pose: String
    let arrangement: Arrangement
    enum Motion { case still, music, surprise, flight }
    enum Arrangement { case separate, seated, moonInRing, onTop, shower, aboard }

    init(activity: StudioActivity, index: Int, scene: StudioScene) {
        let step = activity.steps[index]
        let isBook = activity.kind == "book"
        book = isBook
        let theme = StudioCatalog.shared.interests.first { $0.item == step.item }?.tag ?? ""
        topic = theme
        let target = step.word
        let motif = scene.motif
        let line = step.text.lowercased()
        let nouns = line.split(whereSeparator: { !$0.isLetter }).map(String.init)
        let cues = Set(nouns)
        // Body parts and numbers fit in thought bubbles. A toy or character
        // in a story can stand on the ground alongside its friend.
        floating = !isBook || ["foot", "nose", "toe", "thumb", "tooth", "think", "zip", "zigzag",
                                "zero", "three", "nine", "ten", "thirty"].contains(target)
        airborne = ["rain", "sun", "moon", "jet", "bee", "kite", "rocket", "ring"].contains(target)
            || (isBook && (line.contains("flying " + target) || (target == "pizza" && cues.contains("flew"))))
        if !isBook { motion = .still }
        else if !cues.isDisjoint(with: ["song","sang","tune","beat","danced","band","encore","hummed"]) {
            motion = .music
        } else if !cues.isDisjoint(with: ["hiccup","hiccups","hiccuped","shook","jumped","popped","blinked","bounced"]) {
            motion = .surprise
        } else if !cues.isDisjoint(with: ["flew","whoosh","flying","soared","sailed","rolled","lifted"]) {
            motion = .flight
        } else { motion = .still }

        let subject = Self.props[theme] ?? StudioDesign.pictures[theme]
        let same = target == motif || (target == "dinosaur" && motif == "dino")
        let title = activity.title.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        let extra = (nouns + title).first { noun in
            noun != target && noun != motif && noun != activity.buddy && Self.objects.contains(noun)
        }

        // A game's setting, treasure and weather belong to its level designer.
        guard isBook else {
            world = step.world
            weather = scene.weather
            pose = scene.pose
            arrangement = .separate
            let secondary = [subject, extra].compactMap { $0 }.filter { $0 != target && $0 != motif }
            let chosen = same ? secondary.first ?? (theme == "space" ? "planet" : "treasure") : motif
            prop = chosen
            detail = secondary.first { $0 != chosen && $0 != activity.buddy }
            return
        }

        let location = Self.setting(in: activity, through: index)
        world = location
        if cues.contains("sunset") || line.contains("sky turned pink") {
            weather = "sunset"
        } else if location == "space" || !cues.isDisjoint(with: ["night", "moon", "bedtime", "moonlit"]) {
            weather = "stars"
        } else if !cues.isDisjoint(with: ["rain", "rained", "raindrops"]) && location != "sea" {
            weather = "rain"
        } else if cues.contains("sun") || cues.contains("sunny") || (scene.weather == "snow" && location != "snow")
                    || (location == "sea" && scene.weather == "rain") {
            weather = "clear"
        } else { weather = scene.weather }

        let sitting = line.contains("sat on ") && ["rock", "bed", "chair", "table"].contains(target)
        if sitting || line.contains("sat down to think") { pose = "sit" }
        else if scene.pose == "run" && cues.isDisjoint(with: ["ran","run","raced","went","carried","walked","followed"]) {
            // The authored run pose faces away. Face the reader when the hero
            // is watching, listening or reacting instead of going somewhere.
            pose = motion == .music || motion == .surprise ? "cheer" : "rest"
        } else { pose = scene.pose }
        // Favor what's happening in the sentence. A second interest can still
        // be a prop without moving the characters to a different world.
        let storyNouns = Self.storyObjects(in: line, ignoring: [target, activity.buddy])
        let titleNouns = Self.storyObjects(in: activity.title.lowercased(), ignoring: [target, activity.buddy])
        let previous = index > 0 && cues.contains("it") ? [activity.steps[index-1].word] : []
        let candidates = storyNouns + titleNouns + previous + [subject, same ? nil : motif].compactMap { $0 }
        let pictured = candidates.filter { $0 != target && $0 != activity.buddy && !(target == "dinosaur" && $0 == "dino") }
        let fallback = theme == "space" ? "planet" : "treasure"
        let primary = pictured.first ?? fallback
        if sitting {
            arrangement = .seated
        } else if target == "ring" && line.contains("around the moon") {
            arrangement = .moonInRing
        } else if (target == "leaf" && line.contains("resting on a leaf") && primary == "moon")
                    || (target == "table" && primary == "cake" && line.contains("on a little table"))
                    || (target == "rock" && primary == "sock" && line.contains("on a rock")) {
            arrangement = .onTop
        } else if target == "rain" && ["rocket", "train"].contains(primary) {
            arrangement = .shower
        } else if (target == "boat" && primary == "bee" && cues.contains("aboard"))
                    || (target == "ship" && primary == "sheep") {
            arrangement = .aboard
        } else { arrangement = .separate }
        prop = primary
        let props = storyNouns + [subject, same ? nil : motif].compactMap { $0 } + pictured
        detail = props.first {
            $0 != primary && $0 != target && $0 != activity.buddy && $0 != "sub" && $0 != "butterfly"
                && !(target == "dinosaur" && $0 == "dino") && !(primary == "carrot" && $0 == "cloud")
        }
    }

    // Follow only the chosen reading up to this page. Future pages and the
    // other branch cannot leak a setting or an ending into the common opening.
    private static func setting(in activity: StudioActivity, through index: Int) -> String {
        var world = activity.world
        for page in activity.steps.prefix(index + 1) {
            let line = " " + page.text.lowercased().split(whereSeparator: { !$0.isLetter }).joined(separator: " ") + " "
            func mentions(_ phrases: [String]) -> Bool {
                phrases.contains { line.contains(" " + $0 + " ") }
            }
            if mentions(["underwater", "under the sea", "under the waves", "ocean floor", "dived into the sea"]) {
                world = "sea"
            } else if mentions(["around the moon", "in space", "into space", "past the stars", "on the moon"]) {
                world = "space"
            } else if mentions(["in the sky", "into the sky", "from the sky", "across the sky", "the clouds",
                                "sky turned", "over the trees", "sky path", "above the clouds", "ring of clouds",
                                "flying ship", "flew up", "into the air", "in the air", "a little jet"]) {
                world = "sky"
            } else if mentions(["beach", "by the sea", "by the shore", "shore", "in the sand", "lump of sand",
                                "set sail", "sailed", "at the lake", "on the water"]) {
                world = "beach"
            } else if mentions(["in the forest", "into the woods", "through the trees", "high branch"]) {
                world = "forest"
            } else if mentions(["in the snow", "through the snow", "snowy hill"]) {
                world = "snow"
            } else if mentions(["top of a mountain", "up the mountain", "to the mountains", "on the mountain"]) {
                world = "mountain"
            } else if world == "sea" && mentions(["puddle", "shore", "sun", "rain", "clouds", "jet", "kite", "wings"]) {
                world = "beach"
            } else if world == "space" && mentions(["rain", "rained", "under the sun", "on the farm"]) {
                world = "sky"
            }
        }
        return world
    }

    private static func storyObjects(in line: String, ignoring excluded: Set<String>) -> [String] {
        // Place names such as Moon Harbor and Cloud City aren't story props.
        let stripped = line.replacingOccurrences(of: "moon harbor", with: "")
            .replacingOccurrences(of: "cloud city", with: "")
        return stripped.split(whereSeparator: { !$0.isLetter }).compactMap { token in
            let raw = String(token)
            let word = raw.hasSuffix("s") ? String(raw.dropLast()) : raw
            let key = bookObjects.contains(raw) ? raw : word
            guard bookObjects.contains(key), !excluded.contains(key) else { return nil }
            return key
        }
    }

    private static let objects: Set<String> = [
        "apple","balloon","bear","bird","boat","book","bus","cake","carrot","cat",
        "cheese","chicken","clock","cloud","cow","doll","drum","egg","fish","flag",
        "fox","frog","goat","guitar","jar","jeep","kite","ladder","lamp","leaf",
        "lollipop","moon","moth","mouse","mug","nest","pie","rain","ring","robot",
        "rocket","sheep","shoe","spoon","star","thread","tiger","tree","turtle","violin",
        "zebra"
    ]
    private static let bookObjects = objects.union([
        "banana","bed","button","car","chair","cookie","crab","cup","deer","dog",
        "duck","fan","foot","gift","goose","hat","house","owl","pan","pig",
        "pillow","pizza","plate","pumpkin","rose","sand","sandwich","seal","shirt","snail",
        "sock","soup","table","train","wagon"
    ])

    private static let props: [String: String] = [
        "space":"planet", "trucks":"truck", "fire trucks":"truck", "buses":"bus", "construction":"bulldozer",
        "blocks":"blocks", "bikes":"bicycle", "dragons":"dragon", "pirates":"treasure", "sharks":"shark",
        "whales":"whale", "dolphins":"shell", "turtles":"turtle", "octopuses":"octopus", "ocean":"shell",
        "beach":"shell", "mermaids":"shell", "sports":"medal", "tennis":"tennis", "basketball":"basketball",
        "football":"medal", "hockey":"medal", "baseball":"medal", "piano":"musicbox", "drums":"drum",
        "art":"paint", "stars":"star", "snow":"snowman", "camping":"pine", "mountains":"mountain",
        "volcanoes":"volcano", "bees":"bee", "bugs":"bug", "frogs":"frog", "pandas":"panda",
        "bears":"bear", "bunnies":"rabbit", "penguins":"penguin", "farm":"cow", "birds":"parrot",
        "lions":"lion", "foxes":"fox", "zoo":"elephant", "baking":"muffin", "candy":"lollipop",
        "fruit":"strawberry", "birthdays":"cake", "puzzles":"puzzle", "kites":"kite", "monsters":"monster",
        "science":"planet", "libraries":"book", "fairies":"star", "magic":"star", "superheroes":"star",
        "princesses":"ribbon", "ice cream":"cherry", "dancing":"ribbon", "skating":"medal", "swimming":"bubble"
    ]

    static func image(_ name: String) -> CGImage? {
        switch name {
        case "planet": return Art.accent(.planet)
        case "treasure": return Art.accent(.chest)
        case "pine": return Art.accent(.tree)
        case "basketball": return Art.accent(.sports)
        case "musicbox": return Art.accent(.piano)
        case "snowman": return Art.accent(.snowman)
        case "monster": return Art.accent(.monster)
        case "strawberry": return Art.accent(.strawberry)
        case "star": return Art.accent(.star)
        case "bubble": return Art.accent(.bubble)
        case "octopus", "penguin": return Art.buddy(name, pose: "sit")
        default: return Art.motif(name) ?? Art.word(name)
        }
    }
}
#endif
