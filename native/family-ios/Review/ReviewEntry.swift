import AppKit
import SwiftUI

@main enum ReviewEntry {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--check-boards") {
            checkBoards()
            return
        }
        WorldsReview.main()
    }

    /// Run this against the actual packaged executable before handing it off.
    /// Works without a signed-in account, window server, microphone or writes.
    @MainActor static func checkBoards() {
        let catalog = StudioCatalog.shared
        precondition(catalog.words.count == 18 && catalog.interests.count == 84)
        for world in Set(catalog.interests.map(\.world)) {
            let url = Bundle.main.resourceURL!.appendingPathComponent("customize-"+world)
            precondition(NSImage(contentsOf:url) != nil, "Missing backdrop \(world)")
        }
        for engine in StudioEngine.all {
            autoreleasepool {
                var b=Workshop.intro
                b.engines=[engine]
                let item=StudioSamples.make(b)
                precondition(item.isValid && item.route.first == engine)
                let view=ReviewBoards(activity:item,index:0,volume:0,paint:.constant([:]),ready:.constant(false))
                    .environment(\.colorScheme,.light).environment(\.scenePhase,.active)
                    .frame(width:370).fixedSize(horizontal:false,vertical:true)
                    .padding(22).background(SonaPalette.paper)
                let renderer=ImageRenderer(content:view)
                guard let cg=renderer.cgImage, cg.height > 180 else { fatalError("Empty board \(engine)") }
            }
        }
        var titles=Set<String>()
        for sound in catalog.words.keys {
            for revision in [0,2] {
                autoreleasepool {
                    let b = StudioBrief(kind:"book",sound:sound,interests:["robots","space"],
                                       tone:"adventure",length:6,play:"find",revision:revision)
                    let book=StudioSamples.make(b)
                    precondition(book.isValid && book.fork != nil)
                    let page=ReviewStoryPage().turning(.next,in:book).turning(.choose(true),in:book)
                    precondition(page.alternate && page.index == 2)
                    let left=book.reading(alternate:false), right=book.reading(alternate:true)
                    precondition(left.steps.last?.text != right.steps.last?.text)
                    precondition(left.steps.map(\.word) == right.steps.map(\.word))
                    titles.insert(book.title)
                }
            }
        }
        precondition(titles.count==36)
        let sample=StudioSamples.make(Workshop.intro)
        var adjustment=StudioTuning(sample)
        adjustment.apply(.shuffle)
        precondition(adjustment.changed && adjustment.copy().isValid)
        // AppKit menus and scroll views require a window server. Exercise
        // the edited scene and its undo in the headless package check.
        let scene=StudioIllustration(activity:adjustment.copy(),index:0).frame(width:480,height:288)
        let rendered=ImageRenderer(content:scene)
        precondition(rendered.cgImage?.height==288)
        adjustment.undo()
        precondition(!adjustment.changed)
        print("PASS 22 packaged game views, 9 backdrops and 36 branching stories.")
    }
}
