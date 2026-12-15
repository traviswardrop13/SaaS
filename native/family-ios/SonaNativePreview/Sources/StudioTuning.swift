#if DEBUG || SONA_STUDIO
import Foundation

/// Local editing is deliberately narrower than creating a new activity.
/// Captions, practice words, story paths, game identities and target sounds
/// are immutable. Saved creations always get their own identity.
struct StudioTuning {
    enum Edit {
        case pose(String), weather(String), motif(String), layout(Int)
        case goal(Int), variant(Int), reward(String), obstacle(String)
        case shuffle
    }
    private struct Snapshot {
        let value:StudioActivity
        let index:Int
        let alternate:Bool
    }
    let original:StudioActivity
    private(set) var current:StudioActivity
    private(set) var index=0
    private(set) var alternate=false
    private var snapshots:[Snapshot]=[]
    init(_ item:StudioActivity) { original=item; current=item }

    var reading:StudioActivity { current.reading(alternate:alternate) }
    var level:StudioLevel? { current.levels?[index] }
    var changed:Bool { original != current }
    var canUndo:Bool { !snapshots.isEmpty }
    var scene:StudioScene? { reading.steps[index].scene }
    var easy:Bool { current.worldDesign.difficulty=="easy" }
    var challenges:[String] {
        guard !easy, let level else { return [] }
        switch level.engine {
        case "cook": return ["none","wind","fog"]
        case "crane": return ["none","wind"]
        case "volley","hoops": return ["none","wind","current","fog"]
        case "skate","putt","bowling": return StudioRules.obstacles
        case "dig": return ["none","rocks"]
        case "fish": return ["none","current"]
        case "pet","farm": return ["none","wind","rocks"]
        case "sail": return StudioRules.obstacles
        default: return []
        }
    }

    mutating func visit(_ index:Int,alternate:Bool=false) {
        guard current.steps.indices.contains(index) else { return }
        self.index=index
        self.alternate=alternate && current.fork != nil && index>=2
    }
    mutating func reset() {
        if changed { remember() }
        current=original
    }
    mutating func undo() {
        guard let last=snapshots.popLast() else { return }
        current=last.value
        visit(last.index,alternate:last.alternate)
    }
    private mutating func remember() {
        snapshots=Array(snapshots.suffix(19))+[Snapshot(value:current,index:index,alternate:alternate)]
    }
    mutating func apply(_ edit:Edit) {
        guard var scene, current.isValid else { return }
        var stage=level
        switch edit {
        case .pose(let pose): scene.pose=pose
        case .layout(let layout): scene.layout=layout
        case .weather(let weather): scene.weather=weather
        case .motif(let motif): scene.motif=motif
        case .variant(let variant): stage?.variant=variant
        case .goal(let goal):
            guard !easy || goal<=3 else {return}
            stage?.goal=goal
        case .obstacle(let obstacle):
            guard challenges.contains(obstacle) else {return}
            stage?.obstacle=obstacle
        case .reward(let reward): stage?.reward=reward
        case .shuffle:
            scene.key=scene.key % 999999+1
            scene.layout=(scene.layout+1)%4
            if let last=stage?.seed { stage?.seed=(last+7919)%999999+1 }
        }
        guard scene.isValid else {return}
        var pages=current.steps, fork=current.fork, levels=current.levels
        if let pair=fork, alternate {
            var other=pair.alternate
            other[index-2].scene=scene
            fork=StudioFork(left:pair.left,right:pair.right,alternate:other)
        } else { pages[index].scene=scene }
        if var updated=stage {
            updated.scene=scene
            guard updated.isValid else {return}
            levels?[index]=updated
        }
        let next=StudioActivity(id:current.id,kind:current.kind,title:current.title,sound:current.sound,
            buddy:current.buddy,world:current.world,play:current.play,interests:current.interests,steps:pages,
            design:current.design,levels:levels,fork:fork)
        guard next != current, next.isValid else {return}
        remember()
        current=next
    }
    func copy()->StudioActivity {
        StudioActivity(id:UUID().uuidString.lowercased(),kind:current.kind,title:current.title,sound:current.sound,
            buddy:current.buddy,world:current.world,play:current.play,interests:current.interests,steps:current.steps,
            design:current.design,levels:current.levels,fork:current.fork)
    }
}
#endif
