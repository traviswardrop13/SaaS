import Foundation

@main enum OriginalChecks {
    struct Example: Codable {
        var brief: StudioOriginalBrief
        var manuscript: StudioManuscript
    }
    static func main() throws {
        let data = try Data(contentsOf: Bundle.main.url(forResource:"StudioOriginals",withExtension:"json")!)
        let examples = try JSONDecoder().decode([Example].self,from:data)
        let encoder = JSONEncoder()
        var total=0, moves=0
        for doc in examples {
            let input=doc.brief, model=doc.manuscript
            guard let task=StudioOriginal.request(input),
                  let item=StudioOriginal.compile(input,model),
                  item.isOriginal, item.isValid,
                  let manuscript=StudioOriginal.manuscript(item) else {
                fatalError("Rejected authored sample \(model.title)")
            }
            precondition(task.prompt.contains(input.idea))
            let wire=try encoder.encode(item)
            precondition(!String(decoding:wire,as:UTF8.self).contains(input.idea))
            let recovered=try JSONDecoder().decode(StudioActivity.self,from:wire)
            precondition(recovered==item && recovered.isValid)
            precondition(StudioOriginal.compile(input,manuscript,id:item.id) == item)
            for page in manuscript.pages {
                let code=page.script
                let isBook=input.kind=="book"
                precondition(StudioOriginal.scriptError(code,book:isBook)==nil)
                guard var state=StudioOriginal.start(code,book:isBook) else {fatalError("stage would not load")}
                total+=1
                if isBook {precondition(StudioOriginal.events(code,state:state).isEmpty); continue}
                precondition(!state.won)
                for _ in 0..<16 where !state.won {
                    guard let hint=StudioOriginal.hint(code,state:state),
                          StudioOriginal.events(code,state:state).contains(hint),
                          let next=StudioOriginal.act(code,state:state,event:hint)
                    else {fatalError("unreachable stage \(code)")}
                    moves+=1; state=next
                }
                precondition(state.won && StudioOriginal.events(code,state:state).isEmpty)
            }
            if input.kind=="book" {
                let a=item.reading(alternate:false), b=item.reading(alternate:true)
                precondition(a.steps.prefix(2)==b.steps.prefix(2))
                precondition(a.steps.map(\.word)==b.steps.map(\.word))
                precondition(a.steps.last?.text != b.steps.last?.text)
                precondition(a.steps.last?.script != b.steps.last?.script)
            }
            var bad=model
            bad.pages[0].script+="\nopen https://example.org"
            precondition(StudioOriginal.compile(input,bad)==nil)
            bad=model
            bad.pages[0].text="No target words here."
            precondition(StudioOriginal.compile(input,bad)==nil)
            var revision=input;revision.previous=manuscript
            revision.idea="Try a quieter ending"
            precondition(StudioOriginal.validate(revision))
            revision.idea="My email is test@example.org"
            precondition(!StudioOriginal.validate(revision))
            print("Verified \(item.title)")
        }
        guard let cloud=examples.first(where:{$0.manuscript.title=="The Cloud Post Office"}) else {fatalError()}
        let v1=cloud.manuscript.pages[0].script
        var v2=cloud.manuscript
        // Alter the language, not the app. Rewire the puzzle to require a
        // directional gesture before the parcel will accept a spark.
        v2.pages[0].script=v1.replacingOccurrences(of:"on tap cloud",with:"on swipe cloud right")
            .replacingOccurrences(of:"Tap the cloud twice",with:"Swipe the cloud right twice")
        var revision=cloud.brief
        revision.idea="Swipe the cloud instead of tapping it"
        revision.previous=cloud.manuscript
        let changed=StudioOriginal.compile(revision,v2)!
        let now=changed.steps[0].script!
        let oldInput=StudioOriginal.Event(type:"tap",id:"cloud",target:"")
        let newInput=StudioOriginal.Event(type:"swipe",id:"cloud",target:"right")
        let original=StudioOriginal.start(v1,book:false)!, updated=StudioOriginal.start(now,book:false)!
        precondition(StudioOriginal.act(v1,state:original,event:oldInput) != nil)
        precondition(StudioOriginal.act(now,state:updated,event:oldInput) == nil)
        precondition(StudioOriginal.act(now,state:updated,event:newInput) != nil)
        print("PASS \(total) authored scenes, \(moves) live inputs, two distinct rules for the same character and a saved revision.")
    }
}
