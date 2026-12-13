"""Run the iPhone scene's collision, swipe, life, power and finale code on macOS.

Use 'python3 tests/fruit-checks.py [project]'. The only substitutes are macOS
art loading, a touch with supplied coordinates and a record spy.
"""
import subprocess, sys, tempfile
from pathlib import Path
root = (Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1])/'SonaNativePreview'
d = root/'Sources'
src = (d/'FruitSliceView.swift').read_text()
progress = src[src.index('private struct FruitSliceStageProgress'):src.index('private final class FruitSliceGame')]
scene = src[src.index('private final class FruitSliceScene'):].replace('override func touches','func touches').replace('override func didMove(to view: SKView)', 'func prepareArtwork()').replace('SKSpriteNode(imageNamed:', 'sprite(named:')
power = (d/'NativeArcadePowerBoard.swift').read_text().split('struct NativeArcadePowerEffect:')[1].split('private struct NativeArcadePowerEffectKey')[0]
setup = '''
import AppKit
import SpriteKit
import Foundation
class UITouch: NSObject { var point: CGPoint = .zero; func location(in scene: SKScene) -> CGPoint { point } }
typealias UIEvent = NSEvent
class NativeArcadeRoundRecord {
    var row = 0
    func recordMove(qualifies: Bool) -> Int { row = qualifies ? row+1 : 0; return row }
}
func sprite(named name: String) -> SKSpriteNode {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1]+"/"+name+".imageset")
    let file = try! FileManager.default.contentsOfDirectory(at:dir, includingPropertiesForKeys:nil).first{ ["png","jpg"].contains($0.pathExtension) }!
    return SKSpriteNode(texture:SKTexture(image:NSImage(contentsOf:file)!))
}
'''
test = '''
extension FruitSliceScene {
    @MainActor func validateLightning(_ level: Int, reduced: Bool) -> Set<String> {
        var failures = Set<String>()
        let spy = NativeArcadeRoundRecord()
        configure(level: level, record: spy)
        setReduceMotion(reduced)
        prepareArtwork()
        prepareHearts(2)
        enablesLives = true
        var finishes = 0
        onFinish = { finishes += 1 }
        func tick(_ count: Int, at start: TimeInterval) {
            for i in 0...count { update(start + Double(i)/60) }
        }
        let first = fruit[0].node
        let carry = NativeArcadePowerEffect(speed:0.55, revision:1)
        setPower(carry, allowBurst:false)
        setPower(carry, allowBurst:true)
        setPower(.init(revision:1), allowBurst:true)
        setPower(.init(suppressesAudio:true, revision:1), allowBurst:true)
        setPower(.init(revision:1), allowBurst:true)
        if fruit.count != 1 { failures.insert("A carried power or unanswered prompt launched a burst") }
        let earned = NativeArcadePowerEffect(speed:0.55, revision:2)
        setPower(earned, allowBurst:true)
        setPower(earned, allowBurst:true)
        let extras = fruit.filter { $0.isBonus }
        if extras.count != 5 || extras.filter({ $0.gold }).count != 1 {
            failures.insert("One accepted turn must launch one five-fruit fan")
            return failures
        }
        isPaused = true
        tick(60, at:0)
        if progress.slicedFruit != 0 || wavePlay > 0 { failures.insert("Paused scene advanced") }
        isPaused = false
        resetClock()
        tick(36, at:10)
        if progress.bonusSliced != 3 || spy.row != 3 { failures.insert("Lightning did not split three bonus fruit exactly once") }
        if !fruit.contains(where: { $0.node === first }) || progress.wavePoints != 0 || progress.normalSliced != 0 ||
            finishes != 0 || lives.hearts != 2 || progress.giantCuts != 0 { failures.insert("Lightning changed ordinary play") }
        if !fruit.contains(where: { $0.gold && $0.isBonus }) { failures.insert("Golden bonus lost") }
        if children.contains(where: { $0.name == "super-slice-bolt" }) == reduced {
            failures.insert("Full sweep must be drawn only with motion on")
        }
        let count = thrown
        setPower(carry, allowBurst:true)
        setPower(earned, allowBurst:true)
        if thrown != count { failures.insert("Replayed or older revision launched again") }
        restart()
        setPower(.init(speed:0.55, revision:3),allowBurst:true)
        setPower(.init(revision:3),allowBurst:true)
        tick(36, at:20)
        if progress.bonusSliced > 0 { failures.insert("A cancelled power still struck") }
        restart()
        setPower(.init(speed:0.55, revision:4),allowBurst:true)
        // Remove a target with a real swipe immediately before the arc.
        let p = fruit.first(where:{ $0.isBonus })!.node.position
        let t = UITouch()
        t.point = CGPoint(x:p.x-10,y:p.y)
        touchesBegan([t],with:nil)
        t.point = CGPoint(x:p.x+10,y:p.y)
        touchesEnded([t],with:nil)
        if progress.bonusSliced != 1 { failures.insert("Fan overlaps before the first strike") }
        tick(36,at:30)
        if progress.bonusSliced != 3 { failures.insert("Swipe before strike caused missing or duplicate cuts") }
        restart()
        setPower(.init(speed:0.55, revision:5), allowBurst:true)
        progress.endNormal(at:stroke)
        if progress.isFinale { serveFinale() }
        reportProgress()
        setPower(.init(speed:0.55, revision:6), allowBurst:true)
        tick(36,at:40)
        if progress.slicedFruit != 0 || progress.giantCuts != 0 || finishes != (progress.isFinale ? 0 : 1) {
            failures.insert("A late power leaked across the end of the wave")
        }
        return failures
    }

    @MainActor func validate(_ level: Int) -> Set<String> {
        var failures = Set<String>()
        let spy = NativeArcadeRoundRecord()
        configure(level: level, record: spy)
        prepareArtwork()
        precondition(jungle.parent === self && jungle.zPosition < fruit[0].node.zPosition)
        precondition(jungle.frame.contains(CGRect(origin:.zero, size:size)))
        var completions = 0
        onFinish = { completions += 1 }
        let t = UITouch()
        func drag(_ point: CGPoint) {
            t.point = CGPoint(x:point.x-30,y:point.y)
            touchesBegan([t], with:nil)
            t.point = CGPoint(x:point.x+30,y:point.y)
            touchesEnded([t], with:nil)
        }
        t.point = fruit[0].node.position
        touchesBegan([t],with:nil); touchesEnded([t],with:nil)
        precondition(progress.slicedFruit==0)
        // One diagonal swipe across multiple frames should never duplicate the cut.
        drag(fruit[0].node.position)
        precondition(spy.row == 1)
        throwFruit(bonus:true, gold:true)
        fruit[0].node.position = CGPoint(x:110,y:180)
        drag(fruit[0].node.position)
        precondition(progress.normalSliced == 1)
        if spy.row != 2 { failures.insert("Super Slice fruit lost from streak") }
        throwFruit(gold:true)
        fruit[0].node.position = CGPoint(x:100,y:160)
        drag(fruit[0].node.position)
        var regularNeeded = 0
        while !progress.normalEnded {
            if fruit.isEmpty { throwFruit() }
            fruit[0].node.position = CGPoint(x:90,y:150)
            drag(fruit[0].node.position)
            regularNeeded += 1
            precondition(regularNeeded <= progress.normalGoal)
        }
        if regularNeeded != progress.normalGoal - 4 { failures.insert("Gold fruit only worth one wave point") }
        if progress.giantGoal > 0 {
            let original = size
            size = CGSize(width:320,height:500)
            if !frame.contains(fruit[0].node.position) { failures.insert("Watermelon offscreen after resize") }
            size = original
            let p = fruit[0].node.position
            t.point = CGPoint(x:p.x-30,y:p.y)
            touchesBegan([t],with:nil)
            for dx in [30,-30,30] { t.point = CGPoint(x:p.x+CGFloat(dx),y:p.y); touchesMoved([t],with:nil) }
            touchesEnded([t],with:nil)
            precondition(progress.giantCuts == 1)
            for _ in 1..<progress.giantGoal { drag(fruit[0].node.position) }
        }
        precondition(completions==1 && progress.isComplete)
        restart()
        precondition(jungle.parent === self && progress.slicedFruit==0 && fruit.count==1)
        enablesLives = true
        prepareHearts(1)
        drag(fruit[0].node.position)
        let beforePrompt = spy.row
        precondition(beforePrompt > 0)
        func drop() {
            throwFruit()
            let i = fruit.count - 1
            fruit[i].node.position.y = -500
            fruit[i].velocity.dy = -20
        }
        setPower(.init(speed:1, suppressesAudio:true, revision:1),allowBurst:false)
        drop(); update(1)
        if spy.row != beforePrompt { failures.insert("Miss during spoken power prompt cleared streak") }
        precondition(lives.hearts == 1)
        setPower(.init(),allowBurst:false)
        drop(); update(2)
        precondition(lives.hearts == 0 && spy.row == 0)
        restoreLife()
        precondition(lives.hearts == 3)
        return failures
    }
}
@main struct Demo {
    @MainActor static func main(){
        var failures = Set<String>()
        for size in [CGSize(width:320,height:568),CGSize(width:390,height:844),CGSize(width:834,height:1194)] {
            for level in 1...3 {
                for stage in 0..<3 {
                    let scene = FruitSliceScene(stage:stage)
                    scene.size = size
                    failures.formUnion(scene.validate(level))
                    for reduced in [false,true] {
                        let powered = FruitSliceScene(stage:stage)
                        powered.size = size
                        failures.formUnion(powered.validateLightning(level, reduced:reduced))
                    }
                }
            }
            print("Checked all 3 levels and waves at", size)
        }
        for f in failures.sorted() { print("FAIL",f) }
        if !failures.isEmpty { exit(1) }
    }
}
'''
with tempfile.TemporaryDirectory() as work:
    path = Path(work)
    srcpath = path/'check.swift'
    srcpath.write_text(setup+(d/'NativeArcadeDifficulty.swift').read_text()+(d/'NativeArcadeMotionClock.swift').read_text()+'struct NativeArcadePowerEffect:'+power+progress+scene+test)
    cmd = ['xcrun','swiftc','-parse-as-library','-module-cache-path',str(Path(tempfile.gettempdir())/'sona-fruit-cache'),str(srcpath),'-o',str(path/'check')]
    subprocess.run(cmd,check=True)
    sys.exit(subprocess.run([cmd[-1],str((root/'Assets.xcassets').resolve())]).returncode)
