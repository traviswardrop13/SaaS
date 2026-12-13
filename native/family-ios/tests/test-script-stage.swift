import AppKit
import Combine

@MainActor private enum TestControls {
    static let control = PassthroughSubject<String,Never>()
    static let motion = PassthroughSubject<[CGFloat],Never>()
    static let choice = PassthroughSubject<Int,Never>()
}

@main private enum CheckAuthoredStage {
    static let garden = """
    scene 213552 419C91
    put bee 🐝 20 50 18 bob
    put bloom 🌻 79 60 22 still
    var pollen 0
    say Tap the flower then carry the bee over!
    on tap bloom if pollen = 0 -> set pollen 1; fx bloom pulse; score 1; say Bring the bee!
    on drop bee bloom if pollen = 1 -> move bee 76 28; icon bloom 🍯; score 2; say Honey!; win
    """
    static let trip = """
    scene 80D9F9 3288BD
    put ship ⛵ 30 70 30 bob
    put drop 💧 73 22 16 drift
    put whale 🐳 72 80 27 still
    say Swipe the boat up.
    on swipe ship up -> move ship 30 27; score 1; say We can fly!; win
    """
    static let day = """
    scene AAD6FF F2DAA8
    put sun 🌞 20 23 22 spin
    put cloud ☁️ 72 20 16 drift
    put fox 🦊 30 64 30 bob
    put star ⭐ 65 59 18 pulse
    put tree 🌳 83 65 32
    """
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let work = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) }
        let shelf = StudioShowcaseEntry.load()
        precondition(shelf.count == 50 && Set(shelf.map { $0.brief.sound }).count == 18)
        for (category,count) in [("game",30),("book",10),("coloring",10)] {
            precondition(shelf.filter { $0.matches(sound:"",category:category,query:"") }.count == count)
        }
        for entry in shelf {
            precondition(entry.matches(sound:entry.brief.sound,category:entry.category,query:entry.manuscript.title.uppercased()))
            precondition(!entry.matches(sound:"unknown",category:entry.category,query:""))
            precondition(!entry.matches(sound:"",category:"",query:"this-doesnt-exist"))
        }
        print("PASS project shelf load, category counts, sound filters and title searches")
        verifyLayers()
        verifyTargets()
        try simulate(garden,work:work)
        try simulate(trip,work:work)
        try simulate(day,work:work)
        let root = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
        let override = ProcessInfo.processInfo.environment["SONA_TEST_SCENES"]
        let originals = override.map { URL(fileURLWithPath:$0) } ?? root.appendingPathComponent("Review/Originals")
        var games = 0, books = 0
        for file in try FileManager.default.contentsOfDirectory(at:originals,includingPropertiesForKeys:nil) where file.pathExtension == "json" {
            struct Sample: Decodable {
                let brief: StudioOriginalBrief
                let manuscript: StudioManuscript
            }
            let sample = try JSONDecoder().decode(Sample.self,from:Data(contentsOf:file))
            let book = sample.brief.kind == "book"
            var source = ""
            for (i,page) in sample.manuscript.pages.enumerated() {
                if page.script != "=" { source = page.script }
                let session = ScriptSession(source:source,book:book)
                guard let initial = session.frame else { fatalError("Rejected \(file.lastPathComponent), \(i)") }
                if book {
                    books += 1
                    precondition(session.moves.isEmpty && !initial.won)
                } else {
                    var steps=0
                    while session.frame?.won == false {
                        precondition(steps<16)
                        let before=session.frame
                        session.reveal()
                        guard let move = session.hint else { fatalError("No hint on page \(i)") }
                        precondition(before == session.frame && session.perform(move))
                        steps += 1
                    }
                    precondition(session.moves.isEmpty && steps>0)
                    session.restart()
                    precondition(session.frame == initial && session.history.isEmpty)
                    games += 1
                }
                if let work {
                    for width: CGFloat in [286,390,500] {
                        let content = StudioScriptBoard(source:source,book:book,onReady:{ _ in fatalError() })
                            .environment(\.scenePhase,.active)
                            .environment(\.colorScheme,.light)
                            .environment(\.dynamicTypeSize,width == 286 ? .accessibility1 : .large)
                            .padding(12)
                            .frame(width:width+24).fixedSize(horizontal:false,vertical:true)
                            .background(Color(red:1,green:0.97,blue:0.91))
                        let renderer = ImageRenderer(content:content)
                        renderer.scale = 2
                        guard let cg = renderer.cgImage else { fatalError() }
                        precondition(cg.width == Int((width+24)*2) && cg.height > Int(width*1.46))
                        let name = file.deletingPathExtension().lastPathComponent
                        let image = NSBitmapImageRep(cgImage:cg)
                        let png = image.representation(using:.png,properties:[:])!
                        try png.write(to:work.appendingPathComponent("\(name)-\(i)-\(Int(width)).png"))
                    }
                }
            }
        }
        precondition(games>0 && books>0)
        print("PASS \(games) authored games reached a win and reset, \(books) book illustrations loaded without playable gestures.")
    }

    @MainActor static func verifyLayers() {
        let source = """
        scene AAD6FF 3E4677
        put toy 🎁 50 50 38
        put star ⭐ 90 35 12
        draw toy rect FF0000 0 0 100 100
        draw toy oval 00FF00 50 50 36 34
        draw toy poly 0000FF 50 26 68 60 32 60
        say Paint the triangle!
        on tap toy if score = 0 -> paint toy 3 FFFF00; score 1; say Open the gift!
        on tap toy -> icon toy 🍎; say An apple!; win
        """
        let session = ScriptSession(source:source,book:false)
        guard let frame=session.frame, let actor=frame.actors.first, let tap=session.moves.first else {
            fatalError("Vector scene failed to open")
        }
        precondition(actor.art?.map(\.kind) == ["rect","oval","poly"])
        func pixels(_ actor:StudioOriginal.Actor) -> NSBitmapImageRep {
            let badge = StudioScriptBadge(actor:actor).frame(width:100,height:100)
            let renderer = ImageRenderer(content:badge)
            renderer.scale = 1
            guard let cg = renderer.cgImage else { fatalError("No vector badge") }
            return NSBitmapImageRep(cgImage:cg)
        }
        func rgb(_ bitmap:NSBitmapImageRep,_ x:Int,_ y:Int) -> NSColor {
            guard let color = bitmap.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else {
                fatalError("Missing vector color")
            }
            return color
        }
        // Compare dominant channels because macOS applies the display profile.
        let initial = pixels(actor)
        let box = rgb(initial,4,4), disk = rgb(initial,24,50), triangle = rgb(initial,50,50)
        precondition(box.redComponent > max(box.greenComponent,box.blueComponent) + 0.55)
        precondition(disk.greenComponent > max(disk.redComponent,disk.blueComponent) + 0.55)
        precondition(triangle.blueComponent > max(triangle.redComponent,triangle.greenComponent) + 0.55)
        precondition(session.perform(tap))
        guard let painted = session.frame, let changed = painted.actors.first else { fatalError() }
        let updated = pixels(changed)
        let yellow = rgb(updated,50,50)
        precondition(min(yellow.redComponent,yellow.greenComponent) > yellow.blueComponent + 0.55)
        precondition(rgb(updated,4,4) == box && rgb(updated,24,50) == disk)
        precondition(actor.art?.last?.color == "0000FF" && changed.art?.last?.color == "FFFF00")
        session.reveal()
        precondition(session.hint == tap && session.perform(tap))
        precondition(session.frame?.actors.first?.art == nil && session.frame?.actors.first?.icon == "🍎")
        session.undo()
        precondition(session.frame == painted)
        session.undo()
        precondition(session.frame == frame)
        print("PASS rect, oval and polygon pixels, layer coloring, icon replacement and vector undo.")
    }

    @MainActor static func verifyTargets() {
        let source = """
        scene AAD6FF 3E4677
        put toy 🎁 0 50 6
        put bell 🔔 96 50 6
        put second 🔔 92 50 6
        put hidden 🔔 50 50 8 still hidden
        say Take a gift to the second bell.
        on drop toy bell -> say Try the other bell.
        on drop toy second -> say Ding!; win
        on swipe toy right -> say Move the gift to a bell.
        """
        let session = ScriptSession(source:source,book:false)
        guard let state = session.frame else { fatalError("Missing scene for geometry checks") }
        let ids = Set(state.actors.map(\.id))
        let toy = state.actors[0], bell = state.actors[2]
        let geometry = StudioScriptGeometry(bounds:CGSize(width:300,height:224))
        precondition(geometry.hitBox(toy).width >= 44)
        precondition(geometry.nearest(CGPoint(x:150,y:112),in:state.actors,ids:ids) == nil)
        precondition(state.icon("second") == "🔔 2")
        let drag = geometry.motion("toy",from:geometry.center(toy),to:geometry.center(bell),
                                   state:state,actions:session.moves)
        precondition(drag?.target == "second" && drag?.type == "drop")
        let swipe = geometry.motion("toy",from:geometry.center(toy),to:CGPoint(x:150,y:112),
                                    state:state,actions:session.moves)
        precondition(swipe?.target == "right" && swipe?.type == "swipe")
        precondition(session.frame == state)
        print("PASS small, hidden and overlapping targets, plus drop priority over swipe.")
    }

    @MainActor static func simulate(_ source:String,work:URL?) throws {
        let book = source == day
        let boat = source == trip
        var done = [Bool]()
        let player = StudioScriptBoard(source:source,book:book) { done.append($0) }
        func content(_ active: Bool) -> some View {
            player.environment(\.scenePhase,active ? .active : .inactive)
                .environment(\.colorScheme,.light).environment(\.dynamicTypeSize,.large)
                .padding(14).frame(width:390).fixedSize(horizontal:false,vertical:true)
                .background(Color(red:1,green:0.97,blue:0.91))
        }
        let host = NSHostingView(rootView:content(true))
        let rect = NSRect(origin:.zero,size:host.fittingSize)
        let window = NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        host.frame=rect
        window.contentView=host
        defer { window.contentView=nil }
        func cycle(_ wait:Double = 0.065) {
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:Date().addingTimeInterval(wait))
            host.layoutSubtreeIfNeeded()
        }
        func snap(_ title:String) throws {
            guard let work else {return}
            cycle(0.28)
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in:host.bounds) else {fatalError()}
            host.cacheDisplay(in:host.bounds,to:bitmap)
            let data = bitmap.representation(using:.png,properties:[:])!
            try data.write(to:work.appendingPathComponent(title+".png"))
        }
        func press(_ title:String) { TestControls.control.send(title); cycle() }
        func move(_ xy:CGFloat...) { TestControls.motion.send(xy); cycle() }
        cycle()
        precondition(rect.width == 390 && rect.height > 253)
        if book {
            try snap("story")
            press("Hint")
            move(10,25,44,55)
            precondition(done.isEmpty)
            return
        }
        if boat {
            try snap("boat")
            host.rootView=content(false)
            cycle()
            move(30,70,30,20)
            precondition(done.isEmpty)
            host.rootView=content(true)
            cycle()
            move(30,70,50,71)
            precondition(done.isEmpty)
            move(30,70,30,20)
            precondition(done == [true])
            press("Reset")
            precondition(done == [true,false])
            press("Moves")
            cycle()
            TestControls.choice.send(0)
            cycle()
            precondition(done == [true,false,true])
            return
        }
        try snap("garden")
        move(20,50,79,60)
        precondition(done.isEmpty)
        move(79,60,79,60)
        press("Hint")
        try snap("hint")
        precondition(done.isEmpty)
        move(20,50,79,60)
        cycle(0.22)
        try snap("honey")
        precondition(done == [true])
        move(20,50,79,60)
        precondition(done == [true])
        press("Undo")
        precondition(done == [true,false])
        move(20,50,20,50)
        try snap("choice")
        move(79,60,79,60)
        precondition(done == [true,false,true])
        print("PASS coordinate handlers, hint, no auto-completion, undo, repeated win and two-tap drop.")
    }
}
