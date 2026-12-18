#if DEBUG || SONA_STUDIO
/// Editable, fictional starting points. No passages or artwork are taken from
/// a book, and speech prompts still come from the active plan.
enum StudioCatalogIdeas {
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

    struct HomeExample: Equatable {
        let kind: String
        let index: Int
        let text: String
    }

    static func homeExamples(sound: String, includeBooks: Bool) -> [HomeExample] {
        let games = suggestions(kind: "game", sound: sound)
        let books = includeBooks ? suggestions(kind: "book", sound: sound) : []
        var results = [HomeExample]()
        for index in games.indices {
            results.append(.init(kind: "game", index: index, text: games[index].title))
            if books.indices.contains(index) {
                results.append(.init(kind: "book", index: index, text: books[index].title))
            }
        }
        return results
    }

    /// Return to the blank invitation between pairs of examples.
    static func homeExample(in examples: [HomeExample], step: Int) -> HomeExample? {
        guard step > 0, !step.isMultiple(of: 3), !examples.isEmpty else { return nil }
        let index = (step - step / 3 - 1) % examples.count
        return examples[index]
    }

    // Infer only an unambiguous format from a parent's text or dictation.
    // The selected practice sound and any assignment always stay in control.
    static func formatHint(in text: String) -> String? {
        let words = Set(text.lowercased().prefix(600).split { !$0.isLetter })
        let game = !words.isDisjoint(with: ["game", "games"])
        let book = !words.isDisjoint(with: ["book", "books", "story", "storybook", "storybooks"])
        guard game != book else { return nil }
        return book ? "book" : "game"
    }

    static let themes: [(String, String)] = [
        ("Dinosaur rescue", "Set it in a dinosaur valley and help a lost hatchling get home."),
        ("Underwater", "Take it underwater with a friendly octopus and a glowing coral cave."),
        ("Outer space", "Move it to a tiny planet with a robot and a surprise at sunset.")
    ]

    static let games: [String: String] = [
        "slice": "Swipe through ripe fruit to fill a picnic basket. Reveal a surprise pie when the last fruit lands.",
        "bubbles": "Tap bubbles to free the tiny creatures inside. Let each freed creature join a floating parade.",
        "peekaboo": "Find a shy creature by tapping doors with little clues. Let the creature switch hiding places.",
        "tiles": "Tap glowing piano keys in order and wake up a band of forest animals.",
        "stack": "Drag blocks onto a tower and build a lookout tall enough to see past the clouds.",
        "run": "Swipe sideways to change lanes and collect glowing stars along a winding race route.",
        "glide": "Tap to glide a little bird through gaps between clouds and reach a nest.",
        "rise": "Drag a shield in front of a floating balloon to clear a safe path up to the clouds.",
        "hoops": "Swipe a basketball toward a hoop. Celebrate each basket by lighting up a new part of the court.",
        "soccer": "Swipe the ball past a keeper and into the goal. Change the open side as the team advances.",
        "dino": "Swipe away sand and drag the dinosaur bones to their matching places in a museum.",
        "feed": "Tap a snack that matches the picture and drag it to a hungry creature for a silly reaction.",
        "racecar": "Swipe to steer a tiny race car through glowing gates and finish with a victory lap.",
        "treasure": "Drag a boat between islands to uncover pieces of a treasure map and open a chest.",
        "space": "Guide a spaceship by dragging it to bright landing pads and explore a different planet at each stop.",
        "balloon": "Tap to inflate a balloon. Drag it through the matching ring to decorate a party.",
        "flower": "Drag a watering can to glowing soil and tap a sunbeam to grow a surprising flower garden.",
        "rocket": "Swipe up to launch a rocket and drag it between stars. Reach a new world with each launch.",
        "snowman": "Roll snow with a swipe and stack the snowballs by dragging. Add a funny hat at the end.",
        "train": "Tap a train to start it and tap each station to stop for waiting passengers.",
        "stars": "Drag a star from light to light to uncover pictures in the night sky.",
        "cake": "Swipe to stir cake batter and drag bright toppings onto a towering party cake.",
        "robot": "Tap to turn the gears of a robot and light up each part until the robot can dance.",
        "castle": "Drag stones from a crane onto the matching castle walls and raise a flag over the last tower.",
        "pizza": "Swipe to roll pizza dough. Drag toppings onto the sauce to complete a pizza order.",
        "lighthouse": "Tap beams of light to guide little boats past rocks and into a harbor.",
        "windup": "Swipe to wind up tiny toys and tap their paths to start a tabletop parade.",
        "bridge": "Drag missing puzzle pieces into the gaps of a bridge so woodland friends can cross.",
        "waterwheel": "Drag sections of a stream into place and tap the wheel to send water to a garden.",
        "postboat": "Steer a mail boat to docks and drag each letter to the matching mailbox.",
        "bakery": "Mix dough with a swipe and tap the treats in order to fill a bakery window.",
        "frontdoor": "Drag planks into spaces to make a bridge from a front door across a puddle.",
        "lantern": "Tap lanterns along a woodland path and lead a family of fireflies home.",
        "trainline": "Drag rail pieces onto a mountain route to get a train across the valley.",
        "kite": "Drag colorful patches onto a torn kite and swipe up to fly it over the park.",
        "nestlift": "Drag a basket up a tree to bring little birds back to their nest.",
        "concert": "Tap pond creatures in the order they light up to play a joyful concert.",
        "rooftops": "Swipe seeds between rooftops to turn empty pots into a sky garden.",
        "observatory": "Tap switches to move a telescope and drag stars into place to complete a constellation.",
        "robo": "A robot needs to launch a rocket before the moon sets. Let the reader choose who comes along.",
        "lulu": "A lantern party loses its light. Should the guests invite fireflies or make glowing paper flowers?",
        "fizz": "A forest helper tries to wake sleepy fireflies. Choose between a lullaby and a funny dance.",
        "sandy": "A sandcastle faces a rising tide. Choose how the builders will protect the tiny castle.",
        "zippy": "A zebra leads a zoo parade. Choose a route past a waterfall or through a tunnel of music.",
        "kiki": "A camping trip takes a surprising turn when the tent starts to bounce. Follow a clue or peek inside.",
        "gus": "A goat chases a playful goose through a garden. Choose how to return a missing hat.",
        "shelly": "A beach performer puts on a shell show. Choose between a shell concert and a shell puppet play.",
        "chip": "The last cherry for a pie rolls away. Choose how the little baker finds it.",
        "theo": "A performer is getting ready for a big show. Decide whether a shy friend joins in or helps backstage.",
    ]

    static let books: [String: String] = [
        "rory-rainbow": "A rabbit discovers that a rainbow is missing a color. Decide where to look for it and how to put it back.",
        "rosie-red-wagon": "A red wagon rolls into an unexpected adventure. Choose which stranded animal gets a ride.",
        "ray-lost-ring": "A shiny ring disappears at a picnic. Choose to follow sparkling footprints or ask the pond animals for help.",
        "boo-bat-halloween": "A little bat tries to choose a Halloween costume. Let each costume lead to a different moonlit adventure.",
        "rory-halloween": "A rabbit follows glowing pumpkins on Halloween. Decide which garden path leads to the costume party.",
        "sid-halloween": "A seagull hears an odd Halloween sound by the sea. Investigate the lighthouse or the shells.",
        "leon-halloween": "A lion takes a tiny friend trick or treating. Choose a costume that makes the whole neighborhood laugh.",
        "zoe-halloween": "A zebra wants a new pattern for Halloween. Should the stripes turn into stars or tiny pumpkins?",
        "finn-halloween": "A fish plans an underwater Halloween parade. Choose between a glowing jellyfish float and a shell band.",
        "penny-pebble-party": "A collector throws a party for tiny pebbles. Decide whether the pebbles become music or a mosaic.",
        "bo-beach-day": "A beach picnic is interrupted by a trail of little footprints. Decide who to follow along the shore.",
        "mia-makes-muffins": "A baker makes a batch of magical muffins. Choose a topping that leads to a different surprise.",
        "ned-needs-a-net": "A little explorer needs a net to rescue a floating toy. Choose what to build it from.",
        "toby-tiny-tuba": "A tiny tuba makes a huge sound. Decide whether to join a marching band or call the clouds to dance.",
        "dot-digs-a-pool": "A digger tries to make a backyard pool and uncovers a tunnel. Pick a way to explore it.",
        "kip-kite": "A kite catches a mysterious note in the wind. Choose which hill to fly to next.",
        "goldie-guitar": "A guitar begins to play by itself. Follow its tune to a forest concert or a hidden garden.",
        "finn-finds-a-feather": "A feather floats down from the clouds. Choose how to find the bird it belongs to.",
        "val-the-van": "A little van carries a surprise for a village. Choose the winding mountain road or the river ferry.",
        "sid-the-seagull": "A seagull spots a tiny boat going in circles. Choose how to guide it to the shore.",
        "sam-sailboat": "A sailboat sets off with an unusual passenger. Choose between a quiet cove and a singing island.",
        "sophie-silly-soup": "A chef cooks a silly soup that changes color. Choose a surprising ingredient for a funny ending.",
        "zoe-and-the-zipper": "A zipper opens a hidden pocket in a backpack. Decide which tiny world is waiting inside.",
        "shay-the-shy-shark": "A shy shark wants to join a reef party. Choose a gentle way to meet a friend.",
        "shane-shiny-shell": "A shiny shell glows at sunset. Let the reader choose between listening to it and following its light.",
        "shawn-shadow": "A playful shadow slips away and puts on a show. Choose whether to catch it or join its dance.",
        "chip-the-chipmunk": "A chipmunk finds a winding trail of acorns. Choose a path into a hollow tree or up to the branches.",
        "jax-and-the-jam-jar": "A jam jar refuses to open until it hears a song. Pick which animal band will help.",
        "leo-lucky-leaf": "A lucky leaf carries a lion on a breeze. Choose where to land and who needs a little luck.",
        "libby-lemon": "A little lemonade stand has a giant lemon. Decide how to share it with the whole park.",
        "leon-lantern": "A lantern starts glowing in daylight. Follow the glow into a cave or a tunnel of leaves.",
        "theo-thunder-day": "Thunder interrupts an outdoor celebration. Decide how to turn a rainy day into an adventure.",
        "thor-thank-you": "A friend wants to give an unexpected thank you. Choose between a homemade surprise and a helpful deed.",
        "thelma-thirsty-plant": "A thirsty plant is too tall to water. Choose a clever way to reach its highest leaves.",
        "this-bear-that-bee": "A bear and a bee disagree about where to plant flowers. Choose how the friends can work together.",
        "painted-rory": "A rabbit flies a red rocket to a floating garden. Pick what to bring back for the burrow.",
        "painted-reba": "A robot follows a road that changes shape. Choose which wheels will help it get home.",
        "painted-ruby": "A rooster wakes up before the sun and finds everyone still asleep. Choose a quiet morning adventure.",
        "painted-remy": "A raccoon searches the river for a missing treasure. Choose between a raft and a stepping stone trail.",
        "painted-rex": "A speedy rhino races a rolling rainbow. Decide whether to take a shortcut or help a slower friend.",
        "painted-sunny": "A seal finds a sunny spot on the sand. Choose how to share it with a family of tiny crabs.",
        "painted-lily": "A lion discovers that a lemon lollipop makes everything turn yellow. Choose how to bring the colors back.",
        "painted-kiki": "A koala bakes a cake that keeps growing. Choose a way to share it among the treetops.",
        "painted-shelly": "A sheep shines a pair of shoes until they sparkle. Decide where the magical shoes take the flock.",
        "painted-charlie": "A chick gathers cherries for a picnic. Decide what to make when a cheeky breeze scatters them.",
        "painted-theo": "A sloth dreams up an invention for a very slow day. Pick which idea will surprise the forest.",
        "painted-gus": "A goat grows a green garden with a tiny gate. Choose what hides behind the tallest leaves.",
        "painted-fifi": "A fox follows a trail of feathers. Pick which forest friend can solve the mystery.",
        "bear-lost-ball": "A bear loses a favorite ball. Follow tracks to a pond or look for a bouncing bush.",
        "rabbit-rocket-rescue": "A rabbit takes a rocket on a rescue mission. Choose a route around a comet or through a star tunnel.",
        "seal-sandy-sock": "A seal finds a sandy sock on the beach. Choose how to find its owner before the tide comes in.",
        "lion-locked-box": "A lion discovers a locked box. Choose between searching for a key or solving a picture puzzle.",
        "sheep-ship-rescue": "A sheep sees a ship that needs help getting home. Choose a way to signal the crew from shore.",
        "chicken-picnic": "A chicken sets out for a picnic and finds a line of unexpected guests. Pick a way to welcome them.",
        "thumb-paint-gift": "A little artist makes a gift with thumbprints. Choose what the colorful prints turn into.",
        "runaway-ribbon": "A runaway ribbon dances down the street. Decide whether to follow it to a parade or into a treehouse.",
        "robot-sleepy-giant": "A robot meets a sleepy giant. Decide how to help without waking the whole valley.",
        "where-did-the-seed-go": "A gardener wonders where a missing seed went. Follow a bird or investigate a tiny green sprout.",
        "show-behind-the-sofa": "A show begins behind the sofa. Choose a surprise performer and discover the hidden stage.",
        "ladybug-ferry": "A ladybug runs a leaf ferry. Choose how to get the last passenger home when the wind changes.",
        "ladder-for-the-moon": "A little builder wants to reach the moon with a ladder. Decide who helps finish the tallest steps.",
    ]
}
#endif
