import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

@main enum JourneyRevisionChecks {
    typealias Writer = StudioJourneyLocalWriter
    typealias A = StudioJourneyAuthor
    typealias W = StudioJourneyGameWriter

    struct Example: Decodable {
        let brief: StudioOriginalBrief
        let manuscript: StudioManuscript
    }

    static func drawing(_ count: Int) -> A.Art {
        .init(props:(0..<count).map { n in
            .init(layers:[.init(shape:.oval,color:.teal,box:[5,5,4,4]),
                          .init(shape:.kite,color:.berry,box:[3+n,5,1,2]),
                          .init(shape:.rectangle,color:.ink,box:[4,5,2,1])])
        })
    }
    static func round(_ text:String, change:String = "round") -> Writer.Patch {
        let pieces = ["fox", "rainbow", "flower", "bell", "cloud", "sun"]
        let moves = [
            W.Move(verb:.swipeRight,piece:0,partner:1,note:2),
            W.Move(verb:.drag,piece:1,partner:2,note:3),
            W.Move(verb:.either,piece:2,partner:4,note:4),
            W.Move(verb:.both,piece:4,partner:5,note:6)
        ]
        return .game(.init(change:change,pieces:pieces,round:.init(text:text,light:.aurora,moves:moves)))
    }
    static func picture(_ text:String, change:String = "illustration") -> Writer.Patch {
        .book(.init(change:change,text:text,object:"flower balloon",light:.sunset,place:.woods))
    }
    static func rejects(_ block: () async throws -> StudioActivity) async {
        do { _ = try await block(); fatalError("Unexpected review acceptance") } catch {}
    }

    static func main() async throws {
        let data = try Data(contentsOf: Bundle.main.url(forResource:"StudioOriginals",withExtension:"json")!)
        let samples = try JSONDecoder().decode([Example].self,from:data)
        let game = samples.first { $0.brief.kind == "game" && $0.brief.sound == "R" }!
        let book = samples.first { $0.brief.kind == "book" && $0.brief.sound == "K" }!
        var request = game.brief
        precondition(Writer.supports(request))
        precondition(!Writer.supports(book.brief))
        request.previous = game.manuscript
        precondition(!Writer.supports(request))
        request.pageIndex = 1
        request.idea = "Make the second round start with a swipe."
        precondition(Writer.supports(request))

        let original = StudioOriginal.compile(game.brief,game.manuscript)!
        let revised = try await Writer.revise(request,privateLabel:"Fictionalchild",write:{ payload, isBook in
            precondition(!isBook && payload.contains("rocket") && payload.contains("Round 2"))
            precondition(!payload.contains("Fictionalchild") && !payload.contains("on tap ") && !payload.contains("draw "))
            return round("A rocket delivers the mail.")
        },review:{ payload in
            precondition(payload.contains("swipeRight") && payload.contains("rainbow"))
            return "SAFE"
        },illustrate:{ text,count in
            precondition(count==6 && text.contains("rainbow"))
            return drawing(count)
        })
        precondition(original.id != revised.id && original.title == revised.title)
        for i in 0..<4 where i != 1 { precondition(original.steps[i] == revised.steps[i]) }
        let source = revised.steps[1].script!
        precondition(source.contains("on swipe hero right") && source.contains("draw hero ") && source.contains("on drop "))
        precondition(revised.steps[1].word == original.steps[1].word && StudioOriginal.isSolvable(source))
        var play = StudioOriginal.start(source,book:false)!
        for _ in 0..<10 where !play.won {
            let hint = StudioOriginal.hint(source,state:play)!
            play = StudioOriginal.act(source,state:play,event:hint)!
        }
        precondition(play.won && play.music != nil)

        var revision = book.brief
        revision.previous = book.manuscript
        revision.idea = "Draw a balloon in the woods for the other ending."
        let prior = StudioOriginal.compile(book.brief,book.manuscript)!
        revision.pageIndex = book.manuscript.pages.count - 1
        let word = StudioOriginal.words(revision).last!
        let story = try await Writer.revise(revision, privateLabel:"Player",write:{ payload,isBook in
            precondition(isBook && payload.contains(book.manuscript.right))
            return picture("The \(word) finds a balloon.")
        },review:{ _ in "SAFE" },illustrate:{ text,count in
            precondition(count==1 && text == "[\"flower balloon\"]")
            return drawing(1)
        })
        precondition(story.steps == prior.steps && story.title == prior.title)
        precondition(story.fork?.left == prior.fork?.left && story.fork?.right == prior.fork?.right)
        precondition(story.fork!.alternate.dropLast() == prior.fork!.alternate.dropLast())
        let last = story.fork!.alternate.last!
        precondition(last.word == word && last.script!.contains("draw prop "))
        let pictureState = StudioOriginal.start(last.script!,book:true)!
        precondition(StudioOriginal.events(last.script!,state:pictureState).isEmpty)
        let oldArt = last.script!
        revision.previous = StudioOriginal.manuscript(story)
        revision.idea = "Make this ending funny."
        let funny = try await Writer.revise(revision,privateLabel:"Player",
            write:{ _,_ in picture("The \(word) wears a tiny sock!",change:"caption") },
            review:{ _ in "SAFE" },illustrate:{ _,_ in fatalError("Text-only edits must keep the art") })
        precondition(funny.fork!.alternate.last!.script == oldArt)
        precondition(funny.steps == story.steps)

        var linked = request
        linked.previous!.pages[2].script = "="
        let modified = try await Writer.revise(linked,privateLabel:"Player",
            write:{ _,_ in round("The rocket hid a shell.") },review:{ _ in "SAFE" },illustrate:{ _,n in drawing(n) })
        precondition(modified.steps[2].script == original.steps[1].script && modified.steps[2].script != modified.steps[1].script)

        for input in ["Bring in Fictionalchild.", "Put my email on this page.", "https://example.org/"] {
            var bad = request
            bad.idea = input
            await rejects {
                try await Writer.revise(bad,privateLabel:"Fictionalchild",write:{ _,_ in fatalError("private input reached model") },
                    review:{ _ in fatalError() },illustrate:{ _,_ in fatalError() })
            }
        }
        for answer in [round("Missing the assigned word."), round("The rocket meets Fictionalchild."),
                       round("The rocket visits a hospital."), round("The rocket sings.",change:"reject"),
                       round(game.manuscript.pages[1].text,change:"caption"), picture("The rocket sings.")] {
            await rejects {
                try await Writer.revise(request,privateLabel:"Fictionalchild",write:{ _,_ in answer },
                    review:{ _ in fatalError("invalid replacement reached reviewer") },illustrate:{ _,_ in fatalError() })
            }
        }
        await rejects {
            try await Writer.revise(request,privateLabel:"Player",write:{ _,_ in round("The rocket sings.") },
                review:{ _ in "REJECT" },illustrate:{ _,_ in fatalError("rejected proposal reached illustrator") })
        }
        await rejects {
            try await Writer.revise(request,privateLabel:"Player",write:{ _,_ in round("The rocket sings.") },
                review:{ _ in "SAFE" },illustrate:{ _,_ in drawing(0) })
        }
        let task = Task {
            try await Writer.revise(request,privateLabel:"Player",write:{ _,_ in
                withUnsafeCurrentTask { $0?.cancel() }
                return round("The rocket sings.")
            },review:{ _ in fatalError("cancelled request reached reviewer") },illustrate:{ _,_ in fatalError() })
        }
        do { _ = try await task.value; fatalError("cancelled task returned a draft") } catch is CancellationError {}

        #if canImport(FoundationModels)
        if #available(iOS 26,macOS 26,*) {
            _ = try Writer.bookSchema()
            _ = try W.schema(singleRound:true)
            _ = try A.artSchema(count:1)
        }
        #endif
        if !Writer.available {
            do { _ = try await Writer.make(request,privateLabel:"Player"); fatalError() }
            catch Writer.Issue.unavailable {}
        }
        print("PASS one playable revised round, linked rounds, alternate sixth page, text-only art preservation, identity, review, cancellation and local schemas")
    }
}
