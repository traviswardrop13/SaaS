import Foundation

@main enum StudioComposerChecks {
    static func main() throws {
        let catalog = StudioCatalog.shared
        let start = StudioBrief(kind:"game",sound:"S",interests:[],tone:"adventure",length:6,play:"find",revision:0)
        let first = StudioParser.parse("My kid loves Pikachu and space. Make a matching game for the R sound.",
                                      previous:nil, catalog:catalog, defaults:start)
        precondition(first.sound == "R" && first.interests == ["lightning","space"] && first.play == "match")
        let next = StudioParser.parse("Make it a shorter book",previous:first,catalog:catalog,defaults:start)
        precondition(next.interests == first.interests && next.length == 4 && next.kind == "book")
        let book = StudioSamples.make(next)
        precondition(book.isValid && book.sound == "R" && !book.title.lowercased().contains("pikachu"))
        var count = 0
        for sound in catalog.words.keys {
            for tone in ["silly","adventure","calm"] {
                for length in [4,6] {
                    var b = next
                    b.sound = sound; b.tone = tone; b.length = length
                    let activity = StudioSamples.make(b)
                    precondition(activity.isValid && activity.steps.count == length)
                    for step in activity.steps {
                        let words = step.text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
                        precondition(words.contains(step.word), "Missing \(step.word) on a page for \(sound)")
                    }
                    count += 1
                }
            }
        }
        var world = StudioParser.parse("Build a world with dinosaurs, trains and a rescue mission for R.", previous: nil, catalog: catalog, defaults: start)
        precondition(world.play == "world" && world.design?.mission == "rescue" && world.hasValidDesign)
        let paint = StudioParser.parse("Make it a coloring book", previous: world, catalog: catalog, defaults: start)
        precondition(paint.play == "color" && paint.kind == "game")
        for mode in ["world","color","build","trail","race"] {
            for length in [4,6] {
                world.play = mode
                world.length = length
                world.design = StudioDesign(vehicle:"rover", palette:"mint", difficulty:"easy", mission:"deliver", hero:"panda")
                let adventure = StudioSamples.make(world)
                precondition(adventure.isValid && adventure.design == world.design && adventure.buddy == "panda")
                precondition(adventure.route.count == length && adventure.worldDesign.colors.count == 8)
                if mode == "world" {
                    precondition(adventure.route.first == "dig" && adventure.route.contains("crane"))
                    precondition(adventure.picture(at: 1) == "rover")
                } else if mode == "color" {
                    precondition(Set(adventure.steps.indices.map { adventure.picture(at: $0) }).count == length)
                }
                var corrupt = adventure
                corrupt.design?.difficulty = "other"
                precondition(!corrupt.isValid)
                corrupt.design = nil
                precondition(!corrupt.isValid)
            }
        }
        print("PASS. Generated worlds, painting albums, route lengths and design validation.")
        print("PASS. Local speech target, interests, revision and \(count) guided readings")
    }
}
