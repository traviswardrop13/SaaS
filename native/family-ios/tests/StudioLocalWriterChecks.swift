import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Feed only typed, fictional responses to the device-authoring pipeline.
/// Uses the actual script compiler, player, speech word bank and save format.
@main enum StudioLocalWriterChecks {
    typealias W = StudioJourneyLocalWriter
    typealias A = StudioJourneyAuthor
    typealias G = StudioJourneyGameWriter

    static let pieces = ["bird", "star", "leaf", "shell", "bell", "flower"]
    static let pictures = A.Art(props:(0..<6).map { i in
        A.Art.Prop(layers:(0..<6).map { n in
            A.Art.Layer(shape:.star,color:A.Dye.allCases[n],box:[5,3+i,3,4])
        })
    })

    static func game(_ words: [String]) -> G.Plan {
        let rounds = words.enumerated().map { index, word -> G.Round in
            let moves = (0..<5).map { n -> G.Move in
                let piece = (index+n) % 6
                return .init(verb:.doubleTap,piece:piece,partner:(piece+1)%6,note:n+1)
            }
            return .init(text:"The parade needs \(word).",light:.aurora,moves:moves)
        }
        return .init(title:"Star Parade",pieces:pieces,rounds:rounds)
    }

    static func story(_ words: [String]) -> A.Story {
        let places = ["station","crossing","village","castle","island","picnic"]
        let pages = words.enumerated().map { i, word in
            A.Story.Leaf(text:"A star spells \(word) at the \(places[i]).",object:pieces[i],
                         light:.sunset,place:.woods,pose:.wonder)
        }
        return .init(title:"Star Parade",left:"Through the forest",right:"Across the lake",
                     coat:.honey,accent:.teal,crest:.petals,pages:pages)
    }

    static func play(_ item: StudioActivity, words: [String]) throws {
        let saved = try JSONEncoder().encode(item)
        let new = try JSONDecoder().decode(StudioActivity.self,from:saved)
        precondition(new == item && new.isOriginal && new.isValid)
        let scenes = new.steps + (new.fork?.alternate ?? [])
        precondition(scenes.map(\.word) == words)
        for scene in scenes {
            let script = scene.script!
            precondition(script.utf16.count <= 3200)
            var state = StudioOriginal.start(script,book:item.kind == "book")!
            if item.kind == "book" {
                precondition(state.actors.contains { $0.id == "prop" && $0.art?.count == 6 })
                precondition(StudioOriginal.events(script,state:state).isEmpty)
            } else {
                precondition(state.actors.count == 6 && state.actors.allSatisfy { ($0.art?.count ?? 0) >= 3 })
                for _ in 0..<10 {
                    precondition(!state.won)
                    let move = StudioOriginal.hint(script,state:state)!
                    state = StudioOriginal.act(script,state:state,event:move)!
                }
                precondition(state.won)
            }
        }
    }

    static func checkLongEdit(_ item: StudioActivity, target: StudioOriginalBrief) async throws {
        var input = target
        input.length = 6
        let words = StudioOriginal.words(input)
        let round = game(words).rounds[4]
        var previous = StudioOriginal.manuscript(item)!
        let original = try G.page(round,pieces:pieces,index:4,art:nil)
        previous.pages.append(original)
        previous.pages.append(.init(text:"The \(words[5]) finishes the parade.",script:"="))
        input.previous = previous
        input.pageIndex = 4
        input.idea = "Illustrate the fifth round with more stars."
        precondition(StudioOriginal.validate(input))
        let updated = try await W.revise(input,privateLabel:"Player",write:{ _,_ in
            .game(.init(change:"round",pieces:pieces,round:round))
        },review:{ _ in "SAFE" },illustrate:{ _,_ in pictures })
        let script = updated.steps[4].script!
        precondition(updated.steps[5].script == original.script)
        precondition(script.contains("draw hero ") && StudioOriginal.isSolvable(script))
        precondition(updated.steps.reduce(0) { $0 + $1.script!.utf16.count } <= 16_000)
        print("PASS six-round game respects combined script budget and preserves linked final round")
    }

    static func main() async throws {
        let target = StudioOriginalBrief(kind:"game",sound:"R",length:4,idea:"Turn a forest into a star parade.")
        let large = game(StudioOriginal.words(target))
        let untrimmed = try G.page(large.rounds[1],pieces:pieces,index:1,art:pictures)
        precondition(untrimmed.script.utf16.count > 3200)

        let sounds = StudioCatalog.shared.words.keys.sorted()
        precondition(!sounds.isEmpty)
        for sound in sounds {
            for kind in ["game","book"] {
                var brief = target
                brief.sound = sound
                brief.kind = kind
                let words = StudioOriginal.words(brief)
                var calls: [String] = []
                let output = try await W.fresh(brief,privateLabel:"Fictionalchild",game:{ request in
                    precondition(kind == "game" && request.contains(words[0]))
                    calls.append("game")
                    return game(words)
                },book:{ request in
                    precondition(kind == "book" && request.contains(words[0]))
                    calls.append("book")
                    return story(words)
                },review:{ candidate in
                    precondition(candidate.contains("Star Parade") && !candidate.contains("Fictionalchild"))
                    calls.append("review")
                    return "SAFE"
                },illustrate:{ request in
                    let objects = try JSONDecoder().decode([String].self,from:Data(request.utf8))
                    precondition(objects == pieces)
                    calls.append("art")
                    return pictures
                })
                precondition(calls == [kind,"review","art"])
                try play(output,words:words)

                if sound == "R", kind == "game" {
                    try await checkLongEdit(output, target: target)
                    brief.previous = StudioOriginal.manuscript(output)
                    brief.pageIndex = 1
                    brief.idea = "A new song for the second round."
                    var changed = large.rounds[1]
                    changed.moves[0].note = 7
                    let revision = try await W.revise(brief,privateLabel:"Player",write:{ _,_ in
                        .game(.init(change:"round",pieces:pieces,round:changed))
                    },review:{ _ in "SAFE" },illustrate:{ _,_ in pictures })
                    try play(revision,words:words)
                    for i in 0..<4 { precondition((output.steps[i] == revision.steps[i]) == (i != 1)) }
                    print("PASS raw \(untrimmed.script.utf16.count) character scene reduced to \(revision.steps[1].script!.utf16.count) with all moves")
                }
            }
        }
        for kind in ["book","game"] {
            var brief = target
            brief.kind = kind
            let words = StudioOriginal.words(brief)
            for blocked in [true,false] {
                do {
                    _ = try await W.fresh(brief,privateLabel:"Fictionalchild",game:{ _ in
                        var proposal = game(words)
                        if blocked { proposal.pieces[0] = "Fictionalchild" }
                        return proposal
                    },book:{ _ in
                        var proposal = story(words)
                        if blocked { proposal.pages[0].object = "Fictionalchild" }
                        return proposal
                    },review:{ _ in
                        precondition(!blocked, "Profile label reached reviewer")
                        return "REJECT"
                    },illustrate:{ _ in fatalError("Unapproved content reached illustrator") })
                    fatalError("Accepted unsafe output")
                } catch W.Issue.rejected {} catch G.Failure.rejected {} catch A.Problem.review {}
            }
        }
        #if canImport(FoundationModels)
        if #available(macOS 26,iOS 26,*) {
            _ = try W.reviewSchema()
            let decoder = JSONDecoder()
            let safe = try decoder.decode(W.Verdict.self,from:Data(#"{"decision":"SAFE"}"#.utf8))
            precondition(safe.decision == .safe)
            for response in ["SAFE", "{}", #"{"decision":"probably safe"}"#] {
                precondition((try? decoder.decode(W.Verdict.self,from:Data(response.utf8))) == nil)
            }
        }
        #endif
        print("PASS \(sounds.count) sounds, \(sounds.count*2) saved and replayed drafts, profile and review rejection, typed decision")
    }
}
