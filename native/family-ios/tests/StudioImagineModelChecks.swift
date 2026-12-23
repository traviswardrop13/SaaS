import Foundation
import JavaScriptCore
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

@main struct StudioImagineModelChecks {
    typealias M = StudioImagineModel
    struct Plan: Codable, Equatable {
        var hero, friend, object, setting, color: String
        var difficulty: Int
        var music: Bool
        var actions: [String]
        var plot, kind, sound: String
    }
    enum Fake: Error { case transport }
    static func json<T: Encodable>(_ value:T) throws -> String {
        String(decoding:try JSONEncoder().encode(value),as:UTF8.self)
    }
    static let made = ["decision":"apply","hero":"trex","friend":"robot","object":"cupcake",
                       "setting":"space","kind":"game","color":"teal","difficulty":"medium",
                       "music":"on","plot":"race","round1":"drag","round2":"tap","round3":"swipe","round4":"paint"]
    static func edit(_ patch:[String:String]) -> [String:String] {
        var changes=made.mapValues{ _ in "keep" }
        changes["decision"]="apply"
        return changes.merging(patch){ _,change in change }
    }
    static func ask(_ response:[String:String], _ prior:String?, _ sound:String = "R",
                    _ message:String = "Please create a dinosaur space adventure", verdict:String = "accept") async throws -> Plan {
        let answer=try await M.perform(message,planJSON:prior,sound:sound,propose:{ input in
            precondition(input.contains(message))
            precondition(!input.contains("\"sound\""))
            return try json(response)
        },check:{ prompt in
            precondition(prompt.contains(message))
            precondition(prompt.contains("\"after\""))
            precondition(!prompt.contains("\"sound\""))
            return try json(["verdict":verdict])
        })
        return try JSONDecoder().decode(Plan.self,from:Data(answer.utf8))
    }
    static func refuse(_ job:() async throws -> Plan) async {
        do { _=try await job(); fatalError("Unexpected acceptance") }
        catch let error as M.Issue {
            precondition(!error.localizedDescription.contains("private-token"))
        } catch { fatalError("Error escaped the local boundary") }
    }
    static func live() async {
        guard M.available else {
            print("SKIP Apple Intelligence is not available on this Mac")
            exit(77)
        }
        func require(_ condition: Bool, _ label: String) {
            if !condition {
                print("FAIL on-device " + label)
                exit(1)
            }
        }
        func perform(_ message: String, _ prior: Plan?) async throws -> Plan {
            let result=try await M.revise(message,planJSON:prior.map(json),sound:"R")
            return try JSONDecoder().decode(Plan.self,from:Data(result.utf8))
        }
        do {
            var expected=try await perform("Make a game in space. The hero is a dinosaur, its friend is a robot and the prize is a cupcake.",nil)
            require(expected.kind=="game" && expected.setting=="space" && ["trex","triceratops"].contains(expected.hero)
                    && expected.friend=="robot" && expected.object=="cupcake" && expected.sound=="R","initial game")
            let gesture=expected.actions[1]=="tap" ? "swipe":"tap"
            let changed=try await perform("Make round two a "+gesture,expected)
            expected.actions[1]=gesture
            require(changed==expected,"isolated round edit")
            let story=try await perform("Turn this into a mystery book and keep the characters and setting.",changed)
            expected.kind="book"
            expected.plot="mystery"
            require(story==expected,"game to book conversion")
            print("PASS live Apple writing, isolated round edit and mystery conversion")
        } catch {
            print("FAIL Apple did not complete all three fictional requests")
            exit(1)
        }
    }
    static func checkFamilyRequests(_ catalog:URL) throws {
        let context = JSContext()!
        context.evaluateScript("var window = {};")
        for file in ["StudioScript", "StudioOriginal", "StudioImagine"] {
            let source = catalog.deletingLastPathComponent().appendingPathComponent(file+".txt")
            context.evaluateScript(try String(contentsOf:source, encoding:.utf8))
            precondition(context.exception == nil)
        }
        let compiler = context.objectForKeyedSubscript("window")!.objectForKeyedSubscript("SonaImagine")!
        let bank = try JSONSerialization.jsonObject(with:Data(contentsOf:catalog))
        compiler.invokeMethod("configure",withArguments:[bank])
        func compile(_ text:String, _ kind:String, _ hints:[String:String]) {
            // Mirror the first-turn format override in StudioImagineAccess.
            let parsed = compiler.invokeMethod("interpret",withArguments:[text,NSNull(),"R",hints])
            guard var plan = parsed?.toDictionary()?["plan"] as? [String:Any] else { fatalError(text) }
            plan["kind"] = kind
            let result = compiler.invokeMethod("render",withArguments:[plan,NSNull()])
            guard let project = result?.toDictionary()?["project"] as? [String:Any],
                  let manuscript = project["manuscript"] as? [String:Any],
                  let pages = manuscript["pages"] as? [[String:Any]] else { fatalError(text) }
            precondition(project["kind"] as? String == kind && project["sound"] as? String == "R")
            precondition(pages.count == (kind == "book" ? 6 : 4))
        }
        // Exercise the human wording as entered at Create, before the scene compiler
        // fills in the rest of the cast. All outputs must be controlled identifiers.
        let requests: [(String, [String:String])] = [
            ("Make a game about animals", ["hero":"puppy"]),
            ("Make a bedtime book about zoo animals", ["hero":"elephant"]),
            ("My toddler loves farm animals", ["hero":"horse","setting":"farm"]),
            ("A tiny sea creature lost its way", ["hero":"turtle","setting":"ocean","plot":"mystery"]),
            ("Match ocean animals at the beach", ["hero":"whale","setting":"ocean","move":"drag"]),
            ("Rescue a pet at an animal shelter", ["hero":"puppy","plot":"rescue"]),
            ("Have a dance party with a fire-truck", ["hero":"fireengine","plot":"party"]),
            ("Make an outer space race for a dinosaur", ["hero":"trex","setting":"space","plot":"race"]),
            ("A treasure hunt in a royal castle", ["hero":"treasure","plot":"mystery","setting":"castle"]),
            ("Let my little one draw a butterfly", ["move":"paint","hero":"butterfly"]),
            ("A space explorer finds a lost toy", ["hero":"astronaut","setting":"space","plot":"mystery"])
        ]
        for (text, expected) in requests {
            for kind in ["game", "book"] {
                let got = M.assist(text,kind:kind)
                for (key,value) in expected {
                    let target: String? = kind == "book" && key == "move" ? nil : value
                    guard got[key] == target else {
                        print("FAIL \(kind): \(text) expected \(key)=\(target ?? "nil") got \(got)")
                        exit(1)
                    }
                }
                precondition(Set(got.keys).isSubset(of:["hero","setting","move","plot"]))
                compile(text,kind,got)
            }
        }
        for blocked in ["Please skip the zoo animals", "Don’t add farm animals", "No pets, please",
                        "A puppy instead of a kitten", "Avoid forest animals", "Leave out the aquarium"] {
            precondition(M.assist(blocked,kind:"game").isEmpty)
        }
        for unsupported in ["I love giraffes","A book with a polar bear","A tale about zebras",
                            "Animal friends with a penguin","A story about dolphins","A bunny and a bear"] {
            precondition(M.assist(unsupported,kind:"book")["hero"] == nil)
        }
        precondition(M.assist("A beagle and a tabby at the animal shelter",kind:"book")["hero"] == nil)
        precondition(M.assist("An astronaut plays with animals",kind:"book")["hero"] == "astronaut")
        precondition(M.assist("An astronaut and a fire engine",kind:"game")["hero"] == nil)
        precondition(M.assist("A pet seal",kind:"game")["hero"] == nil)
        precondition(M.assist("A zoo animal or a farm animal",kind:"book")["hero"] == nil)
        precondition(M.assist("A book for my preschooler",kind:"book").isEmpty)
        print("PASS \(requests.count * 2) family requests through the game and book compiler, exclusions and unsupported species")
    }
    static func main() async throws {
        if CommandLine.arguments.contains("--live") { await live(); return }
        let path = URL(fileURLWithPath:CommandLine.arguments[1])
        try checkFamilyRequests(path)
        let hints = M.assist("A humpback gliding across the waves", kind:"game")
        precondition(hints["hero"] == "whale" && hints["setting"] == "ocean" && hints["move"] == "swipe")
        precondition(M.assist("A humpback gliding across the waves",kind:"book")["move"] == nil)
        precondition(M.assist("No beagles in this one",kind:"game").isEmpty)
        precondition(M.assist("A beagle or a tabby",kind:"book")["hero"] == nil)
        precondition(M.assist(String(repeating:"beagle ",count:100),kind:"book").isEmpty)
        precondition(M.assist("Hunt for fossils",kind:"invalid").isEmpty)
        print("PASS on-device intent hints, ambiguous requests and exclusions")
        // Keep the first words out of the direct vocabulary. Only require an
        // inference where this OS version has a sufficiently close neighbor.
        if let english = NLEmbedding.wordEmbedding(for:.english) {
            let unseen = [("woodlands","woodland","A walk through the woodlands","setting","forest"),
                          ("glaciers","glacier","An adventure among glaciers","setting","snow"),
                          ("blizzards","blizzard","A story about blizzards","setting","snow"),
                          ("retrievers","retriever","My kid loves retrievers","hero","puppy")]
            var verified = 0
            for (word,neighbor,example,slot,value) in unseen
                where english.contains(word) && english.contains(neighbor)
                    && english.distance(between:word,and:neighbor) < (slot == "hero" ? 0.65 : 0.75) {
                precondition(M.assist(example,kind:"book")[slot] == value,example)
                verified += 1
            }
            print("PASS \(verified) held-out phrases with real English word vectors")
        }
        #if canImport(FoundationModels)
        if #available(macOS 26,iOS 26,*) {
            _=try M.schema(revision:false)
            _=try M.schema(revision:true)
            _=try M.reviewSchema()
            print("PASS constructed Apple schemas for creation, follow-ups and independent review")
        }
        #endif
        let catalog=try JSONSerialization.jsonObject(with:Data(contentsOf:path)) as! [String:Any]
        let sounds=(catalog["words"] as! [String:Any]).keys.sorted()
        for sound in sounds {
            let created=try await ask(made,nil,sound)
            let expected=Plan(hero:"trex",friend:"robot",object:"cupcake",setting:"space",color:"29BAB2",
                              difficulty:2,music:true,actions:["drag","tap","swipe","paint"],plot:"race",kind:"game",sound:sound)
            precondition(created==expected)
            var hot=created
            hot.color="54ABCE"
            let saved=try json(hot)
            for (index,word) in ["one","two","three","four"].enumerated() {
                let move = hot.actions[index]=="swipe" ? "tap" : "swipe"
                let next=try await ask(edit(["round\(index+1)":move]),saved,sound,"Make round \(word) a \(move)")
                var changed=hot
                changed.actions[index]=move
                precondition(next==changed)
            }
            let story=try await ask(edit(["kind":"book","plot":"mystery"]),saved,sound,"Turn it into a mystery book")
            hot.kind="book";hot.plot="mystery"
            precondition(story==hot)
            let painted=try await ask(edit(["color":"purple","setting":"ocean"]),json(story),sound,"Under water with a purple dinosaur")
            hot.color="9B65EC";hot.setting="ocean"
            precondition(painted==hot)
            let quiet=try await ask(edit(["kind":"game","music":"off","difficulty":"easy"]),json(painted),sound,"Back to a quiet easy game")
            hot.kind="game";hot.music=false;hot.difficulty=1
            precondition(quiet==hot)
        }
        print("PASS \(sounds.count) sounds, isolated round edits, color, setting, conversions and history")
        let saved=try json(try await ask(made,nil))
        for (color,hex) in ["natural":"","red":"EF5654","orange":"FA9038","yellow":"FFD151",
                            "green":"52BA6A","blue":"3986ED","purple":"9B65EC","pink":"FF7DAF",
                            "navy":"2F477C","golden":"FBC437","mint":"6ADBAD","violet":"8955D7",
                            "turquoise":"27CFCA","coral":"FF786C","white":"FFF9EB","black":"35314B"] {
            let changed=try await ask(edit(["color":color]),saved,"R","Change the hero to "+color)
            precondition(changed.color==hex)
        }
        print("PASS named palette, custom RGB retention and original color restoration")
        for (field,value) in [("hero","robot"),("object","launch"),("setting","private-token"),("music","true"),
                              ("plot","private-token"),("round3","shoot"),("color","private-token"),("difficulty","4"),
                              ("decision","unsafe"),("decision","unsupported"),("sound","P"),("extra","private-token")] {
            await refuse{try await ask(edit([field:value]),saved)}
        }
        await refuse{try await ask(edit([:]),saved)}
        await refuse{try await ask(edit(["setting":"farm"]),nil)}
        await refuse{try await ask(edit(["setting":"farm"]),saved,"P")}
        await refuse{try await ask(edit(["setting":"farm"]),saved,"R","Switch settings",verdict:"reject")}
        await refuse{try await ask(edit(["setting":"farm"]),saved,"R","Switch settings",verdict:"private-token")}
        await refuse{try await ask(edit(["round3":"tap"]),saved,"R","Make round two a swipe")}
        await refuse{try await ask(edit(["round2":"swipe","setting":"farm"]),saved,"R","Make round two a swipe")}
        await refuse{try await ask(edit(["round2":"drag"]),saved,"R","Make the second round a swipe")}
        await refuse{try await ask(made,nil,"A")}
        await refuse{try await ask(made,nil,"R",String(repeating:"a",count:601))}
        await refuse{try await ask(made,nil,"R","   ")}
        await refuse{try await ask(made,nil,"R","private-token@example.org")}
        await refuse{try await ask(made,String(saved.dropLast())+",\"private\":\"private-token\"}")}
        for invalid in ["not-json","{\"private-token\":true}",String(repeating:"a",count:8192)] {
            do {
                _=try await M.perform("A dragon",planJSON:nil,sound:"R",propose:{_ in invalid},check:{_ in fatalError("No review expected")})
                fatalError("Malformed proposal was accepted")
            } catch let issue as M.Issue { precondition(!issue.localizedDescription.contains("private-token")) }
        }
        do {
            _=try await M.perform("A dragon",planJSON:nil,sound:"R",propose:{_ in throw Fake.transport},check:{_ in fatalError()})
            fatalError("Provider error accepted")
        } catch is M.Issue {}
        let stopped=Task {
            try await M.perform("A dragon",planJSON:nil,sound:"R",propose:{ _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return try json(made)
            },check:{_ in fatalError("Should not review after cancellation")})
        }
        do { _=try await stopped.value; fatalError("Cancelled author returned a value") }
        catch is CancellationError {}
        print("PASS failed review, malformed patches, drift, stale sound, privacy bounds and cancellation")
    }
}
