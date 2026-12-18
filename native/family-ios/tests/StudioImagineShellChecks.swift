import SwiftUI
import AppKit

@MainActor enum ImagineProbe {
    static var draft:StudioImagineDraft?
    static var prompt=""
    static var round=0
    static var ready=false
    static var problem:String?
    static var working=false
}

@main @MainActor enum StudioImagineShellChecks {
    static let folder=URL(fileURLWithPath:CommandLine.arguments[1])
    static let size=CGSize(width:Double(CommandLine.arguments[2])!,height:844)
    static var window:NSWindow!
    static var view:NSView!
    static var reviewed=[StudioActivity]()
    static var allowReview=false

    static func settle(_ duration:TimeInterval=0.17) {
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until:Date().addingTimeInterval(duration))
        view.layoutSubtreeIfNeeded()
        ShellProbe.controls=[:]
        ShellProbe.poll.send()
    }
    static func mount() {
        let content=StudioImagineView(access:.init(sounds:["R","L"],books:["R"],profileLabel:"PrivateStudent"),
            initialSound:"R",accept:{ item in
                if allowReview {reviewed.append(item)}
                return allowReview
            })
            .frame(width:size.width,height:size.height)
            .environment(\.scenePhase,.active)
            .environment(\.studioQuestVolume,0)
            .environment(\.colorScheme,.light)
        view=NSHostingView(rootView:content)
        window=NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView=view
        settle(0.35)
    }
    static func press(_ key:String) {
        precondition(ShellProbe.controls[key]==true,"Cannot use \(key) in \(ShellProbe.controls)")
        ShellProbe.fired=0
        ShellProbe.tap.send(key)
        precondition(ShellProbe.fired==1,"Button did not fire once: "+key)
        settle()
        let deadline=Date().addingTimeInterval(10)
        while ImagineProbe.working && Date()<deadline {settle(0.05)}
        precondition(!ImagineProbe.working,"Generation stalled")
    }
    static func capture(_ name:String) throws {
        settle()
        let bounds=view.bounds
        precondition(bounds.size==size)
        let image=view.bitmapImageRepForCachingDisplay(in:bounds)!
        view.cacheDisplay(in:bounds,to:image)
        guard let data=image.representation(using:.png,properties:[:]),data.count>9000 else {fatalError("Empty render")}
        try data.write(to:folder.appendingPathComponent(name+".png"))
        if name=="01-welcome" {
            // A missing asset can reserve the entire hero's height and leave a blank panel.
            // Sample the interior, away from the navigation bar and headline.
            var colors=Set<NSColor>()
            for x in 2...8 {
                for y in 10...22 {
                    if let color=image.colorAt(x:image.pixelsWide*x/10,y:image.pixelsHigh*y/100) {
                        colors.insert(color)
                    }
                }
            }
            precondition(colors.count>12,"Welcome art missing or blank")
        }
        print(CommandLine.arguments[2],name, ImagineProbe.draft?.item.title ?? "No draft")
        fflush(stdout)
    }
    static func build()->StudioActivity {
        press("build")
        guard ImagineProbe.problem==nil,let item=ImagineProbe.draft?.item else {
            fatalError(ImagineProbe.problem ?? "No draft")
        }
        precondition(ImagineProbe.prompt.isEmpty && item.sound=="R" && item.isValid)
        return item
    }
    static func main() throws {
        _=NSApplication.shared
        mount()
        precondition(ShellProbe.controls["build"]==false && ShellProbe.controls["review"]==nil)
        try capture("01-welcome")
        press("example")
        precondition(ImagineProbe.prompt.contains("dinosaur") && ShellProbe.controls["example"] == false)
        let game=build()
        precondition(game.kind=="game" && game.steps.count==4 && ShellProbe.controls["undo"]==false)
        try capture("02-game")
        ShellProbe.text.send("Make round two a swipe")
        settle()
        precondition(ShellProbe.controls["example"] == false && ImagineProbe.prompt == "Make round two a swipe")
        let revised=build()
        precondition(ImagineProbe.round==1 && revised.steps.indices.filter{game.steps[$0] != revised.steps[$0]} == [1])
        precondition(revised.steps[1].script?.contains("on swipe") == true)
        try capture("03-revision")
        for _ in 0..<16 {
            let before=ShellProbe.moves
            ShellProbe.step.send()
            settle(0.15)
            precondition(ShellProbe.moves==before+1,"Expected one playable scene")
            if ImagineProbe.ready {break}
        }
        precondition(ImagineProbe.ready,"No winning route for the changed level")
        try capture("04-win")
        press("example")
        let story=build()
        precondition(story.kind=="book" && story.steps.count==4 && story.fork?.alternate.count==2)
        precondition(story.reading(alternate:false).steps.last != story.reading(alternate:true).steps.last)
        try capture("05-book")
        press("undo")
        precondition(ImagineProbe.draft?.item==revised && !ImagineProbe.ready)
        try capture("06-undo")
        press("redo")
        precondition(ImagineProbe.draft?.item==story)
        ShellProbe.text.send("Make a book about PrivateStudent")
        settle()
        press("build")
        precondition(ImagineProbe.problem != nil && ImagineProbe.draft?.item==story)
        press("review")
        precondition(reviewed.isEmpty && ImagineProbe.draft?.item==story)
        allowReview=true
        press("review")
        precondition(reviewed==[story])
        print("PASS game, one-round edit, \(ShellProbe.moves) legal moves, branching book, undo, redo, private input refusal, stale profile refusal, handoff.")
        ShellProbe.release()
        window.contentView=nil
    }
}
