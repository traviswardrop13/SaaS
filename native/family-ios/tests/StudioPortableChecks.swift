import Foundation

@main enum StudioPortableChecks {
    static func reject(_ data:Data,brief:StudioOriginalBrief?=nil, label:String="Player") {
        do { _ = try StudioPortable.check(data,replyTo:brief,privateLabel:label);fatalError("Accepted invalid project") }
        catch { }
    }
    static func main() throws {
        struct Sample:Codable { let brief:StudioOriginalBrief;let manuscript:StudioManuscript }
        let data=try Data(contentsOf:Bundle.main.url(forResource:"StudioOriginals",withExtension:"json")!)
        let shelf=try Data(contentsOf:Bundle.main.url(forResource:"StudioShowcase",withExtension:"json")!)
        let docs=try JSONDecoder().decode([Sample].self,from:data)+JSONDecoder().decode([Sample].self,from:shelf)
        precondition(docs.count==57)
        let encoder=JSONEncoder()
        var total=0
        for d in docs {
            let item=StudioOriginal.compile(d.brief,d.manuscript)!
            let smaller=d.manuscript.compacted,book=d.brief.kind=="book"
            precondition(smaller.usedCharacters(book:book)<=d.manuscript.usedCharacters(book:book))
            precondition(smaller.compacted==smaller && smaller.overBudget(book:book)==nil)
            precondition(StudioOriginal.compile(d.brief,smaller) != nil)
            for i in smaller.pages.indices {
                let old=StudioOriginal.start(d.manuscript.source(i,book:book),book:book)
                let reduced=StudioOriginal.start(smaller.source(i,book:book),book:book)
                precondition(old != nil && old==reduced)
            }
            let exported=try StudioPortable.encode(item,privateLabel:"Player 1")
            let text=String(decoding:exported,as:UTF8.self)
            let new=try StudioPortable.check(exported,replyTo:nil,privateLabel:"Player 1")
            precondition(new.id != item.id && new.steps==item.steps && new.fork==item.fork)
            precondition(!text.contains(d.brief.idea) && !text.contains(item.id))
            let bare=try encoder.encode(d.manuscript)
            reject(bare)
            let fenced=Data(("```json\n"+String(decoding:bare,as:UTF8.self)+"\n```").utf8)
            let imported=try StudioPortable.check(fenced,replyTo:d.brief,privateLabel:"Player")
            precondition(imported.steps==new.steps)
            var json=try JSONSerialization.jsonObject(with:exported) as! [String:Any]
            json["transaction"]="not a project"
            if total==0 {
                do {
                    _=try StudioPortable.check(try JSONSerialization.data(withJSONObject:json),replyTo:nil,privateLabel:"Player")
                    fatalError("Imported extra fields")
                } catch StudioPortable.Failure.format {
                    // A project with injected fields is malformed, not a mismatched reply.
                } catch {fatalError("Unexpected guidance for a malformed portable project")}
            }
            reject(try JSONSerialization.data(withJSONObject:json))
            var manuscript=d.manuscript
            manuscript.pages[0].script+="\nlaunch app"
            reject(try encoder.encode(manuscript),brief:d.brief)
            manuscript=d.manuscript
            manuscript.pages[0].text="Try this again."
            reject(try encoder.encode(manuscript),brief:d.brief)
            manuscript=d.manuscript
            manuscript.title="The World of Renée"
            reject(try encoder.encode(manuscript),brief:d.brief,label:"Renee")
            var changed=d.brief
            changed.length=d.brief.length==4 ? 6:4
            reject(bare,brief:changed)
            var scoped=d.brief
            scoped.previous=StudioOriginal.manuscript(item)
            scoped.pageIndex=d.manuscript.pages.count-1
            var part=scoped.previous!.pages.last!
            reject(try encoder.encode(part),brief:scoped)
            reject(exported,brief:scoped)
            part.text="Look at the \(StudioOriginal.words(scoped).last!) today!"
            let editedActivity=try StudioPortable.check(encoder.encode(part),replyTo:scoped,privateLabel:"Player")
            var revised=StudioOriginal.manuscript(editedActivity)!
            precondition(revised.pages.last==part && revised.pages.dropLast()==scoped.previous!.pages.dropLast())
            revised.title="Unlocked"
            precondition(StudioOriginal.compile(scoped,revised)==nil)
            revised.title=item.title
            revised.pages[0].text="Look at the \(StudioOriginal.words(scoped).first!) today!"
            precondition(StudioOriginal.compile(scoped,revised)==nil)
            precondition(StudioOriginal.request(scoped)!.system.contains("ONLY"))
            total+=1
        }
        // The first page can contain two legal targets (e.g. a jar of jam).
        // Re-import must preserve the chosen pack, not the earliest match.
        func portable(_ sound: String, _ kind: String, _ pack: [String], _ at: Int, _ caption: String) throws {
            let sets = StudioWordRotation.groups(sound)
            let index = sets.firstIndex { $0.map(\.word) == pack }!
            let brief = StudioOriginalBrief(localSet: index, kind: kind, sound: sound, length: 4, idea: "An adventure")
            var draft = docs.first { $0.brief.kind == kind && $0.brief.length == 4 }!.manuscript
            for (i, word) in StudioOriginal.words(brief).enumerated() {
                draft.pages[i].text = i < 4 ? "Here is the \(word)." : "There is the \(word)."
            }
            draft.pages[at].text = caption
            let original = StudioOriginal.compile(brief, draft)!
            let data = try StudioPortable.encode(original, privateLabel: "Player")
            let again = try StudioPortable.check(data, replyTo: nil, privateLabel: "Player")
            guard again.steps == original.steps && again.fork == original.fork else {
                print("FAIL imported \(pack) as \(again.steps.map(\.word))")
                exit(1)
            }
            var obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            precondition(obj["wordPack"] as? String == pack.joined(separator: "-"))
            var wrong = brief
            wrong.localSet = 0
            reject(data, brief: wrong)
            for invalid in ["wrong", "rabbit-rocket-ring-rain", NSNull()] as [Any] {
                obj["wordPack"] = invalid
                reject(try JSONSerialization.data(withJSONObject: obj))
            }
            if index == 1 {
                obj.removeValue(forKey: "wordPack")
                let legacy = try StudioPortable.check(JSONSerialization.data(withJSONObject: obj), replyTo: nil, privateLabel: "Player")
                precondition(legacy.steps == original.steps && legacy.fork == original.fork)
            }
        }
        try portable("J", "game", ["jam", "jacket", "jet", "jeep"], 0, "Here is a jar of jam.")
        try portable("B", "book", ["bed", "banana", "bear", "bus"], 0, "Soccer Ball hopped on the bed.")
        try portable("B", "game", ["bed", "book", "bear", "bus"], 0, "Time for bed.")
        let long=StudioManuscript.Page(text:"Try a game.",script:String(repeating:"x",count:3200))
        let link=StudioManuscript.Page(text:"Try again.",script:"=")
        let heavy=StudioManuscript(title:"Test",pages:[long,link,link,link,link,link],left:"",right:"")
        precondition(heavy.overBudget(book:false)==5 && heavy.usedCharacters(book:false)==19200)
        precondition(heavy.overBudget(book:true)==nil)
        reject(Data(repeating:10,count:StudioPortable.limit))
        reject(Data("not JSON".utf8))
        print("PASS \(total) project imports, private exports, clean IDs, bare and fenced answers, word and scene checks")
    }
}
