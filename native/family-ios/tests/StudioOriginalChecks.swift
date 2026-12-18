import Foundation

@main enum OriginalChecks {
    struct Example: Codable {
        var brief: StudioOriginalBrief
        var manuscript: StudioManuscript
    }
    // Exercise real selection over more than a full shelf. Only pass in the
    // activities retained for this child, exactly as the editor does.
    static func checkWordRotation() {
        func item(_ sound: String, _ pack: [StudioWord], _ kind: String) -> StudioActivity {
            let steps = pack.map { StudioStep(text: $0.word, word: $0.word, emoji: $0.emoji, item: "", world: "") }
            return StudioActivity(id: UUID().uuidString, kind: kind, title: "Draft", sound: sound,
                                  buddy: "", world: "", play: "script", interests: [], steps: steps)
        }
        var count = 0
        for (sound, fullBank) in StudioCatalog.shared.words.sorted(by: { $0.key < $1.key }) {
            let bank = fullBank.map(\.word)
            var supported = Set(bank).subtracting(["video"])
            if sound == "R" { supported.formUnion(["ribbon", "raccoon", "river"]) }
            let groups = StudioWordRotation.groups(sound)
            let words = groups.map { $0.map(\.word) }
            guard groups.count >= 8 else { print("FAIL \(sound) has only \(groups.count) word packs"); exit(1) }
            precondition(words[0] == Array(bank.prefix(4)))
            if sound == "R" {
                precondition(words[1] == ["robot", "rose", "rock", "ribbon"])
                precondition(words[2] == ["raccoon", "river", "ring", "rain"])
            } else {
                precondition(words[1] == [bank[4], bank[5], bank[2], bank[3]])
            }
            precondition(Set(words.flatMap { $0 }) == supported)
            precondition(Set(words.map { Set($0) }).count == groups.count)
            for (i, group) in groups.enumerated() {
                precondition(group.count == 4 && Set(words[i]).count == 4)
                precondition(StudioWordRotation.index(of: item(sound, group, "book")) == i)
                precondition(StudioWordRotation.next(sound: sound, saved: [], assignedWords: words[i].map { $0.uppercased() }) == i)
                precondition(StudioWordRotation.catalog(sound: sound, set: i)?.words[sound]?.prefix(4) == group[...])
            }
            precondition(StudioWordRotation.catalog(sound: sound, set: groups.count) == nil)
            precondition(StudioWordRotation.index(of: item(sound, Array(fullBank.prefix(6)), "game")) == 0)
            var shelf: [StudioActivity] = []
            var used = Set<String>()
            var firstCycle = Set<Int>()
            for turn in 0..<40 {
                let index = StudioWordRotation.next(sound: sound, saved: shelf, assignedWords: [])
                let next = Set(words[index])
                if turn == 0 { precondition(index == 0) }
                if turn < groups.count { precondition(firstCycle.insert(index).inserted) }
                if let last = shelf.first {
                    // With six targets at least two must recur between packs.
                    let unavoidable = max(0, 8 - supported.count)
                    precondition(next.intersection(last.steps.map(\.word)).count <= unavoidable + 1)
                }
                if turn < 3 { used.formUnion(next) }
                shelf.insert(item(sound, groups[index], turn.isMultiple(of: 2) ? "book" : "game"), at: 0)
                if shelf.count > 16 { shelf.removeLast() }
            }
            precondition(used == supported, "\(sound) did not use its bank in the first three creations")
            precondition(StudioWordRotation.next(sound: "other", saved: shelf, assignedWords: []) == 0)
            precondition(StudioWordRotation.next(sound: sound, saved: [], assignedWords: []) == 0)
            if sound == "R" {
                // Never weaken manuscript privacy when a family name also happens
                // to be an approved target. Choose another pack up front.
                for (turn, label) in ["Rabbit", "Róse", "River"].enumerated() {
                    let recent = (0..<turn).reversed().map { item(sound, groups[$0], "game") }
                    let pick = StudioWordRotation.next(sound: sound, saved: recent, assignedWords: [], privateLabel: label)
                    precondition(!StudioManuscript.mentions(label, in: words[pick].joined(separator: " ")))
                }
            }
            count += groups.count
        }
        print("PASS \(count) distinct practice packs, legacy ordering, full banks, 40 creations per sound")
    }

    static func main() throws {
        checkWordRotation()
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
