"""Drive the actual endless SpriteKit engine under a deterministic clock on macOS.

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
    if let web = NSImage(contentsOfFile:CommandLine.arguments[1]+"/../../Artwork/crafted/"+name+".webp") {return SKSpriteNode(texture:SKTexture(image:web))}
    let file = try! FileManager.default.contentsOfDirectory(at:dir, includingPropertiesForKeys:nil).first{ ["png","jpg"].contains($0.pathExtension) }!
    return SKSpriteNode(texture:SKTexture(image:NSImage(contentsOf:file)!))
}
'''
test = r'''
extension FruitSliceScene {
    @MainActor func checkControls() {
        let spy = NativeArcadeRoundRecord()
        configure(level: 1, record: spy)
        var hearts: [Int] = []
        onHearts = { hearts.append($0) }
        prepareArtwork()
        prepareHearts(3)
        enablesLives = true
        accessibleSlice()
        precondition(spy.row == 1 && childNode(withName:"swipe-guide") == nil)

        throwFruit(gold:true)
        let slow = NativeArcadePowerEffect(speed:ArcadePace.slowedFraction,revision:1,live:true,slowing:true)
        spawnTime = 10
        setPower(slow)
        update(0)
        update(0.1)
        precondition(abs(fruit[0].age - 0.055) < 0.001 && abs(spawnTime - 9.945) < 0.001)
        let airborne = fruit[0].node.position
        setPower(.init(speed:0,live:true))
        update(15)
        accessibleSlice()
        setPower(slow)
        update(30)
        precondition(fruit[0].node.position == airborne && spy.row == 1)
        var now = 30.0
        func nextFrame() { now += 0.1; update(now) }
        func expire() {
            for i in fruit.indices { fruit[i].age = fruit[i].duration }
            nextFrame()
            precondition(fruit.isEmpty)
        }
        expire()
        precondition(hearts == [3] && spy.row == 1)

        throwFruit()
        throwFruit()
        fruit[0].node.position = CGPoint(x:95,y:135)
        fruit[1].node.position = CGPoint(x:170,y:210)
        let swipe = UITouch()
        swipe.point = CGPoint(x:50,y:90)
        touchesBegan([swipe],with:nil)
        swipe.point = CGPoint(x:210,y:250)
        touchesEnded([swipe],with:nil)
        touchesEnded([swipe],with:nil)
        precondition(spy.row == 3 && progress.longest == 3 && fruit.isEmpty)
        precondition((childNode(withName:"combo") as? SKLabelNode)?.text == "2 in one swipe!")

        throwFruit()
        throwFruit()
        throwFruit()
        expire()
        precondition(hearts == [3,2] && spy.row == 0 && progress.longest == 3)
        throwFruit()
        expire()
        precondition(hearts == [3,2])
        for _ in 1...2 {
            for _ in 1...16 { nextFrame() }
            throwFruit()
            expire()
        }
        let endTime = activeTime
        for _ in 1...30 { nextFrame() }
        precondition(hearts == [3,2,1,0] && activeTime == endTime)
        restart()
        prepareHearts(3)
        precondition(fruit.count == 1 && fruit[0].held && progress.slicedFruit == 0 && lives.hearts == 3)
        print("PASS slow motion, pause, gold, multi-cut, cooldown, zero hearts, reset")
    }

    @MainActor func continuous(_ level: Int, hz: Int, reduced: Bool) -> Bool {
        let spy = NativeArcadeRoundRecord()
        configure(level: level, record: spy)
        setReduceMotion(reduced)
        prepareArtwork()
        prepareHearts(3)
        enablesLives = true
        let touch = UITouch()
        func drag(_ p: CGPoint, _ dx: CGFloat = 40) {
            touch.point = CGPoint(x:p.x-dx, y:p.y-dx)
            touchesBegan([touch],with:nil)
            touch.point = CGPoint(x:p.x+dx, y:p.y+dx)
            touchesEnded([touch],with:nil)
        }
        let start = fruit[0].node.position
        drag(start,0)
        for i in 0..<(hz*5) { update(Double(i)/Double(hz)) }
        guard spy.row == 0 && fruit.count == 1 && lives.hearts == 3 else { print("FAIL fruit moved or multiple tosses before first action"); return false }
        drag(start)
        guard spy.row == 1 else { return false }
        var pace = ArcadePace()
        var peak = 0
        for i in 0..<(185*hz) {
            let t = Double(i)/Double(hz)
            pace.advance(to:t, active:true)
            if i == hz*30 || i == hz*92 { pace.boost() }
            setPower(.init(speed:pace.speed, live:true, slowing:pace.remaining > 0))
            update(5+t)
            peak = max(peak,fruit.count)
            for item in fruit where item.node.position.y > size.height * 0.43 {
                if item.node.position.x < 0 || item.node.position.x > size.width || item.node.position.y > size.height {return false}
                drag(item.node.position)
            }
            if i > hz * 60 && spy.row <= 24 { print("FAIL Fruit run ended at",spy.row); return false }
            // There is no SKView display link under this harness to execute
            // removeFromParent fade actions. Purge transient effects only.
            for node in children where node.hasActions() && !fruit.contains(where:{ $0.node === node }) { node.removeFromParent() }
        }
        guard peak <= 6, spy.row == progress.slicedFruit, spy.row > 120, lives.hearts == 3 else {return false}
        print(Int(size.width),hz,"Hz, 185 s",spy.row,"slices, peak",peak)
        return true
    }
}
@main struct Check {
    @MainActor static func main() {
        for (w,h,hz,level) in [(320,510,30,1), (390,755,60,2), (430,810,120,3)] {
            let board = FruitSliceScene(stage:0)
            board.size = CGSize(width:w,height:h)
            guard board.continuous(level, hz:hz, reduced:hz == 60) else {exit(1)}
        }
        FruitSliceScene(stage:0).checkControls()
    }
}
'''
with tempfile.TemporaryDirectory() as work:
    path = Path(work)
    srcpath = path/'check.swift'
    srcpath.write_text(setup+(d/'NativeArcadeRun.swift').read_text()+'\n'+(d/'NativeArcadeDifficulty.swift').read_text()+(d/'NativeArcadeMotionClock.swift').read_text()+'struct NativeArcadePowerEffect:'+power+progress+scene+test)
    cmd = ['xcrun','swiftc','-parse-as-library','-module-cache-path',str(Path(tempfile.gettempdir())/'sona-fruit-cache'),str(srcpath),'-o',str(path/'check')]
    subprocess.run(cmd,check=True)
    sys.exit(subprocess.run([cmd[-1],str((root/'Assets.xcassets').resolve())]).returncode)
