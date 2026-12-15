import SwiftUI
import AppKit
import Combine

// The staged copies of the views use the same enabled state and action
// closures as the app. This adapter does not expose a control in the app.
@MainActor enum ShellProbe {
    static var tap=PassthroughSubject<String,Never>()
    static var poll=PassthroughSubject<Void,Never>()
    static var mode=PassthroughSubject<Int,Never>()
    static var text=PassthroughSubject<String,Never>()
    static var change=PassthroughSubject<String,Never>()
    static var step=PassthroughSubject<Void,Never>()
    static var controls=[String:Bool]()
    static var fired=0
    static var moves=0
    static func release() {
        // AppKit may retain the last body briefly after the window closes.
        // Remote test commands must reach just the current window.
        tap.send(completion:.finished); tap = .init()
        poll.send(completion:.finished); poll = .init()
        mode.send(completion:.finished); mode = .init()
        text.send(completion:.finished); text = .init()
        change.send(completion:.finished); change = .init()
        step.send(completion:.finished); step = .init()
    }
}

@MainActor struct QAButton<Label:View>:View {
    let key:String
    let action:()->Void
    let label:Label
    @Environment(\.isEnabled) private var enabled
    init(_ key:String, action:@escaping ()->Void,@ViewBuilder label:()->Label){
        self.key=key;self.action=action;self.label=label()
    }
    init(_ key:String,_ name:String,action:@escaping ()->Void) where Label==Text {
        self.key=key;self.action=action;label=Text(name)
    }
    var body:some View {
        Button(action:action) {label}
            .onReceive(ShellProbe.tap){ requested in
                if key==requested && enabled { ShellProbe.fired+=1; action() }
            }
            .onReceive(ShellProbe.poll) {
                precondition(ShellProbe.controls[key]==nil,"Duplicated shell button "+key)
                ShellProbe.controls[key]=enabled
            }
    }
}

@main @MainActor enum StudioJourneyShellChecks {
    static var stored:Data?
    static var writes=0
    static var brief:StudioOriginalBrief?
    static var edited:StudioActivity?
    static let root=URL(fileURLWithPath:CommandLine.arguments[1])
    static let small=CommandLine.arguments[2]=="compact"
    static let size=small ? CGSize(width:390,height:844):CGSize(width:760,height:850)
    static let label="PrivateStudent"
    static var window:NSWindow!
    static var view:NSView!

    static func mount(remembers:Bool=true) {
        let storage=JourneyStorage(remembers:remembers,read:{stored},write:{data in
            precondition(remembers)
            guard let data else {fatalError("Unexpected deletion")}
            _ = try JourneyLog.read(data)
            precondition(!String(decoding:data,as:UTF8.self).contains(label))
            stored=data;writes+=1
        })
        let content=StudioJourneyView(storage:storage,choices:["R","L"],initialSound:"R",label:label,
            available:[],edit:{edited=$0},compose:{brief=$0})
            .frame(width:size.width,height:size.height)
            .environment(\.scenePhase,.active)
            .environment(\.studioQuestVolume,0)
            .environment(\.colorScheme,.light)
        view=NSHostingView(rootView:content)
        window=NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView=view
        settle(0.35)
    }
    static func unmount() {
        ShellProbe.release()
        window.contentView=nil;view=nil;window=nil
        RunLoop.current.run(until:Date().addingTimeInterval(0.1))
    }
    static func settle(_ duration:TimeInterval=0.17) {
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until:Date().addingTimeInterval(duration))
        view.layoutSubtreeIfNeeded()
        ShellProbe.controls=[:]
        ShellProbe.poll.send()
    }
    static func expect(_ key:String,_ enabled:Bool?=true) {
        precondition(ShellProbe.controls[key]==enabled,"Expected \(key) = \(String(describing:enabled)), got \(ShellProbe.controls)")
    }
    static func press(_ key:String) {
        expect(key)
        ShellProbe.fired=0
        ShellProbe.tap.send(key)
        precondition(ShellProbe.fired==1,key)
        settle()
    }
    static func solve() {
        expect("next",nil)
        for _ in 0..<16 {
            let before=ShellProbe.moves
            ShellProbe.step.send()
            settle(0.1)
            precondition(ShellProbe.moves==before+1,"Missing or duplicated player")
            if ShellProbe.controls["next"]==true {return}
        }
        fatalError("No finish after sixteen legal moves")
    }
    static func capture(_ title:String) throws {
        settle()
        let bounds=view.bounds
        precondition(bounds.width==size.width && bounds.height==size.height)
        let image=view.bitmapImageRepForCachingDisplay(in:bounds)!
        view.cacheDisplay(in:bounds,to:image)
        guard let data=image.representation(using:.png,properties:[:]),data.count>9000 else {fatalError("Empty screenshot "+title)}
        try data.write(to:root.appendingPathComponent(title+".png"))
        print(title, ShellProbe.controls.filter{$0.value}.keys.sorted())
        fflush(stdout)
    }
    static func main() throws {
        _=NSApplication.shared
        mount()
        expect("chapter-0");expect("chapter-1",false);expect("chapter-2",false)
        precondition(stored==nil && writes==0)
        try capture("01-map")
        press("chapter-0")
        try capture("02-original")
        solve();press("next")
        let original=try JourneyLog.read(stored!)
        precondition(writes==1 && original.episodes[0].cleared==1)
        press("map");press("create")
        expect("build",false)
        try capture("03-rules")
        ShellProbe.text.send("Tap the star and send a message to "+label)
        settle();press("build");expect("append",nil)
        let custom="In the forest, tap the blue star twice, then drag the fox to the moon."
        ShellProbe.text.send(custom);settle();press("build")
        expect("append");expect("addMove",false)
        try capture("04-draft")
        ShellProbe.change.send("swipe the fox up");settle();press("addMove")
        expect("append");expect("undo");press("undo")
        expect("append");expect("undo",nil)
        precondition(writes==1 && edited==nil && brief==nil)
        press("append")
        let added=try JourneyLog.read(stored!)
        let expected=try StudioJourneyRules.build(custom,sound:"R")
        precondition(added.episodes.count==4 && added.next==0)
        precondition(added.episodes[0].activity.steps==expected.steps,"New work should play immediately")
        precondition(added.episodes[1].id==original.episodes[0].id && added.episodes[1].cleared==1)
        expect("map")
        try capture("05-play")
        for i in 1...4 {
            solve();press("next")
            let log=try JourneyLog.read(stored!)
            precondition(log.episodes[0].cleared==i && log.episodes[1].cleared==1)
        }
        expect("done")
        try capture("06-complete")
        press("done")
        expect("chapter-0");expect("chapter-1");expect("chapter-2",false)
        precondition(writes==6)
        unmount();mount()
        let restored=try JourneyLog.read(stored!)
        precondition(restored.next==1 && restored.rewards==[expected.title])
        try capture("07-return")
        press("chapter-1");solve();press("next")
        let resumed=try JourneyLog.read(stored!)
        precondition(resumed.episodes[1].cleared==2 && resumed.episodes[0].done)
        press("map");press("create");ShellProbe.mode.send(1);settle()
        ShellProbe.text.send("A boat finds a floating bakery.");settle()
        press("previewRequest");expect("continue")
        try capture("08-follow-up")
        precondition(brief==nil)
        press("continue")
        precondition(brief?.idea.contains("floating bakery")==true && brief?.idea.contains(label)==false)
        precondition(writes==7 && edited==nil)
        unmount()
        stored=nil
        mount(remembers:false)
        press("chapter-0");solve();press("next");press("map")
        precondition(stored==nil && writes==7)
        unmount()
        print("PASS map gates, real rule creation and undo, immediate play, \(ShellProbe.moves) playable moves, original progress restored, sequel request, memory off")
    }
}
