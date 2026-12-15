import Foundation

@main enum StudioBlueprintChecks {
    static func main() throws {
        let catalog = StudioCatalog.shared
        let defaults = StudioBrief(kind:"game",sound:"R",interests:[],tone:"adventure",length:6,play:"world",revision:0)
        let request = "Make a world with dinosaurs and trucks near volcanoes. First dig for fossils, cook and then play mini golf for the R sound."
        let brief = StudioParser.parse(request,previous:nil,catalog:catalog,defaults:defaults)
        let activity = StudioSamples.make(brief)
        precondition(activity.isValid)
        precondition(activity.route.prefix(3) == ["dig","cook","putt"])
        precondition(activity.route.count == 6)
        precondition(activity.levels?.count == 6)
        func edit(_ message:String, _ prior:StudioBrief? = nil) -> StudioBrief {
            StudioParser.parse(message,previous:prior,catalog:catalog,defaults:defaults)
        }
        let themed = edit("A piikachu game for the R sound")
        precondition(themed.interests == ["lightning"] && themed.sound == "R")
        let lightning = StudioSamples.make(themed)
        precondition(lightning.isValid && lightning.buddy == "fox")
        let printed = String(decoding:try JSONEncoder().encode(lightning),as:UTF8.self).lowercased()
        precondition(!printed.contains("piikachu") && !printed.contains("pikachu"))
        let reading = edit("A storybook adventure with dinosaurs",brief)
        precondition(reading.kind == "book" && reading.engines == nil)
        precondition(StudioSamples.make(reading).fork != nil)
        precondition(edit("A coloring book adventure with robots",reading).play == "color")
        let noDig = edit("Drop the fossil dig",brief)
        let edited = StudioSamples.make(noDig)
        precondition(edited.isValid && edited.route.prefix(2) == ["cook","putt"] && !edited.route.contains("dig"))
        let automatic = edit("A four-stop world with dinosaurs")
        let swap = edit("Replace the fossil dig with bowling",automatic)
        let result = StudioSamples.make(swap)
        precondition(result.isValid && result.route.count == 4 && result.route.first == "bowling")
        precondition(!result.route.contains("dig"))
        print("PASS Swift spelling, book, coloring and game revision checks.")
        var album = brief
        album.engines = Array(repeating:"color",count:6)
        let colors = StudioSamples.make(album)
        precondition(Set(colors.steps.indices.map { colors.picture(at:$0) }).count == 6)
        precondition(colors.picture(at:0) == colors.worldDesign.vehicle)
        album.engines = ["color","cook","color","color","color","race"]
        let mixed = StudioSamples.make(album)
        precondition(mixed.picture(at:0)==mixed.picture(at:5))
        precondition(Set([0,2,3,4].map { mixed.picture(at:$0) }).count==4)
        let request2 = "Make it windy. Collect shells for five rounds."
        let tuned = StudioParser.parse(request2,previous:brief,catalog:catalog,defaults:defaults)
        precondition(tuned.rules == StudioRules(goal:5,reward:"shell",obstacle:"wind"))
        let custom = StudioSamples.make(tuned)
        precondition(tuned.matchesRoute(custom) && !tuned.matchesRoute(activity))
        precondition(custom.levels!.allSatisfy { $0.reward == "shell" && $0.goal == 5 && $0.obstacle == "wind" })
        var invalid=tuned; invalid.rules?.goal = 6
        precondition(!invalid.hasValidDesign)
        invalid=tuned; invalid.rules?.reward="code"
        precondition(!invalid.hasValidDesign)
        let easy = StudioParser.parse("Make it easier",previous:tuned,catalog:catalog,defaults:defaults)
        precondition(easy.matchesRoute(StudioSamples.make(easy)))
        precondition(StudioSamples.make(easy).levels!.allSatisfy { $0.goal == 3 && $0.obstacle == "none" })
        let engines = StudioEngine.all
        precondition(Set(engines).count == 22)
        var n=0
        for sound in catalog.words.keys {
            for engine in engines {
                var b=brief
                b.sound=sound
                b.engines=[engine]
                b.length = n%2==0 ? 4 : 6
                b.revision=n%100
                let value=StudioSamples.make(b)
                precondition(value.isValid && value.route.first==engine, "\(sound) \(engine)")
                precondition(value.levels!.allSatisfy(\.isValid))
                let data=try JSONEncoder().encode(value)
                let read=try JSONDecoder().decode(StudioActivity.self,from:data)
                precondition(read == value && read.isValid)
                n+=1
            }
            var b=brief
            b.kind="book"; b.play="find"; b.design=nil; b.engines=nil; b.sound=sound
            let book=StudioSamples.make(b)
            precondition(book.isValid && book.fork != nil)
            let left=book.reading(alternate:false), right=book.reading(alternate:true)
            precondition(left.steps.prefix(2)==right.steps.prefix(2) && left.steps.last?.text != right.steps.last?.text)
            precondition(left.isValid && right.isValid && right.steps.map(\.word)==left.steps.map(\.word))
        }
        var bad = activity
        bad.levels?[0].seed = -99
        precondition(!bad.isValid)
        bad = activity; bad.levels?[0].engine="foreign-script"
        precondition(!bad.isValid)
        bad = activity; bad.levels?[0].goal=99
        precondition(!bad.isValid)
        bad = activity; bad.levels?[0].scene.motif="../escape"
        precondition(!bad.isValid)
        print("PASS",n,"engine/sound combinations and both routes for all \(catalog.words.count) sounds")
    }
}
