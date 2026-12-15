import AppKit
import SwiftUI

private let checkout = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)

@MainActor func passportArt(_ name: String) -> Image {
    let folder = checkout.appendingPathComponent("SonaNativePreview/Assets.xcassets/" + name + ".imageset")
    let files = try! FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
    let file = files.first { ["webp","png","jpg","jpeg"].contains($0.pathExtension) }!
    return Image(nsImage:NSImage(contentsOf:file)!)
}

struct NativeSetupArtworkImage: View {
    let path: String
    var body: some View {
        let file = checkout.appendingPathComponent("Artwork/" + String(path.dropFirst("/assets/".count)))
        Image(nsImage:NSImage(contentsOf:file)!).resizable().scaledToFit()
    }
}

struct StudioPassportButtonProbe: PrimitiveButtonStyle {
    let key: String
    @MainActor func makeBody(configuration: Configuration) -> some View {
        if StudioPassportGallery.probing {
            let _ = StudioPassportGallery.record(key,action:{ configuration.trigger() })
            configuration.label
        } else {
            configuration.label
        }
    }
}

@main @MainActor enum StudioPassportGallery {
    private static let output = URL(fileURLWithPath:CommandLine.arguments[1])
    static var probing = false
    private static var taps: [String:()->Void] = [:]

    static func record(_ key: String,action: @escaping ()->Void) { taps[key] = action }

    private static func save(_ bitmap: NSBitmapImageRep,_ name: String) throws {
        let url = output.appendingPathComponent(name + ".png")
        try bitmap.representation(using:.png,properties:[:])!.write(to:url)
        print("Rendered",url.lastPathComponent, bitmap.pixelsWide,bitmap.pixelsHigh)
    }

    private static func render(_ content: some View,_ name: String,width: CGFloat = 393,large: Bool = false) throws {
        let view = content.frame(maxWidth:.infinity)
            .foregroundStyle(SonaPalette.ink)
            .font(.system(.body,design:.rounded))
            .environment(\.colorScheme,.light)
            .environment(\.dynamicTypeSize,large ? .accessibility2 : .large)
            .padding(16).frame(width:width).fixedSize(horizontal:false,vertical:true)
            .background(SonaPalette.paper)
        let renderer = ImageRenderer(content:view)
        renderer.scale = 1.5
        let bitmap = NSBitmapImageRep(cgImage:renderer.cgImage!)
        try save(bitmap,name)
    }

    /// Use a private, offscreen window. No event posting, system permissions,
    /// playback, microphone or live accounts. Exercise the SwiftUI closures
    /// that run on tap or VoiceOver activation using the model's legal hints.
    private static func exercise(_ index: Int, _ library: StudioLibrary, _ seat: StudioPassportSeat) throws {
        _ = NSApplication.shared
        probing = true
        let before = library.page(for:seat)!
        let activity = seat.activity
        let seed = activity.islandSeed
        var completed = 0
        let board = StudioPassportBonusView(index:index,activity:activity,paint:[:],simple:false,
                                            round:0, leave:{ fatalError("wrong callback") },win:{
            completed += 1
            precondition(library.finishBonus(index,for:seat))
        })
        .environment(\.scenePhase,.active)
        .environment(\.colorScheme,.light)
        .foregroundStyle(SonaPalette.ink)
        .padding(16).frame(width:390,height:730).background(SonaPalette.paper)
        let host = NSHostingView(rootView:board)
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:390,height:730),
                              styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        defer {
            window.contentView = nil
            taps.removeAll()
            probing = false
        }
        func layout(_ duration: TimeInterval) {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until:Date().addingTimeInterval(duration))
            host.layoutSubtreeIfNeeded()
        }
        func press(_ name: String) {
            guard let trigger = taps[name] else { fatalError("Missing action " + name) }
            trigger()
            layout(0.065)
        }
        layout(0.2)
        precondition(completed == 0)
        switch index {
        case 0:
            var path = StudioPassportTrail(seed:seed,simple:false)
            press("trail-\(path.rocks.first!)")
            precondition(completed == 0)
            while let step = path.hint {
                press("trail-\(step)")
                precondition(path.step(step))
            }
        case 1:
            var sky = StudioPassportLights(seed:seed,simple:false)
            while let star = sky.hint {
                press("light-\(star)")
                precondition(sky.toggle(star))
            }
        default:
            var nest = StudioPassportNest(seed:seed,simple:false)
            press("nest-2")
            precondition(completed == 0)
            while let hop = nest.hint {
                press("nest-\(hop.from)")
                press("nest-\(hop.to)")
                precondition(nest.move(from:hop.from,to:hop.to))
            }
        }
        layout(0.40)
        let after = library.page(for:seat)!
        precondition(completed == 1 && after.wins[index] == 1 && after.stars == before.stars)
        let bitmap = host.bitmapImageRepForCachingDisplay(in:host.bounds)!
        host.cacheDisplay(in:host.bounds,to:bitmap)
        try save(bitmap,"won-\(index)")
        print("PASS SwiftUI interactions for",StudioPassportBonusView.names[index])
    }

    static func main() throws {
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let owner = StudioOwner(origin:"sample",slot:"1",fingerprint:"synthetic",preview:false)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let library = StudioLibrary(root:folder)
        library.bind(.init(owner:owner,connection:nil))
        let initial = StudioBrief(kind:"game",sound:"R",interests:[],tone:"adventure",length:6,play:"world",revision:0)
        let examples = ["A whole world with dinosaurs and space. Explore by rocket!",
                        "A coloring book about the ocean, sharks and whales",
                        "Read a story about unicorns and rainbows"]
        for (i,query) in examples.enumerated() {
            let brief = StudioParser.parse(query,previous:nil,catalog:.shared,defaults:initial)
            let activity = StudioSamples.make(brief)
            precondition(activity.isValid)
            try library.save(activity,owner:owner)
            let seat = library.seat(for:activity,owner:owner)!
            for n in 0...12 {
                if n > 0 { precondition(library.earned(gate:UUID(),sequence:1,for:seat)) }
                guard [0,4,12].contains(n) else { continue }
                if n > 0 { precondition(library.decorate(.sky(n == 4 ? 1 : 2),for:seat)) }
                let page = library.page(for:seat)!
                let home = StudioPassportOverview(activity:activity,page:page,paints:[:],borrowed:i == 1,choices:3,
                    temporary:i == 1,saveFailed:false,editing:.constant(n == 12),
                    choose:{},play:{},decorate:{_ in},startBonus:{_ in})
                try render(home,"island-\(i)-\(n)",width:i == 2 ? 320 : 393)
                if i == 0 && n == 4 { try render(home,"large",width:320,large:true) }
            }
            if i < 2 {
                for index in 0..<3 {
                    let panel = StudioPassportBonusView(index:index,activity:activity,paint:[:],simple:i==1,round:0,leave:{},win:{})
                    try render(panel,"bonus-\(i)-\(index)",width:i == 0 ? 393 : 320)
                }
            }
            if i == 0 {
                let panel = StudioPassportControls(suggest:{_ in}).environment(\.studioPassport,.init(library:library,owner:owner))
                try render(panel,"controls")
                let shortcut = StudioPassportVisitLink().environment(\.studioIslandShortcut,
                    StudioPassportShortcut(library:library,seat:seat,visit:{}))
                try render(shortcut,"visit-link")
                for index in 0..<3 { try exercise(index,library,seat) }
            }
        }
    }
}
