import SwiftUI
import AppKit
import Combine

// Offscreen test adapters. These symbols never enter the app target.
private let project = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
@MainActor func art(_ name: String) -> Image {
    let folder = project.appendingPathComponent("SonaNativePreview/Assets.xcassets/" + name + ".imageset")
    let files = try! FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
    let file = files.first { ["webp","png","jpg","jpeg"].contains($0.pathExtension) }!
    return Image(nsImage:NSImage(contentsOf:file)!)
}

struct NativeSetupArtworkImage: View {
    let path: String
    var contentMode: ContentMode = .fit
    var body: some View {
        let file = project.appendingPathComponent("Artwork/" + String(path.dropFirst("/assets/".count)))
        Image(nsImage:NSImage(contentsOf:file)!).resizable().aspectRatio(contentMode:contentMode)
    }
}

@MainActor enum Controls {
    static let send = PassthroughSubject<String,Never>()
    static let note = PassthroughSubject<Int,Never>()
}

@main struct StudioQuestViewChecks {
    private static let engines = ["crane","dig","circuits","band","sail"]
    private static var out: URL? { CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) } }

    @MainActor static func main() throws {
        _ = NSApplication.shared
        let steps = ["⚡️","🌸","🚀","🦕"].map { StudioStep(text:"Ride with me.",word:"ride",emoji:"🚂",item:$0,world:"mountain") }
        let design = StudioDesign(vehicle:"boat",palette:"berry",difficulty:"tricky",mission:"deliver",hero:"dino")
        let activity = StudioActivity(id:"local",kind:"game",title:"Trip",sound:"R",buddy:"dino",world:"mountain",
            play:"world",interests:["space","dinosaurs"],steps:steps,design:design)
        for engine in engines {
            let scene = StudioScene(motif:"rocket",weather:"stars",pose:"rest",layout:1,key:125781)
            let level = StudioLevel(engine:engine,goal:5,variant:1,seed:901976,obstacle:"rocks",reward:"gem",scene:scene)
            try exercise(level,activity:activity)
            if let out {
                for variant in 0..<3 {
                    var sample = level
                    sample.variant = variant
                    sample.scene.weather = ["sunset","snow","rain"][variant]
                    sample.scene.motif = ["dino","boat","guitar"][variant]
                    let width: CGFloat = [320,390,532][variant]
                    let view = StudioQuestBoard(activity:activity,level:sample,index:variant,
                        simple:variant == 0,paints:[:],onReady:{ _ in fatalError("A static board completed") })
                        .environment(\.scenePhase,.active).environment(\.colorScheme,.light)
                        .environment(\.dynamicTypeSize,variant == 0 ? .accessibility1 : .large)
                        .padding(16).frame(width:width).fixedSize(horizontal:false,vertical:true)
                        .background(SonaPalette.paper)
                    let renderer = ImageRenderer(content:view)
                    renderer.scale = 2
                    guard let image = renderer.cgImage else { fatalError("Unable to render \(engine)") }
                    let bitmap = NSBitmapImageRep(cgImage:image)
                    precondition(bitmap.pixelsWide == Int(width)*2 && bitmap.pixelsHigh > 360)
                    try save(bitmap,to:out.appendingPathComponent("variant-\(engine)-\(variant).png"))
                }
            }
        }
    }

    @MainActor private static func save(_ bitmap: NSBitmapImageRep, to path: URL) throws {
        try bitmap.representation(using:.png,properties:[:])!.write(to:path)
    }

    @MainActor private static func exercise(_ level: StudioLevel, activity: StudioActivity) throws {
        let engine = level.engine
        var callbacks = [Bool]()
        let game = StudioQuestBoard(activity:activity,level:level,index:0,simple:false,paints:[:]) { callbacks.append($0) }
        func content(_ phase: ScenePhase) -> some View {
            game.environment(\.scenePhase,phase).environment(\.colorScheme,.light).environment(\.dynamicTypeSize,.large)
                .padding(16).frame(width:390).fixedSize(horizontal:false,vertical:true).background(SonaPalette.paper)
        }
        let host = NSHostingView(rootView:content(.active))
        let rect = NSRect(origin:.zero,size:host.fittingSize)
        let window = NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        host.frame = rect
        window.contentView = host
        defer { window.contentView = nil }
        func cycle(_ duration: Double = 0.06) {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:Date().addingTimeInterval(duration))
            host.layoutSubtreeIfNeeded()
        }
        func stamp(_ phase: String) throws {
            guard let out else { return }
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            let rect = host.bounds
            guard let image = host.bitmapImageRepForCachingDisplay(in:rect) else { fatalError("Missing canvas") }
            host.cacheDisplay(in:rect,to:image)
            try save(image,to:out.appendingPathComponent("host-\(engine)-\(phase).png"))
        }
        func press(_ label: String) { Controls.send.send(label); cycle() }

        cycle()
        try stamp("before")
        precondition(callbacks.isEmpty)
        switch engine {
        case "crane":
            press("Lower")
            for i in 0..<5 {
                precondition(callbacks.isEmpty)
                press("Line up the hook")
                press("Lower")
                if i == 2 { cycle(0.38); try stamp("mid") }
            }
        case "dig":
            for i in 0..<7 { // five brush passes and two rocks
                precondition(callbacks.isEmpty)
                press("Clear one patch")
                if i == 3 { cycle(0.22); try stamp("mid") }
            }
        case "circuits":
            press("Hint"); press("Turn one"); press("Undo")
            precondition(callbacks.isEmpty)
            for i in 0..<15 where callbacks.isEmpty {
                press("Turn one")
                if i == 2 { cycle(0.25); try stamp("mid") }
            }
        case "band":
            press("Watch")
            cycle(0.52); try stamp("mid")
            press("Stop")
            precondition(callbacks.isEmpty)
            let band = QuestBand(QuestRules(level,simple:false,difficulty:"tricky"))
            Controls.note.send((band.phrase[0]+1)%band.keys)
            cycle()
            for note in band.phrase {
                precondition(callbacks.isEmpty)
                Controls.note.send(note)
                cycle()
            }
            press("Bottles")
            for note in [2,1,3,0,4] { Controls.note.send(note); cycle() }
            press("Undo note"); press("Slow"); press("Twice"); press("Watch"); press("Stop")
        case "sail":
            for i in 0..<5 {
                precondition(callbacks.isEmpty)
                press("Line up with the buoy"); press("Sail")
                if i == 2 { cycle(0.6); try stamp("mid") }
                if i == 4 {
                    host.rootView = content(.inactive)
                    cycle(1.62)
                    precondition(callbacks.isEmpty,"A paused boat advanced")
                    host.rootView = content(.active)
                }
                cycle(1.65)
            }
        default: fatalError("Unexpected engine")
        }
        cycle(0.36)
        try stamp("after")
        precondition(callbacks == [true],"Expected a single completion for \(engine), got \(callbacks)")
        print("PASS",engine,"offscreen SwiftUI controls and completion")
    }
}
