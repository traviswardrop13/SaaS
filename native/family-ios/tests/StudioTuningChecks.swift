import Foundation

@main enum StudioTuningChecks {
    static func main() throws {
        let catalog = StudioCatalog.shared
        var count=0
        for engine in StudioEngine.all {
            for easy in [true,false] {
                let design=StudioDesign(difficulty:easy ? "easy" : "regular")
                let brief=StudioBrief(kind:"game",sound:"R",interests:["dinosaurs","robots"],tone:"adventure",length:6,play:"world",revision:0,design:design,engines:[engine])
                let start=StudioSamples.make(brief)
                var edit=StudioTuning(start)
                for i in start.steps.indices {
                    let step=start.steps[i]
                    edit.visit(i); edit.apply(.shuffle)
                    edit.apply(.pose("peek"))
                    edit.apply(.layout(3))
                    edit.apply(.weather("stars"))
                    edit.apply(.goal(3))
                    edit.apply(.reward("egg"))
                    guard let scene=edit.current.steps[i].scene,let level=edit.current.levels?[i] else{fatalError()}
                    precondition(scene == level.scene && scene.pose == "peek" && scene.layout == 3 && scene.weather == "stars")
                    precondition(level.reward=="egg" && edit.current.steps[i].word==step.word && edit.current.steps[i].text==step.text)
                    precondition(level.engine==start.levels?[i].engine && edit.current.isValid)
                    let valid = edit.current
                    for invalid in [StudioTuning.Edit.pose("alien"),.weather("icy"),.motif("../url"),.layout(-1),.variant(5),.goal(12),.obstacle("ice"),.reward("new")] {
                        edit.apply(invalid)
                        precondition(edit.current==valid)
                    }
                    if easy {
                        edit.apply(.obstacle("wind"))
                        edit.apply(.goal(5))
                        precondition(edit.current==valid)
                    }
                    count+=1
                }
                let copy=edit.copy()
                precondition(copy.id != start.id && copy.isValid && edit.original == start && copy.route==start.route)
                precondition(copy.steps.map(\.word)==start.steps.map(\.word))
                edit.reset()
                precondition(edit.current == start)
            }
        }
        for sound in catalog.words.keys {
            for length in [4,6] {
                let b=StudioBrief(kind:"book",sound:sound,interests:["space","dinosaurs"],tone:"calm",length:length,play:"find",revision:0)
                let item=StudioSamples.make(b)
                var edit=StudioTuning(item)
                edit.visit(-1); edit.visit(8)
                precondition(edit.index==0)
                edit.visit(2,alternate:true)
                edit.apply(.shuffle)
                let right=edit.copy()
                precondition(right.isValid && right.steps == item.steps && right.fork?.alternate[0] != item.fork?.alternate[0])
                precondition(right.fork?.alternate[0].word == item.steps[2].word)
                edit.undo()
                precondition(!edit.changed)
                edit.visit(1,alternate:true)
                precondition(!edit.alternate)
                edit.apply(.shuffle)
                precondition(edit.current.steps[1] != item.steps[1] && edit.current.fork == item.fork)
            }
        }
        print("PASS \(count) personalized stops, safe edits, independent story paths, undo and copy isolation.")
    }
}
