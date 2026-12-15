import Foundation

@main enum OriginalContract {
    static func main() throws {
        let files=CommandLine.arguments
        let wire=try Data(contentsOf:URL(fileURLWithPath:files[1]))
        let activities=try JSONDecoder().decode([StudioActivity].self,from:wire)
        var results=[StudioActivity]()
        for item in activities {
            precondition(item.isOriginal && item.isValid && item.design==nil && item.levels==nil)
            let manuscript=StudioOriginal.manuscript(item)!
            let b=StudioOriginalBrief(kind:item.kind,sound:item.sound,length:item.steps.count,
                                     idea:"Keep these pictures.",previous:manuscript)
            let restored=StudioOriginal.compile(b,manuscript,id:item.id)!
            precondition(restored==item)
            let paths=[item.reading(alternate:false),item.reading(alternate:true)]
            precondition(paths[0].steps.map(\.word)==paths[1].steps.map(\.word))
            if item.kind=="book" { precondition(paths[0].steps.last != paths[1].steps.last) }
            for page in manuscript.pages {
                let book=item.kind=="book"
                guard var frame=StudioOriginal.start(page.script,book:book) else { fatalError("No scene") }
                if book { continue }
                for _ in 0..<16 where !frame.won {
                    let event=StudioOriginal.hint(page.script,state:frame)!
                    frame=StudioOriginal.act(page.script,state:frame,event:event)!
                }
                precondition(frame.won)
            }
            results.append(restored)
        }
        let encoded=try JSONEncoder().encode(results)
        try encoded.write(to: URL(fileURLWithPath:files[2]))
        print("PASS \(results.count) originals decoded, played and recompiled in Swift.")
    }
}
