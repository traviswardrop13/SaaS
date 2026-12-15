#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import Foundation

/// An explicit offline tool. Only the nouns, modifiers and actions below
/// have a meaning. No raw input goes into a scene, caption or saved brief.
enum StudioJourneyRules {
    static let examples = [
        "Tap the star twice, drag the bunny to the moon, then swipe the bunny up.",
        "Underwater, swipe the teal fish right, then drag it to the pink shell.",
        "In space, tap the red star or the blue star, then drag the rocket to the moon.",
        "In the forest, tap the mushroom, swipe the fox up, then drag it to the apple.",
        "Paint the bunny purple, then swipe the bunny up.",
        "Tap the frog | Drag the frog to the leaf | Swipe the frog left | Tap the leaf three times"
    ]
    static let nouns:[String]=sprites.keys.sorted()
    static let colorNames:[String]=colors.keys.sorted()
    static let help = """
    Write up to eight moves with five objects. Tap, drag to, swipe up, down, left or right, or paint an object a color. Add “twice” or “three times” to a tap. Try “tap the sun or the moon” for a choice. Separate moves with commas or “then”.
    Start with In space, Underwater, At sunset, At night or In the forest. One idea makes four layouts. For four different rounds, separate them with |.
    Objects include \(sprites.keys.sorted().joined(separator:", ")).
    Colors include \(colors.keys.sorted().joined(separator:", ")).
    """

    static func build(_ instruction:String, sound:String) throws -> StudioActivity {
        guard instruction.utf8.count <= 600, instruction.unicodeScalars.allSatisfy({ scalar in
            switch scalar.value {
            case 65...90, 97...122, 48...57, 32, 44, 33, 46, 59, 124, 10, 13, 9: return true
            default: return false
            }
        }) else { throw Issue("Use short English play directions. Leave out names, links and private details.") }
        let lines = instruction.lowercased().components(separatedBy:"|")
        guard lines.count == 1 || lines.count == 4 else {
            throw Issue("Write one sequence, or four rounds separated by |.")
        }
        let recipes = try lines.map { text -> Recipe in
            var recipe=Recipe()
            try recipe.parse(text)
            return recipe
        }
        guard let first=recipes.first else {throw Issue.moves}
        let spec=StudioOriginalBrief(kind:"game",sound:sound.uppercased(),length:4,idea:"Play a local sequence.")
        let words=StudioOriginal.words(spec)
        guard words.count==4 else {throw Issue("Select a supported speech sound first.")}
        let pages = try words.enumerated().map { i,word -> StudioManuscript.Page in
            let recipe = recipes.count==1 ? first : recipes[i]
            return try Board(recipe:recipe,round:i).page(word)
        }
        let manuscript = StudioManuscript(title:first.title,pages:pages,left:"",right:"")
        guard let item=StudioOriginal.compile(spec,manuscript), item.isOriginal, item.isValid else {
            throw Issue("The game could not pass its local checks. Try a shorter sequence.")
        }
        return item
    }

    private struct Issue: LocalizedError {
        let message:String
        init(_ message:String) {self.message=message}
        var errorDescription:String? {message}
        static let moves=Issue("Start a move with tap, drag, swipe or paint. Separate the moves with commas.")
        static let item=Issue("Choose an object from the list, such as a bunny, a star or a blue rocket.")
        static let repeatTap=Issue("Use a single tap, twice or up to eight taps in total.")
    }

    private enum Theme:String,CaseIterable {
        case space="in space",sea="underwater",dusk="at sunset",night="at night",woods="in the forest"
        var skies:[String] {
            switch self {
            case .space: return ["251E55 5A4EAA","172E61 5C57A0","26375E 5579BD","332356 99548C"]
            case .sea: return ["48C7CB 116494","51C7E5 1955A1","5BD8CC 176C95","73DCE3 4C5AA7"]
            case .dusk: return ["72589A F59778","584686 FBA775","545B9A E8868D","433C88 CF73A3"]
            case .night: return ["152D58 485D90","252851 6C538D","28366A 575A9B","1D355E 526BAC"]
            case .woods: return ["86D7DF 38966D","5FACBA 2D7059","99DCD2 369B88","73B9DD 42816C"]
            }
        }
    }
    private struct Piece {
        let name:String
        let color:String?
        let sprite:Sprite
        var label:String {color.map { $0+" "+name } ?? name}
        var fill:String {color.flatMap { colors[$0] } ?? sprite.fill}
    }
    private enum Verb {
        case tap, drag(Int), swipe(String), paint(String)
    }
    private struct Move {
        let actor:Int
        let alternative:Int?
        let verb:Verb
    }
    private struct Recipe {
        var theme:Theme?
        var actors=[Piece]()
        var moves=[Move]()
        // Keep the initial art unchanged, but allow a later gesture to name the painted color.
        var painted=[Int:String]()
        var last:Int?
        var lead:Int {actors.firstIndex { $0.sprite.character } ?? moves.first?.actor ?? 0}
        var title:String {
            let actor=actors[lead]
            let name=actor.label.capitalized
            if let friend=actors.first(where:{$0.label != actor.label}) {
                return name+" and the "+friend.label.capitalized
            }
            return name+" Parade"
        }

        mutating func parse(_ source:String) throws {
            var line=source.split(whereSeparator: { $0.isWhitespace }).joined(separator:" ")
                .trimmingCharacters(in:CharacterSet(charactersIn:" .!"))
            if line.hasPrefix("please ") {line=String(line.dropFirst(7))}
            for place in Theme.allCases {
                let prefix=place.rawValue
                if line.hasPrefix(prefix+" ") || line.hasPrefix(prefix+",") {
                    line=String(line.dropFirst(prefix.count)).trimmingCharacters(in:CharacterSet(charactersIn:" ,"))
                    theme=place
                    break
                }
            }
            guard !line.isEmpty else {throw Issue.moves}
            line=line.replacingOccurrences(of:"drag and drop ",with:"drag ")
                .replacingOccurrences(of:"double tap ",with:"doubletap ")
                .replacingOccurrences(of:"and then ",with:"then ")
            let groups=line.components(separatedBy:CharacterSet(charactersIn:",.;!"))
            for (i,group) in groups.enumerated() {
                var words=group.split(separator:" ").map(String.init)
                if i>0,words.first=="then" || words.first=="and" {words.removeFirst()}
                let clauses=words.split(omittingEmptySubsequences:false,whereSeparator:{$0=="and" || $0=="then"})
                for clause in clauses { try append(Array(clause)) }
            }
            guard !moves.isEmpty else {throw Issue.moves}
        }

        mutating func resolve(_ source:[String]) throws -> Int {
            var words=source
            if words==["it"] {
                guard let last else {throw Issue("Use the object name instead of “it” here.")}
                return last
            }
            if let w=words.first,["a","an","the"].contains(w) {words.removeFirst()}
            guard (1...2).contains(words.count),let raw=words.last else {throw Issue.item}
            let noun=aliases[raw] ?? raw
            guard let sprite=sprites[noun] else {throw Issue.item}
            let color=words.count==2 ? words.first : nil
            if let color, colors[color]==nil {throw Issue("Use a color from the list, such as blue, red or teal.")}
            let matches=actors.indices.filter { actors[$0].name==noun && (color==nil || actors[$0].color==color || painted[$0]==color) }
            guard matches.count<=1 else {throw Issue("Use the color to tell matching objects apart.")}
            if let i=matches.first {return i}
            if painted.keys.contains(where:{actors[$0].name==noun}) {
                throw Issue("Use the color you painted or the original object name.")
            }
            if actors.contains(where:{$0.name==noun && ($0.color==nil || $0.fill==color.flatMap { colors[$0] })}) {
                throw Issue("Give both matching objects different colors from the start.")
            }
            guard actors.count<5 else {throw Issue("Use up to five objects in each round.")}
            actors.append(Piece(name:noun,color:color,sprite:sprite))
            return actors.count-1
        }

        mutating func append(_ clause:[String]) throws {
            guard let command=clause.first else {throw Issue.moves}
            var w=Array(clause.dropFirst())
            var repetitions=1, other:Int?
            let item:Int, verb:Verb
            switch command {
            case "tap","doubletap","touch","press":
                if w.first=="on" {w.removeFirst()}
                if command=="doubletap" {repetitions=2}
                else if let suffix=w.last,["once","twice","thrice"].contains(suffix) {
                    repetitions = suffix=="twice" ? 2 : suffix=="thrice" ? 3 : 1
                    w.removeLast()
                } else if w.count>=2, w.last=="times" || w.last=="time" {
                    let count=w[w.count-2]
                    let spellings=["one","two","three","four","five","six","seven","eight"]
                    guard let n=spellings.firstIndex(of:count).map({$0+1}) ?? Int(count),(1...8).contains(n),count.count<9 else {throw Issue.repeatTap}
                    repetitions=n
                    w.removeLast(2)
                }
                if let split=w.firstIndex(of:"or") {
                    guard repetitions==1 else {throw Issue("For a choice, tap one of two objects once.")}
                    item=try resolve(Array(w[..<split]))
                    other=try resolve(Array(w.dropFirst(split+1)))
                    guard item != other else {throw Issue("Choose two different objects for the tap.")}
                } else {item=try resolve(w)}
                verb = .tap
            case "drag","drop","move":
                guard let split=w.firstIndex(where:{["to","onto","into","on"].contains($0)}) else {
                    throw Issue("Give the drag a destination, such as “drag the fox to the moon”.")
                }
                item=try resolve(Array(w[..<split]))
                let target=try resolve(Array(w.dropFirst(split+1)))
                guard item != target else {throw Issue("Drag to a different object.")}
                verb = .drag(target)
            case "swipe","slide":
                let directions=["left","right","up","down"]
                let direction:String
                if let end=w.last,directions.contains(end) {direction=end;w.removeLast()}
                else if let start=w.first,directions.contains(start) {
                    direction=start
                    w.removeFirst()
                    if w.first=="on" {w.removeFirst()}
                } else {throw Issue("Swipe an object up, down, left or right.")}
                item=try resolve(w)
                verb = .swipe(direction)
            case "paint","color","colour":
                guard let color=w.popLast(),colors[color] != nil else {throw Issue("Name the object and color, such as “paint the star red”.")}
                item=try resolve(w)
                guard !actors.contains(where:{$0.name==actors[item].name && $0.label != actors[item].label}) else {
                    throw Issue("Paint just one of each kind of object in a round.")
                }
                painted[item]=color
                verb = .paint(color)
            default: throw Issue.moves
            }
            guard moves.count+repetitions<=8 else {throw Issue("Use eight or fewer moves in each round.")}
            last=other==nil ? item : nil
            let move=Move(actor:item,alternative:other,verb:verb)
            moves.append(contentsOf:repeatElement(move,count:repetitions))
        }
    }

    private struct Point {
        let x,y:Int
        init(_ x:Int,_ y:Int) {self.x=x; self.y=y}
        var xy:String {"\(x) \(y)"}
    }

    // Logical moves use stable slots. A drag trades the two occupied slots,
    // keeping the next target available. Swipes travel within the slot.
    private struct Board {
        let recipe:Recipe
        let round:Int
        private var theme:Theme {
            if let location=recipe.theme {return location}
            let species=Set(recipe.actors.map(\.name))
            if !species.isDisjoint(with:["fish","shell","whale","boat"]) {return .sea}
            if !species.isDisjoint(with:["rocket","planet","moon","star","robot"]) {return .space}
            if !species.isDisjoint(with:["fox","leaf","tree","apple","mushroom"]) {return .woods}
            return .dusk
        }
        private var spots:[Point] {
            let p:[Point]
            switch recipe.actors.count {
            case 1:p=[Point(50,53)]
            case 2:p=[Point(24,38),Point(76,64)]
            case 3:p=[Point(22,68),Point(50,29),Point(78,68)]
            case 4:p=[Point(24,27),Point(76,27),Point(76,72),Point(24,72)]
            default:p=[Point(20,28),Point(50,28),Point(80,28),Point(66,72),Point(34,72)]
            }
            return p.indices.map { i in
                let q=p[(i+round)%p.count]
                let x=q.x+[0,3,-3,1][round]
                let y=round>=2 && p.count>1 ? 100-q.y : q.y
                return Point(x,y+[0,-1,2,3][round])
            }
        }
        private func id(_ index:Int)->String {index==recipe.lead ? "hero" : "p\(index)"}

        private var scenery:(put:String,draw:[String])? {
            let anchors=[Point(19,20),Point(50,20),Point(17,round>=2 ? 73 : 27),Point(50,48)]
            guard recipe.actors.count<=anchors.count else {return nil}
            let p=anchors[recipe.actors.count-1]
            let motifs:[String]
            switch theme {
            case .sea: motifs=["oval B4F0ED 43 61 26 26","oval 65CDCF 43 61 21 21","oval F5FFFB 35 52 5 5","oval C8F5F2 70 23 9 9"]
            case .woods: motifs=["poly 3E806A 50 2 79 41 66 41 93 89 8 89 34 41 20 41","poly 72BF84 50 2 50 89 8 89 34 41 20 41","rect 3E806A 44 89 12 10"]
            case .dusk: motifs=["oval F9C59E 51 51 41 25","oval FFD8BE 37 41 19 20","oval FFD8BE 60 40 18 17"]
            case .night,.space: motifs=["poly FFE8A7 38 6 45 36 70 43 46 51 38 80 30 51 6 43 30 36","oval FFE8A7 80 77 5 5","oval FFFBDE 73 20 8 8"]
            }
            return ("put glow ✨ \(p.xy) 21 still",motifs.map{"draw glow "+$0})
        }

        private func instruction(_ m:Move,labels:[String])->String {
            let label=labels[m.actor]
            if let b=m.alternative { return "Tap the \(label) or the \(labels[b])." }
            switch m.verb {
            case .tap:return "Tap the \(label)."
            case .drag(let t):return "Drag the \(label) to the \(labels[t])."
            case .swipe(let d):return "Swipe the \(label) \(d)."
            case .paint(let c):return "Tap the \(label) to paint it \(c)."
            }
        }
        private func score(_ step:Int,_ actor:Int,finish:Bool)->String {
            let key=[60,62,65,67][round]
            if finish {return "chord 420 \(key) \(key+4) \(key+7)"}
            let note=key+[0,2,4,7,9,12][(actor+step)%6]
            return "melody 120 \(note) \(note+3)"
        }

        private func rules() -> [String] {
            var anchors=spots, position=anchors, labels=recipe.actors.map(\.label)
            let moves=recipe.moves
            var lines=["var beat 0","say "+instruction(moves[0],labels:labels)]
            for (i,m) in moves.enumerated() {
                let end=i==moves.count-1
                for a in [m.actor,m.alternative].compactMap({$0}) {
                    let who=id(a), p=position[a]
                    var event="tap \(who)"
                    var actions=[String]()
                    switch m.verb {
                    case .drag(let t):
                        let other=id(t)
                        event="drop \(who) \(other)"
                        actions += ["arc \(who) \(position[t].xy) 14 560","spring \(other) \(p.xy) 620"]
                        position.swapAt(a,t)
                        anchors.swapAt(a,t)
                    case .tap:
                        if recipe.actors[a].sprite.character {
                            actions.append("arc \(who) \(p.xy) \(min(12,p.y-14)) 410")
                        } else if recipe.actors[a].name=="bell" {
                            actions.append("shake \(who) 4 380")
                        } else {
                            actions.append("spin \(who) \((i+a+round)%2==0 ? 1 : -1) 480")
                        }
                    case .swipe(let dir):
                        event="swipe \(who) \(dir)"
                        let horizontal=dir=="left" || dir=="right"
                        let sign=dir=="left" || dir=="up" ? -1 : 1
                        let anchor=anchors[a]
                        let dest=horizontal ? Point(anchor.x+sign*5,p.y) : Point(p.x,anchor.y+sign*7)
                        if dest.x==p.x && dest.y==p.y {
                            actions.append(horizontal ? "spin \(who) \(sign) 450" : "arc \(who) \(p.xy) 5 360")
                        } else {
                            actions.append("spring \(who) \(dest.xy) 570")
                            position[a]=dest
                        }
                    case .paint(let color):
                        let piece=recipe.actors[a]
                        for layer in piece.sprite.tinted {
                            actions.append("paint \(who) \(layer) \(colors[color]!)")
                        }
                        actions.append("arc \(who) \(p.xy) 5 330")
                        labels[a]=color+" "+piece.name
                    }
                    actions.append(score(i,a,finish:end))
                    if end {actions += ["say You did it!","win"]}
                    else {actions += ["add beat 1","say "+instruction(moves[i+1],labels:labels)]}
                    lines.append("on \(event) if beat = \(i) -> "+actions.joined(separator:"; "))
                }
            }
            return lines
        }

        func page(_ word:String) throws -> StudioManuscript.Page {
            let positions=spots
            let size=[37,36,33,31,29][recipe.actors.count-1]
            let actors=recipe.actors
            var scene=["scene "+theme.skies[round]], art=[String]()
            for (index,actor) in actors.enumerated() {
                let name=id(index)
                scene.append("put \(name) \(actor.sprite.icon) \(positions[index].xy) \(size) still")
                art += actor.sprite.layers.map { "draw \(name) "+$0.replacingOccurrences(of:"@",with:actor.fill) }
            }
            let events=rules()
            var lines=scene+art+events
            // Optional scenery never crowds out a requested control or rule.
            if let ornament=scenery {
                let rich=scene+[ornament.put]+art+ornament.draw+events
                if rich.count<=80 && art.count+ornament.draw.count<=48 && rich.joined(separator:"\n").utf16.count<=3200 {
                    lines=rich
                }
            }
            let script=lines.joined(separator:"\n")
            guard script.utf16.count<=3200, lines.count<=80, art.count<=48 else {
                throw Issue("This round needs too many details. Try fewer objects or moves.")
            }
            let subject="The "+actors[recipe.lead].name
            let linesForWord=[
                "\(subject) finds the word “\(word)” on a tiny map.",
                "A trail of lights spells “\(word)” for the \(actors[recipe.lead].name).",
                "\(subject) follows a sign that reads “\(word)”.",
                "The last little flag says “\(word)”."
            ]
            return .init(text:linesForWord[round],script:script)
        }
    }

    private static let aliases=[
        "rabbit":"bunny","hare":"bunny","kitty":"cat","kitten":"cat","puppy":"dog","puppydog":"dog",
        "spaceship":"rocket","dinosaur":"dino","fishy":"fish","teddy":"bear","froggy":"frog",
        "seashell":"shell","automobile":"car","sailboat":"boat","saturn":"planet","sunshine":"sun"
    ]
    private static let colors=[
        "red":"F54D62","blue":"328AFF","green":"45CC72","yellow":"FFD34B","gold":"FFBD26","teal":"29C7BC",
        "purple":"AE72F9","pink":"FF89C6","orange":"FF934C","white":"FFFBE9","brown":"B8784A",
        "black":"394866","gray":"A6B1C7","coral":"FF756C","mint":"88F3B6","turquoise":"47E1D8"
    ]

    // Each part lives in its own 0...100 coordinate system. A repeated
    // primary fill shares the paint action. Details stay intact on recolor.
    private struct Sprite {
        let icon:String
        let fill:String
        let character:Bool
        let layers:[String]
        var tinted:[Int] {layers.indices.filter { layers[$0].contains("@") }.map{$0+1}}
        init(_ icon:String,_ fill:String,_ shapes:[String],eyes:Int?=nil,character:Bool=false) {
            self.icon=icon
            self.fill=fill
            self.character=character
            var parts=shapes
            if let y=eyes {
                parts += ["oval 182843 37 \(y) 4 6","oval 182843 63 \(y) 4 6",
                          "poly 182843 44 \(y+6) 56 \(y+6) 50 \(y+12)"]
            }
            self.layers=parts
        }
    }

    private static let sprites:[String:Sprite] = {
        var art=[String:Sprite]()
        let cheek=["oval FF9FA9 22 67 7 4","oval FF9FA9 78 67 7 4"]
        let muzzle=["oval FFF1D5 50 70 23 17","oval 362849 50 66 6 4"]
        art["bunny"]=Sprite("🐰","FFF4E8",[
            "oval @ 30 32 13 30","oval @ 70 32 13 30","oval FF9CB1 30 28 6 18","oval FF9CB1 70 28 6 18",
            "oval @ 50 64 43 32","oval FFACB1 50 73 11 8"
        ],eyes:60,character:true)
        art["cat"]=Sprite("🐱","FFBB69",[
            "poly @ 12 9 42 32 58 32 88 9 93 60 8 60","oval @ 50 58 43 34",
            "poly FF9DAE 19 20 32 32 18 35","poly FF9DAE 81 20 68 32 82 35"
        ]+cheek,eyes:55,character:true)
        art["dog"]=Sprite("🐶","F5B678",[
            "oval @ 50 55 40 38","oval A35C45 17 47 13 32","oval A35C45 83 47 13 32",
            "oval FFF1D5 50 71 22 15","oval F78D9F 50 84 6 9"
        ],eyes:53,character:true)
        art["fox"]=Sprite("🦊","FF8748",[
            "poly @ 9 4 43 30 57 30 91 4 95 63 50 96 5 63","oval @ 50 51 43 31",
            "poly FFF1D5 5 61 22 57 50 72 78 57 95 61 50 96","oval 282141 50 76 7 4"
        ],eyes:51,character:true)
        art["bear"]=Sprite("🐻","CE8657",[
            "oval @ 21 26 17 17","oval @ 79 26 17 17","oval @ 50 57 43 37"
        ]+muzzle,eyes:53,character:true)
        art["mouse"]=Sprite("🐭","BDA7E9",[
            "oval @ 24 28 23 23","oval @ 76 28 23 23","oval F5A8C3 24 28 15 15",
            "oval F5A8C3 76 28 15 15","oval @ 50 60 35 34","oval E37290 50 75 6 4"
        ],eyes:59,character:true)
        art["frog"]=Sprite("🐸","74DA77",[
            "oval @ 30 36 18 20","oval @ 70 36 18 20","oval @ 50 58 47 33","oval DAFDB9 50 76 32 13"
        ]+cheek,eyes:43,character:true)
        art["dragon"]=Sprite("🐲","53CDB8",[
            "poly FFC653 15 39 6 5 36 26 66 26 94 5 85 39","oval @ 50 51 42 35",
            "oval A5F0C4 50 73 35 21","oval 348977 36 69 3 4","oval 348977 64 69 3 4",
            "poly FFF7D8 55 82 64 81 60 91"
        ],eyes:43,character:true)
        art["dino"]=Sprite("🦕","7AD76E",[
            "poly FFBA53 15 42 17 14 35 23 49 3 64 23 82 14 85 42","oval @ 50 52 45 35",
            "oval E2F8B0 50 74 37 19","oval 5E9B57 37 72 3 3","oval 5E9B57 63 72 3 3"
        ],eyes:44,character:true)
        art["bird"]=Sprite("🐦","48B5F8",[
            "oval @ 50 53 37 40","oval 80DBFD 18 58 15 12","oval 80DBFD 82 58 15 12",
            "oval E8FFFF 50 71 21 16","poly FFBA31 38 56 50 48 62 56 50 64"
        ],eyes:41,character:true)
        art["bee"]=Sprite("🐝","FFD23D",[
            "oval E5FCFF 30 28 22 18","oval E5FCFF 70 28 22 18","oval @ 50 58 45 33",
            "oval 5F3F42 24 56 7 22","oval 5F3F42 76 56 7 22"
        ],eyes:53,character:true)
        art["robot"]=Sprite("🤖","8DC8FF",[
            "rect FFE09A 47 11 6 21","oval FF6359 50 12 9 9","rect @ 9 27 82 58",
            "oval @ 50 80 41 14","rect E4FCFF 19 36 62 39","rect FFCC59 22 80 12 6"
        ],eyes:49,character:true)
        art["fish"]=Sprite("🐠","FF9850",[
            "poly @ 41 49 3 21 7 50 3 79","poly @ 30 34 43 11 76 31",
            "oval @ 57 52 41 30","oval FFF3D5 64 65 21 12","oval FFCA61 33 57 14 8"
        ],eyes:45,character:true)
        art["whale"]=Sprite("🐳","4EB0FF",[
            "poly @ 34 69 12 69 1 38 16 44 18 26 27 36 21 53","oval @ 58 56 40 32",
            "oval CDF8FE 61 74 29 13","oval BDEBFA 44 13 4 10","oval BDEBFA 56 14 4 7"
        ],eyes:54,character:true)
        art["rocket"]=Sprite("🚀","FF664E",[
            "poly @ 37 53 13 83 38 76","poly @ 64 53 87 83 62 76",
            "poly FFC64A 39 75 50 100 61 75","oval FFF5E6 50 46 23 38",
            "poly @ 30 30 50 3 70 30","oval 355D8B 50 49 13 13","oval 7AE0F5 50 49 9 9","oval FFFFFF 47 45 3 3"
        ],character:true)
        art["boat"]=Sprite("⛵","FF675D",[
            "rect 573E52 47 10 5 64","poly FFFCE2 10 59 45 12 45 59","poly @ 55 17 85 59 55 59",
            "poly @ 4 64 96 64 76 87 24 87","rect FFDA53 33 72 35 5","oval 85E7F4 50 91 43 4"
        ],character:true)
        art["car"]=Sprite("🚗","FF6359",[
            "oval @ 50 46 34 28","oval C7EEFF 50 44 27 19","oval @ 50 61 48 21","rect @ 46 25 7 25",
            "oval 263458 27 77 12 12","oval 263458 73 77 12 12","oval E6F9FF 27 77 6 6","oval E6F9FF 73 77 6 6",
            "oval FFF174 89 59 5 5"
        ],character:true)
        art["star"]=Sprite("⭐","FFD04C",[
            "poly @ 50 2 65 33 98 39 74 62 80 95 50 79 20 95 26 62",
            "poly @ 2 39 37 33 50 2 50 69 26 62","oval FFE994 49 55 22 22"
        ],eyes:51)
        art["moon"]=Sprite("🌙","FFDD84",[
            "oval @ 50 49 44 44","oval F9CA68 27 26 7 7","oval F9CA68 40 19 4 4","oval F9CA68 72 75 9 7",
            "oval FFF5D7 21 42 4 7","oval F9CA68 30 73 6 4"
        ],eyes:48)
        art["sun"]=Sprite("🌞","FFC83F",[
            "poly @ 50 1 60 34 99 50 60 63 50 99 40 63 1 50 40 34",
            "poly @ 14 13 50 32 86 13 68 50 86 87 50 68 14 87 32 50","oval @ 50 50 32 32",
            "oval FFE486 50 50 25 25"
        ],eyes:47)
        art["cloud"]=Sprite("☁️","FFFEF4",[
            "oval @ 23 60 22 19","oval @ 45 44 26 28","oval @ 72 49 20 20","oval @ 72 61 27 18",
            "rect @ 23 49 50 30"
        ],eyes:52)
        art["planet"]=Sprite("🪐","DA88F8",[
            "oval @ 50 50 35 35","oval F9BEEC 39 31 11 6",
            "poly FFD46D 1 67 14 56 12 63 89 34 87 30 99 32 93 42 10 73",
            "oval FFE9A4 80 16 5 5","oval FFF5E0 21 84 3 3"
        ])
        art["shell"]=Sprite("🐚","FF99BC",[
            "oval @ 50 47 45 32","poly @ 6 52 94 52 65 86 35 86","oval @ 50 84 18 7",
            "poly FFF2E4 23 28 29 26 43 72","poly FFF2E4 47 19 53 19 50 62","poly FFF2E4 72 27 77 30 58 70"
        ])
        art["apple"]=Sprite("🍎","FA5F5A",[
            "rect 67432F 45 10 7 29","oval 74D769 62 16 15 8","oval @ 34 58 30 35","oval @ 66 58 30 35",
            "oval FFA48A 21 47 5 9"
        ],eyes:54)
        art["carrot"]=Sprite("🥕","FF8C39",[
            "poly 5DCE73 40 37 19 9 43 15 51 1 59 15 80 9 62 37",
            "poly @ 25 43 75 43 50 99","oval @ 50 39 26 14","rect FFD67E 34 47 21 5","rect FFD67E 49 62 10 4"
        ])
        art["mushroom"]=Sprite("🍄","F85760",[
            "oval FFECCA 50 66 25 29","oval @ 50 36 46 29","oval FFFCEE 27 36 8 8",
            "oval FFFCEE 52 23 11 9","oval FFFCEE 76 42 7 6"
        ],eyes:73)
        art["leaf"]=Sprite("🍃","62D875",[
            "poly @ 13 83 15 43 39 16 95 6 85 52 57 76","poly 33845D 7 93 75 24 12 98",
            "poly A9ED74 25 61 27 43 55 22"
        ])
        art["flower"]=Sprite("🌻","FC7CB9",[
            "oval @ 50 23 22 22","oval @ 24 43 23 22","oval @ 76 43 23 22","oval @ 33 74 23 22",
            "oval @ 67 74 23 22","oval FFDE71 50 50 23 23"
        ],eyes:46)
        art["tree"]=Sprite("🌳","5ECB83",[
            "rect 905734 42 40 16 55","oval @ 26 48 24 21","oval @ 74 48 24 21","oval @ 50 34 31 30",
            "oval 9EE684 33 28 9 6","oval 9EE684 18 48 7 5"
        ])
        art["heart"]=Sprite("❤️","FF5E84",[
            "oval @ 29 36 26 26","oval @ 71 36 26 26","poly @ 6 48 94 48 50 95"
        ],eyes:43)
        art["key"]=Sprite("🔑","FFDE65",[
            "oval @ 30 39 24 24","oval 61475F 30 39 11 11","rect @ 46 34 50 12",
            "rect @ 82 43 11 19","rect @ 63 43 10 12","oval FFF4BE 25 23 9 4"
        ])
        art["ball"]=Sprite("⚽","FA6053",[
            "oval @ 50 50 43 43","poly FFFFF1 21 16 37 9 67 89 52 93","poly FFD864 10 36 17 23 87 72 78 83",
            "oval FFF7E4 30 26 8 5","oval 306AB2 73 52 10 10"
        ])
        art["bell"]=Sprite("🔔","FFBE40",[
            "oval FFE186 50 20 11 13","oval 57374C 50 80 10 12","oval @ 50 49 28 33",
            "poly @ 23 45 77 45 90 77 10 77","oval FFEAA6 50 76 41 6","oval FFF0AD 38 37 6 10"
        ])
        art["drum"]=Sprite("🥁","F36E79",[
            "rect @ 10 30 80 47","oval @ 50 77 40 13","rect FFD978 28 39 6 42","rect FFD978 66 39 6 42",
            "oval FFD978 50 30 42 16","oval FFF1D0 50 29 36 11","oval F3D188 50 31 13 4"
        ])
        return art
    }()
}
#endif
