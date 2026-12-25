import Foundation

/// A day uses a local civil date, so the adventure stays put across launches
/// and changes at midnight even on a 23- or 25-hour day.
struct DailyStory: Identifiable, Equatable {
    struct Page: Identifiable, Equatable {
        let id: Int
        let text: String
        let word: String
        let art: String
    }

    // Only games with a written chapter and a mission can follow the story.
    // Preserve the calendar and existing bookmarks as the arcade grows.
    static let games: [NativeGame] = [.glide, .sprint, .tiles, .slice, .rise, .dino]
    static let gameBreak = 8
    let day, sound, title, mission: String
    let game: NativeGame
    let pages: [Page]
    let id: String

    init(day: String, sound: String, game override: NativeGame? = nil, cycleLength: Int? = nil) {
        let key = sound.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let voice = Self.voices[key] ?? Self.rose
        let sequence = Self.games
        let date = Self.ordinal(day)
        let scheduled = sequence[(date % sequence.count + sequence.count) % sequence.count]
        // When a family can play only some games, change each game's story
        // the very next time it appears, even if that is tomorrow.
        let cycle = min(sequence.count, max(1, cycleLength ?? sequence.count))
        let period = 2 * cycle
        let second = (date % period + period) % period >= cycle
        let selected = override.flatMap { sequence.contains($0) ? $0 : nil } ?? scheduled
        let book = voice.adventure(selected, second: second)
        self.day = day
        self.sound = Self.voices[key] != nil ? key : "R"
        self.game = selected
        // An access change can select another book for the same game today.
        // Its pages and mission must have an independent bookmark.
        self.id = "\(day)|\(self.sound)|\(selected.shippingID)|\(book.folder)"
        self.title = book.title
        self.mission = book.mission
        self.pages = book.lines.enumerated().map { i, caption in
            // Every line has exactly one authored cue, including punctuation
            // and inflected words. No spelling-based guesses (e.g. TH vs THV).
            let parts = caption.components(separatedBy: "#")
            let number = i < Self.gameBreak ? "s0\(i + 1)" : "e0\(i - Self.gameBreak + 1)"
            return Page(id: i, text: parts.joined(), word: parts[1].lowercased(),
                        art: "/assets/adventure/\(book.folder)/\(number).webp")
        }
    }

    private static func ordinal(_ day: String) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17))
        else { return 0 }
        return calendar.dateComponents([.day], from: start, to: date).day ?? 0
    }

    fileprivate struct Book {
        let folder, title, mission: String
        let lines: [String]
        init(_ folder: String, _ title: String, _ mission: String, _ lines: [String]) {
            self.folder = folder
            self.title = title
            self.mission = mission
            self.lines = lines
        }
    }

    /// Each sound gives Echo a particular pen pal, a recurring picture clue
    /// and short, playable lines of dialogue. The final page pays off the clue.
    fileprivate struct Voice {
        var friend: String { "#\(name)#" }
        var clue: String { "#\(stamp)#" }
        let name, stamp, surprise, idea, cheer, goodbye: String
        init(_ name: String, _ stamp: String, _ surprise: String,
             _ idea: String, _ cheer: String, _ goodbye: String) {
            self.name = name
            self.stamp = stamp
            self.surprise = surprise
            self.idea = idea
            self.cheer = cheer
            self.goodbye = goodbye
        }
    }

    private static let rose = Voice("Ruby", "rose", "“#Really#?”", "Echo was #ready#.",
                                    "“#Right# on time!”", "“Time to #rest#.”")
    private static let voices: [String: Voice] = [
        "P": Voice("Pip", "peach", "“What a #puzzle#!”", "Echo had a #plan#.",
                   "“#Perfect#!”", "“What a #place#!”"),
        "B": Voice("Ben", "boat", "“Oh, #boy#!”", "A #bright# idea!",
                   "“#Bravo#!”", "“I'll be #back#!”"),
        "M": Voice("Mia", "moon", "“Oh #my#!”", "Echo thought for a #moment#.",
                   "“#Magic#!”", "“See you in the #morning#.”"),
        "N": Voice("Nell", "nest", "“Oh #no#!”", "Echo gave a little #nod#.",
                   "“#Nice# work!”", "“Good #night#!”"),
        "T": Voice("Tess", "tree", "“What a #twist#!”", "“Let's #try# something.”",
                   "“Just in #time#!”", "“See you #tomorrow#!”"),
        "D": Voice("Dot", "duck", "“Oh #dear#!”", "“We can #do# it!”",
                   "“We #did# it!”", "“Sweet #dreams#!”"),
        "K": Voice("Kit", "kite", "“A #clue#!”", "“I #can# help!”",
                   "“#Cool#!”", "“See you soon,” Echo #called#."),
        "G": Voice("Gus", "goat", "“Oh #goodness#!”", "Echo had a #great# idea.",
                   "“#Good# job!”", "“I've #got# to go!”"),
        "F": Voice("Finn", "fish", "“How #funny#!”", "Echo had a #fix# in mind.",
                   "“#Fantastic#!”", "“See you soon, #friend#!”"),
        "V": Voice("Val", "vine", "“That's #very# odd!”", "Echo found a #brave# voice.",
                   "“#Victory#!”", "“Come #visit# soon!”"),
        "S": Voice("Sam", "sun", "“What a #surprise#!”", "“I can #see# a way.”",
                   "“#Super#!”", "“See you #soon#!”"),
        "Z": Voice("Zoe", "zebra", "“How #puzzling#!”", "An idea went #zip#!",
                   "“#Amazing#!”", "“Time to #snooze#.”"),
        "SH": Voice("Shelly", "shell", "“What a #shock#!”", "Echo had a plan to #share#.",
                    "“What a #show#!”", "“Time for some #shuteye#.”"),
        "CH": Voice("Chip", "cherry", "“What a #challenge#!”", "“Here's our #chance#!”",
                    "“Three #cheers#!”", "“See you, #champ#!”"),
        "J": Voice("Jack", "jewel", "“Is this a #joke#?”", "“I know #just# what to do.”",
                   "“Great #job#!”", "“What a #journey#!”"),
        "L": Voice("Lou", "leaf", "“#Look# at that!”", "Echo had a #little# idea.",
                   "“#Lovely#!”", "“See you #later#!”"),
        "R": rose,
        "TH": Voice("Theo", "thumb", "“What on #earth#?”", "“Let me #think#.”",
                    "“A big #thank# you!”", "“See you on the next #path#!”"),
        "THV": Voice("Heather", "feather", "“What's #that#?”", "“Let's do it #together#.”",
                     "“We got #there#!”", "“Until #another# day!”")
    ]
}

private extension DailyStory.Voice {
    func adventure(_ game: NativeGame, second: Bool) -> DailyStory.Book {
        switch game {
        case .glide: return second ? bridge : clock
        case .sprint: return second ? lanterns : train
        case .tiles: return second ? musicBox : concert
        case .slice: return second ? picnic : bakery
        case .rise: return second ? kite : nest
        case .dino: return second ? dig : bones
        default: return clock
        }
    }

    var clock: DailyStory.Book {
        .init("observatory", "The Clock That Ate Bedtime", "Glide through the gaps to wind the sky clock.", [
            "A night letter for Echo! A tiny \(clue) glowed on the stamp.",
            "“Help! Our clock ate bedtime!” wrote \(friend) the owl.",
            "\(surprise) Echo hurried up the hill to the star house.",
            "“I've eaten supper six times,” said \(friend). “I miss my pillow.”",
            "The clock was stuck. A little \(clue) marked the sleepy wheel.",
            "\(friend) pushed. The wheel squeaked, sneezed, then stopped.",
            "\(idea) What if a rush of air could turn it?",
            "“Glide through the gaps,” said \(friend). “Send the wind my way!”",
            "\(cheer) Your wind caught the big wheel. Tick, tock, tick!",
            "The little \(clue) on the wheel spun. Up came the moon.",
            "“Bedtime!” cheered \(friend). Then came the tiniest snore.",
            "Echo tucked the \(clue) stamp beside the map and tiptoed to bed."
        ])
    }

    var train: DailyStory.Book {
        .init("trainline", "The Snowdrop Express", "Catch the stars that light the snowy tracks.", [
            "The mail bird brought Echo a ticket with a \(clue) on it.",
            "“All aboard!” wrote \(friend). “The snow train leaves today.”",
            "Echo found \(friend) the frog beside a very quiet train.",
            "\(surprise) The engine had no light. Its little stars were gone!",
            "A squirrel showed \(friend) where the stars had rolled.",
            "Snow covered every track. Only the \(clue) sign poked out.",
            "\(idea) The stars were still bouncing down the trail.",
            "“Run and catch those stars!” called \(friend). “We'll light the way home.”",
            "\(cheer) Your stars filled the lamp. The train puffed out of the station.",
            "The ducks spotted the \(clue) sign. Here came their train!",
            "\(friend) saved the best seat for Echo. Right beside the whistle.",
            "Toot, toot! Echo pinned the \(clue) ticket to the map."
        ])
    }

    var concert: DailyStory.Book {
        .init("concert", "The Song That Fell In", "Play the missing notes for the pond band.", [
            "A concert ticket arrived for Echo. Its little \(clue) stamp hummed.",
            "“Come sing with us!” wrote \(friend) the frog.",
            "At the pond, \(friend) counted. One, two, three… splash!",
            "\(surprise) Two lily pads bumped. The middle of the song fell in!",
            "A \(clue) marked the first note. The harp played it twice.",
            "“I can drum the end,” said \(friend). Boom, bop, boom!",
            "\(idea) The missing tune was hiding in the piano.",
            "“Play the falling notes,” said \(friend). “We'll follow your tune!”",
            "\(cheer) Your notes stitched the song together. Even the lily pads danced.",
            "The rabbits clapped. Echo's little \(clue) stamp hummed along.",
            "\(friend) took a bow. This time only one toe went splash.",
            "Echo hung the ticket by the map. \(goodbye)"
        ])
    }

    var bakery: DailyStory.Book {
        .init("bakery", "The Buns With Empty Bellies", "Slice the fruit to fill the breakfast buns.", [
            "A warm letter arrived. It smelled sweet and wore a \(clue) stamp.",
            "“Breakfast is in trouble!” wrote \(friend) the panda.",
            "Echo followed the smell to a shop with a tiny \(clue) sign.",
            "Inside, \(friend) held up an empty basket. Not one bun!",
            "\(surprise) A cloud of flour covered everyone from nose to toes.",
            "The recipe called for fruit. A \(clue) marked the missing step.",
            "“These fruits won't fit,” said \(friend). “Even our biggest bun is too small!”",
            "\(idea) Slice the flying fruit into little bites for the buns!",
            "\(cheer) Your fruit fit perfectly. Warm buns popped out in rows.",
            "\(friend) saved the smallest bun for Echo. It held the most fruit.",
            "The mail bird sniffed. Even the \(clue) stamp smelled like breakfast.",
            "Echo left a crumb on the map for tomorrow. \(goodbye)"
        ])
    }

    var nest: DailyStory.Book {
        .init("nestlift", "The Upstairs Sleepover", "Clear a path for the balloon carrying bedtime gifts.", [
            "Echo got a bedtime letter with a \(clue) on the stamp.",
            "“Our nests are way up high,” wrote \(friend) the swallow.",
            "At the tall cliff, \(friend) showed Echo three sleepy chicks.",
            "Each had a toy. One bear even wore a \(clue) patch.",
            "\(surprise) The quilts were too heavy for little wings.",
            "“We tried rolling them,” said \(friend). “They rolled right back.”",
            "\(idea) A balloon could lift the basket. But blocks were in the way!",
            "“Push the blocks aside,” called \(friend). “Keep our balloon safe!”",
            "\(cheer) You cleared the way. Every quilt reached a nest.",
            "The bear with the \(clue) patch got the first goodnight hug.",
            "\(friend) counted three cozy chicks and four soft snores. The bear!",
            "At home, Echo yawned over the map. \(goodbye)"
        ])
    }

    var kite: DailyStory.Book {
        .init("kite", "A Pocket Full of Wind", "Protect the balloon that will lift the kite.", [
            "The mail bird dropped off an envelope with a \(clue) stamp.",
            "“Bring some wind,” wrote \(friend) the goat. Wind? In a pocket?",
            "The big kite beside \(friend) lay flat as a pancake.",
            "Echo found four patches in a box with a \(clue) on top.",
            "\(surprise) One puff sent the patches flying. Then the wind went still.",
            "\(friend) caught the last patch and drew a plan.",
            "\(idea) A balloon could carry the kite up to the breeze.",
            "“Sweep the blocks away,” said \(friend). “Give the balloon room to rise!”",
            "\(cheer) Your safe path took the kite high enough to catch the wind.",
            "\(friend) let out more string. The kite danced over the hill.",
            "Even the mail bird's umbrella flew. Out tumbled a \(clue) stamp!",
            "Echo caught it and pressed it on the map. \(goodbye)"
        ])
    }

    var lanterns: DailyStory.Book {
        .init("lantern", "The Light That Wouldn't Sit Still", "Run after the stars to light the big lantern.", [
            "A letter blinked on Echo's step. Its \(clue) stamp flashed twice.",
            "“Our lantern ran away!” wrote \(friend). A lantern with legs?",
            "Echo met \(friend) at the edge of the woods.",
            "\(surprise) The lantern was right there. Only its light had run away!",
            "Two tiny stars bounced past a sign with a \(clue) on it.",
            "“Watch!” said \(friend). A third star skipped down the path.",
            "\(idea) The stars were playing tag. Someone had to catch them!",
            "“Your turn!” said \(friend). “Run after the stars and bring them back!”",
            "\(cheer) The lantern filled with the stars you caught.",
            "A warm \(clue) shape danced in the light.",
            "“You can play again tomorrow,” \(friend) told the stars. “After breakfast.”",
            "Echo blew the map a goodnight kiss. \(goodbye)"
        ])
    }

    var musicBox: DailyStory.Book {
        .init("windup", "Music for the Toy Parade", "Play the notes that start the toy parade.", [
            "Echo found a letter that ticked. Its stamp showed a \(clue).",
            "“You're invited to my toy parade!” wrote \(friend) the toymaker.",
            "Echo followed the flags to a shop with a \(clue) sign.",
            "\(surprise) Every toy was asleep. Even the windup bunny!",
            "Inside, \(friend) was snoring too. Echo tapped on the window.",
            "“The music box forgot our marching song,” yawned \(friend).",
            "\(idea) Five piano notes could wake the toys.",
            "“Tap the notes as they fall,” said \(friend). “Let's start our parade!”",
            "\(cheer) Your music set the toys marching. Left, right, left!",
            "Out danced \(friend) in a red hat. Even the hat bounced.",
            "A tiny mouse wore a \(clue) badge and led the whole parade.",
            "Echo hummed all the way home. \(goodbye)"
        ])
    }

    var bridge: DailyStory.Book {
        .init("bridge", "The Birthday Bridge", "Glide between the gates to carry the missing piece across.", [
            "The mail bird handed Echo an invitation sealed with a \(clue).",
            "“Come to my birthday party!” wrote \(friend) the turtle.",
            "The cake was ready. But where was \(friend)?",
            "\(surprise) The bridge was broken. Nobody could get across!",
            "From the far bank, \(friend) waved. “Look in the water!”",
            "Under a swirl of bubbles, Echo saw a little \(clue) mark.",
            "\(idea) The stone with that mark would fit the hole!",
            "“Glide through the gaps,” called \(friend). “Carry the stone to the bridge!”",
            "\(cheer) The stone you brought slipped into place. The bridge was whole!",
            "Echo carried the card with the \(clue) stamp. Everyone carried the cake.",
            "“My wish came true!” said \(friend). “You're all here!”",
            "Echo traced the new bridge on the map. \(goodbye)"
        ])
    }

    var picnic: DailyStory.Book {
        .init("rooftops", "The Rooftop Feast", "Slice a fruit feast for the tiny gardeners.", [
            "Echo got a picnic invitation with a \(clue) on the stamp.",
            "“Look up!” wrote \(friend). “Our garden is in the sky.”",
            "Echo found a little \(clue) sign at the foot of a tall stairway.",
            "Up came \(friend) the sparrow with a cart full of flowers.",
            "\(surprise) The flowers needed water. The gardeners needed lunch!",
            "“We have fruit,” said \(friend). “But our beaks are so small.”",
            "\(idea) The cart could flip the fruit into the air.",
            "“Slice it as it flies,” said \(friend). “We'll catch the pieces!”",
            "\(cheer) You made a picnic big enough for the whole garden.",
            "\(friend) flew under a flower arch to call everyone to lunch.",
            "The mail bird brought plates. Each had a \(clue) painted on it.",
            "Back home, Echo checked the map for more gardens. \(goodbye)"
        ])
    }

    var bones: DailyStory.Book {
        .init("sandy", "Footprints Bigger Than Echo", "Dig up the bones to solve the giant footprint mystery.", [
            "A sandy letter landed at Echo's feet. Its stamp showed a \(clue).",
            "“Something HUGE came this way,” wrote \(friend) the turtle.",
            "Echo sailed to the beach. A \(clue) was stitched on the sail.",
            "\(friend) pointed to a footprint big enough for a bath!",
            "\(surprise) Someone had built a whole castle inside the next print!",
            "A seal balanced shells on her nose. \(friend) counted them. “One, two…”",
            "“Wait!” said \(friend). “That's a bone, not a shell!”",
            "\(idea) Dig in the sand. Could the bones tell us who walked here?",
            "\(cheer) You found a dinosaur! Now those giant feet made sense.",
            "“Welcome to Dinosaur Castle!” sang \(friend) as the waves rolled in.",
            "Echo drew a \(clue) in the sand with one tiny foot.",
            "Back home, Echo put the beach on the map. \(goodbye)"
        ])
    }

    var dig: DailyStory.Book {
        .init("shelly", "The Oldest Puzzle", "Find the bones to finish a dolphin's dinosaur puzzle.", [
            "A letter smelled of sea salt. Its \(clue) stamp was upside down.",
            "“Bring your best puzzle eyes!” wrote \(friend) the dolphin.",
            "Echo found a \(clue) scratched on a rock by the water.",
            "“Our shell box is empty,” said \(friend). “We need three special shells.”",
            "\(surprise) A crab had buried the first one beside a little boat.",
            "\(friend) spotted another under a rock. Two shells!",
            "Something was tangled in seaweed. \(friend) pulled and pulled.",
            "\(idea) It was a bone! Dig up the rest to solve the puzzle.",
            "\(cheer) You found a dinosaur! Two shells and one mystery solved.",
            "“One more surprise,” said \(friend). A tiny shop bobbed into view.",
            "Inside was a pink shell with a \(clue) mark. Number three!",
            "Echo held the shell close and heard the sea. \(goodbye)"
        ])
    }
}
