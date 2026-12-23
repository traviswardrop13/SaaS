import Foundation
@main enum JourneyChecks {
    static func reject(_ run:() throws -> Void) {
        do {try run();fatalError("Invalid journey accepted")}catch{}
    }
    @MainActor static func main() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:dir)}
        let owner=StudioOwner(origin:"app",slot:"one",fingerprint:"local",preview:true)
        let second=StudioOwner(origin:"app",slot:"two",fingerprint:"local",preview:true)
        let store=StudioLibrary(root:dir)
        func bind(_ who:StudioOwner){store.bind(StudioContext(owner:who,connection:nil))}
        bind(owner)
        var world=try JourneyLog.lantern()
        precondition(world.episodes.count==3 && world.next==0 && world.rewards.isEmpty)
        var interrupted=world
        try interrupted.advance(0,round:0)
        let close=interrupted.episodes.removeLast()
        try interrupted.add(close.activity,playNext:true)
        let recovered=try JourneyLog.read(interrupted.encoded())
        precondition(recovered.episodes.first?.id==close.id && recovered.episodes[1].cleared==1)
        reject {try world.finish(1,right:true)}
        reject {try world.advance(0,round:2)}
        reject {try world.finish(0)}
        for r in 0..<4 {try world.advance(0,round:r)}
        precondition(world.next==1 && world.rewards.count==1)
        try world.finish(1,right:true)
        let prompt=try world.sequel(idea:"Find a pearl.",kind:"game",sound:"R",label:"Miriam")
        precondition(prompt.idea.contains("owl") && !prompt.idea.contains("whale") && prompt.previous==nil)
        reject {_ = try world.sequel(idea:"Find Miriam.",kind:"game",sound:"R",label:"Miriam")}
        try world.finish(1,right:false)
        precondition(world.rewards.count==2 && world.episodes[1].endings==3)
        let newIdea=try world.sequel(idea:"Look for the gold.",kind:"book",sound:"R",label:"Miriam")
        precondition(newIdea.idea.contains("whale") && !newIdea.idea.contains("owl"))
        let game=world.episodes[0].activity,book=world.episodes[1].activity
        let step=game.steps[0]
        world.png=Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        world.episodes[0].casting["0"]="hero"
        let payload=try world.encoded()
        try store.writeJourney(payload,owner:owner)
        precondition(store.journeyCasting(game,owner:owner,step:step)==nil)
        try store.save(game,owner:owner)
        try store.save(book,owner:owner)
        precondition(store.journeyCasting(game,owner:owner,step:step)?.png==world.png)
        precondition(store.journeyCasting(book,owner:owner,step:book.fork!.alternate[0])?.actorID=="hero")
        precondition(store.journeyCasting(game,owner:owner,step:book.steps[0])==nil)
        precondition(store.journeyCasting(game,owner:second,step:step)==nil)
        let restored=try JourneyLog.read(store.readJourney(owner:owner)!)
        precondition(world==restored && restored.next==2)
        reject {try store.writeJourney(payload,owner:second)}
        bind(second)
        let fresh=try store.readJourney(owner:second)
        precondition(fresh==nil)
        reject {_ = try store.readJourney(owner:owner)}
        try store.writeJourney(payload,owner:second)
        try store.setPreferences(.forget,owner:second)
        let erased=try store.readJourney(owner:second)
        guard let erased else {fatalError("Memory reset removed saved creative work")}
        let reset=try JourneyLog.read(erased)
        precondition(reset.next==0 && reset.episodes.map(\.activity)==world.episodes.map(\.activity) &&
            reset.episodes.allSatisfy{$0.endings==0 && !$0.right && $0.cleared==0})
        try store.setPreferences(.remember(false),owner:second)
        reject {try store.writeJourney(payload,owner:second)}
        bind(owner)
        let preserved=try store.readJourney(owner:owner)
        precondition(preserved==payload)
        try store.erase(owner)
        bind(owner)
        let gone=try store.readJourney(owner:owner)
        precondition(gone==nil)
        var damaged=world
        damaged.episodes[0].cleared=600
        reject {_ = try JourneyLog.read(JSONEncoder().encode(damaged))}
        damaged=world
        damaged.png=Data([0,1,2])
        reject {_ = try damaged.encoded()}
        reject {_ = try JourneyLog.read(Data(repeating:0,count:2_000_000))}
        print("PASS Journey unlocks, branch memory, prompt privacy, independent siblings, forget, erasure and corrupted files")
    }
}
