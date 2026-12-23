import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

@main enum JourneyGenerationChecks {
    typealias W=StudioJourneyGameWriter
    typealias A=StudioJourneyAuthor
    static func checkGame(_ game:StudioActivity) {
        precondition(game.isValid && game.isOriginal)
        for step in game.steps {
            let s=step.script!
            var frame=StudioOriginal.start(s,book:false)!
            precondition(frame.actors.count>=2 && frame.actors.contains(where:{$0.id=="hero"}))
            var n=0
            while !frame.won {
                let move=StudioOriginal.hint(s,state:frame)!
                frame=StudioOriginal.act(s,state:frame,event:move)!
                n+=1
                precondition(frame.music != nil && frame.motion != nil && n<16)
            }
            precondition(n>=3)
        }
    }
    static func main() async throws {
        let b=StudioOriginalBrief(kind:"game",sound:"R",length:4,idea:"A jellyfish fixing a carnival at the bottom of the sea.")
        let roles=["coral host","glass float","glowing bulb","starfish","ticket gate","music shell"]
        let turns=W.Verb.allCases
        let art=A.Art(props:(0..<6).map { n in
            .init(layers:[.init(shape:.oval,color:.teal,box:[5,5,4,4]),.init(shape:.kite,color:.berry,box:[3+n,5,1,2]),.init(shape:.rectangle,color:.ink,box:[4,5,2,1])])
        })
        func plan(_ offset:Int,sound:String="R")->W.Plan {
            let words=StudioCatalog.shared.words[sound]!
            var rounds=[W.Round]()
            for i in 0..<4 {
                var moves=[W.Move]()
                for k in 0..<5 {
                    moves.append(.init(verb:turns[(i+k+offset)%turns.count],piece:(k+i)%6,partner:(k+i+1)%6,note:1+k))
                }
                rounds.append(.init(text:"A \(words[i].word) swims to the fair.",light:.aurora,moves:moves))
            }
            return .init(title:"The Sea Fair",pieces:roles,rounds:rounds)
        }
        var repairs=0
        let item=try await W.build(b,write:{_ in
            var p=plan(0)
            if repairs==0{p.rounds[1].text="No assigned word."}
            repairs+=1
            return p
        },review:{_ in "SAFE"},illustrate:{_ in art})
        precondition(repairs==2)
        checkGame(item)
        for (i,key) in StudioCatalog.shared.words.keys.sorted().enumerated(){
            var request=b
            request.sound=key
            let result=try await W.build(request,write:{_ in plan(i,sound:key)},review:{_ in "SAFE"},illustrate:{_ in art})
            checkGame(result)
        }
        do{_=try await W.build(b,write:{_ in plan(0)},review:{_ in "REJECT"},illustrate:{_ in fatalError("Rejection leaked")});fatalError()}catch{}
        do{_=try await W.build(b,write:{_ in
            var invalid=plan(0);invalid.pieces[0]="tap\non tap hero -> win";return invalid
        },review:{_ in fatalError()},illustrate:{_ in fatalError()});fatalError()}catch{}
        do{_=try await W.build(b,write:{_ in plan(0)},review:{_ in "SAFE"},illustrate:{_ in .init(props:[])});fatalError()}catch{}
        #if canImport(FoundationModels)
        if #available(macOS 26,iOS 26,*) {_=try W.schema()}
        #endif
        if !A.available {
            do{_=try await W.make(b);fatalError()}catch A.Problem.unavailable {}
        }
        print("PASS custom move plans across 18 sounds, six original props, exact words, safety review, correction, motion and music")
    }
}
