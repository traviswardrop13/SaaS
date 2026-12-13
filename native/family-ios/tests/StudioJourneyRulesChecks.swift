import Foundation

@main enum StudioJourneyRulesChecks {
    typealias Game = StudioJourneyRules
    typealias VM = StudioOriginal

    static func bad(_ recipe: String, sound: String = "R") {
        do {
            _ = try Game.build(recipe, sound:sound)
            fatalError("Unexpectedly accepted \(recipe)")
        } catch {
            precondition(!error.localizedDescription.isEmpty)
            precondition(!error.localizedDescription.contains("Laura"))
        }
    }

    @discardableResult static func check(_ recipe:String, sound:String="R", count:Int?=nil) throws -> StudioActivity {
        let game = try Game.build(recipe, sound:sound)
        precondition(game.isOriginal && game.isValid && game.kind=="game" && game.steps.count==4)
        precondition(game.steps.map(\.word) == StudioCatalog.shared.words[sound]!.prefix(4).map(\.word))
        precondition(Set(game.steps.map(\.script)).count==4)
        let bytes = try JSONEncoder().encode(game)
        let restored = try JSONDecoder().decode(StudioActivity.self,from:bytes)
        precondition(restored==game && restored.isValid && bytes.count < 32768)
        for page in game.steps {
            let script=page.script!
            precondition(script.utf16.count <= 3200 && script.split(separator:"\n").count<=80)
            var state = VM.start(script,book:false)!
            precondition(state.actors.contains { $0.id=="hero" && $0.art != nil })
            var turn = 0
            while !state.won {
                let moves = VM.events(script,state:state)
                precondition(moves.count==1 || moves.count==2)
                let hint=VM.hint(script,state:state)!
                precondition(moves.contains(hint))
                for move in moves {
                    let next=VM.act(script,state:state,event:move)!
                    precondition(next.motion?.isEmpty==false && next.music?.notes.isEmpty==false)
                    precondition(next.won || VM.hint(script,state:next) != nil)
                    for a in next.actors {
                        precondition((12...88).contains(a.x) && (16...84).contains(a.y))
                        for b in next.actors where a.id != b.id {
                            precondition(hypot((a.x-b.x)*4/3,a.y-b.y)>=21,"\(recipe) at \(a.id) and \(b.id)")
                        }
                    }
                }
                turn+=1
                precondition(turn<=8)
                state=VM.act(script,state:state,event:hint)!
            }
            if let count {precondition(turn==count)}
        }
        return game
    }

    static func main() throws {
        let first="Tap the star twice, drag the bunny to the moon, then swipe the bunny up."
        let a=try check(first,count:4)
        for step in a.steps {
            let script=step.script!
            var s=VM.start(script,book:false)!
            precondition(s.actors.contains { $0.id=="hero" && $0.icon=="🐰" })
            for (type,icon,to) in [("tap","⭐",""),("tap","⭐",""),("drop","🐰","🌙"),("swipe","🐰","up")] {
                let e=VM.hint(script,state:s)!
                precondition(e.type==type && s.actors.first { $0.id==e.id }?.icon==icon)
                if type=="drop" {
                    precondition(s.actors.first { $0.id==e.target }?.icon==to)
                } else {precondition(e.target==to)}
                s=VM.act(script,state:s,event:e)!
            }
            precondition(s.won)
        }
        let altered=try check("Swipe the bunny up, drag it to the moon and tap the star twice.",count:4)
        precondition(altered.steps != a.steps)
        let independent=try check("In space, tap the red star or the blue star, then drag the rocket to the moon.",count:2)
        for step in independent.steps {
            let s=VM.start(step.script!,book:false)!
            let choices=VM.events(step.script!,state:s)
            precondition(choices.count==2 && choices[0].id != choices[1].id)
            let stars=s.actors.filter { $0.icon=="⭐" }
            precondition(stars.count==2 && stars[0].art != stars[1].art)
        }
        let painted=try check("Paint the bunny purple, then swipe the bunny up.",count:2)
        let repaints=["Paint the bunny purple, then swipe the purple bunny up.",
                      "Paint the red bunny blue, then tap the blue bunny."]
        let named=try check(repaints[0],count:2)
        let blue=try check(repaints[1],count:2)
        let it=try check("Paint the red bunny blue, then tap it.",count:2)
        precondition(named.steps==painted.steps && blue.steps==it.steps)
        bad("Paint the red bunny blue, then tap the green bunny")
        let page=painted.steps[0].script!
        let s=VM.start(page,book:false)!
        let n=VM.act(page,state:s,event:VM.hint(page,state:s)!)!
        precondition(s.actors.first { $0.id=="hero" }?.art != n.actors.first { $0.id=="hero" }?.art)
        let four=try check("Tap the frog | Drag the frog to the leaf | Swipe the frog left | Tap the leaf three times")
        let order=four.steps.map { VM.hint($0.script!,state:VM.start($0.script!,book:false)!)!.type }
        precondition(order==["tap","drop","swipe","tap"])
        try check("Tap the blue bell twice, tap the frog, drag the dragon to the moon, then swipe the dragon down and tap the red star three times.",count:8)
        try check("Tap the frog or the bee, then tap the cat or the dog, then tap the bunny or the cat.")
        for noun in Game.nouns {try check("Tap the "+noun)}
        for example in Game.examples {try check(example)}
        if CommandLine.arguments.count==2 {
            struct Sample:Codable {let idea:String; let activity:StudioActivity}
            let entries = try (Game.examples + Game.nouns.map{"Tap the "+$0} + repaints).map {
                Sample(idea:$0,activity:try Game.build($0,sound:"R"))
            }
            let path=URL(fileURLWithPath:CommandLine.arguments[1])
            try JSONEncoder().encode(entries).write(to:path,options:.withoutOverwriting)
        }
        for sound in StudioCatalog.shared.words.keys {try check(first,sound:sound,count:4)}
        for input in ["","tap","hello","Tap the star and do whatever","tap the rocket 0 times","tap it",
                      "tap the star or the star","tap the moon or the shell, then swipe it up",
                      "tap the red star, tap the blue star, then swipe the star down",
                      "swipe the moon north","swipe up","tap the moon twice forever","tap the moon and",
                      "tap the star; remove the bunny","tap the bunny in the sky tomorrow",
                      "drag the fox to the fox","drag the moon","drag it to the star",
                      "paint the bunny","paint the apple ultraviolet","tap the fox | tap the moon",
                      "tap the dragon then swipe up the school","Tap Laura","tap Laura@example.com",
                      "call me","tap https://example.org","tap the bunny; win","tap the bunny\u{202e}",
                      "tap the fox once then swipe it up for 12 seconds","tap the bell nine times",
                      "tap the star then tap the moon then tap the fish then tap the apple then tap the key then tap the frog",
                      String(repeating:"tap the fox ",count:3000)] {bad(input)}
        bad("Tap the apple",sound:"XX")
        print("PASS local rule compiler, explicit gesture order, colors, choices, custom rounds, all 18 sound banks, unsupported and private input refusal")
    }
}
