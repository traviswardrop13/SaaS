import AppKit
import SwiftUI

private final class TemporaryReviewDefaults: UserDefaults {
    var raw: Data?
    override func set(_ value: Any?, forKey key: String) { raw = value as? Data }
    override func data(forKey key: String) -> Data? { raw }
}

@main enum ReviewScreens {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let pairs=ReviewPair.load(), store=ReviewStore(defaults:TemporaryReviewDefaults())
        precondition(pairs.count==50)
        let folder=URL(fileURLWithPath:CommandLine.arguments[1])
        func project(_ id:String) -> ReviewPair {pairs.first{$0.id==id}!}
        func render<V:View>(_ v:V,_ width:CGFloat,_ height:CGFloat,_ name:String,_ large:Bool=false) throws {
            let view=v.environment(\.scenePhase,.active).environment(\.colorScheme,.light)
                .environment(\.dynamicTypeSize,large ? .accessibility1 : .large)
                .frame(width:width,height:height).fixedSize().background(Color.white)
            let host = NSHostingView(rootView:view)
            let bounds = NSRect(x:0,y:0,width:width,height:height)
            let shell = NSWindow(contentRect:bounds,styleMask:.borderless,backing:.buffered,defer:false)
            shell.isReleasedWhenClosed=false
            shell.contentView=host
            host.frame=bounds
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:Date().addingTimeInterval(0.2))
            host.displayIfNeeded()
            guard let bitmap=host.bitmapImageRepForCachingDisplay(in:bounds) else { fatalError("Cache unavailable") }
            host.cacheDisplay(in:bounds,to:bitmap)
            guard let png=bitmap.representation(using:.png,properties:[:]) else {fatalError(name)}
            shell.contentView=nil
            shell.close()
            try png.write(to:folder.appendingPathComponent(name+".png"))
        }
        let shelf=ReviewShelf(pairs:pairs,store:store,open:{ _,_,_ in },sound:.constant(false))
        try render(shelf,1032,770,"shelf")
        try render(shelf,390,844,"phone")
        try render(shelf,320,640,"narrow",true)
        store.flip(.art,id:"48",page:2)
        store.complete("16",page:0)
        let freshStore=ReviewStore(defaults:TemporaryReviewDefaults())
        let empty=ReviewReport.html(pairs:pairs,store:freshStore)
        precondition(empty.contains("No reviews started") && !empty.contains("A3"))
        freshStore.visit("38",earlier:true,page:2)
        freshStore.flip(.direction,id:"38",earlier:true,page:7)
        freshStore.flip(.art,id:"48",page:2)
        let report=ReviewReport.html(pairs:pairs,store:freshStore)
        precondition(report.contains("Instructions") && report.contains("Artwork"))
        precondition(report.contains("Path B") && report.contains("Page 4") && report.contains("Picture 3"))
        precondition(report.contains(project("38").earlier.manuscript.title))
        for p in pairs {precondition(!report.contains(p.current.brief.idea))}
        precondition(!report.contains("<script") && !report.contains("https://") && !report.contains("http://"))
        try report.write(to:folder.appendingPathComponent("test-report.html"),atomically:true,encoding:.utf8)
        let ordered=ReviewQuery().visible(pairs,store:store)
        precondition(ordered.count==50 && Set(ordered.map(\.id)).count==50)
        var q=ReviewQuery()
        q.category="book"
        precondition(q.visible(pairs,store:store).count==10)
        q.category="";q.mode = .flagged
        precondition(q.visible(pairs,store:store).map(\.id)==["48"])
        q.earlier=true;precondition(q.visible(pairs,store:store).isEmpty)
        q.earlier=false;q.mode = .fixed
        precondition(q.visible(pairs,store:store).count==8)
        q.mode = .all; q.query = "guitar"
        precondition(q.visible(pairs,store:store).contains{$0.id=="25"})
        for id in ["16","38","48"] {
            let v = ReviewPlayer(pair:project(id),store:store,startEarlier:false,onClose:{},onNext:{_ in})
            try render(v,1032,772,"wide"+id)
            try render(v,390,844,"small"+id)
        }
        print("PASS shelf search, new/earlier flags, categories, fixed set, narrow and large views, all three activity types")
    }
}
