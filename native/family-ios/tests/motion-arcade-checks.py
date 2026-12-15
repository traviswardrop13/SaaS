"""Run Swift/SpriteKit contact and stage checks against a local family-ios checkout.

Supply an alternate checkout to verify the pre-fix behaviour. No simulator,
microphone, network, or native renderer required.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
root = Path(sys.argv[1]) if len(sys.argv) > 1 else here.parent
src = root / "SonaNativePreview" / "Sources"


def read(name):
    return (src / (name + ".swift")).read_text()


def segment(text, first, last=None):
    start = text.index(first)
    return text[start:(text.index(last, start) if last else None)]


fixtures = (here / "ArcadeChecks.swift").read_text().split("@main struct")[0]
fixtures = fixtures.replace("func sprite(named: String) -> SKSpriteNode { SKSpriteNode(color: .white, size: .zero) }", """
func sprite(named: String) -> SKSpriteNode {
    let node = SKSpriteNode(color: .white, size: CGSize(width: 40, height: 40))
    node.name = named
    return node
}
""")
flight = read("FlyingGamesView")
fruit = read("FruitSliceView")
scenes = "\n".join([
    fixtures,
    read("NativeArcadeMotionClock"),
    read("NativeArcadeDifficulty"),
    segment(read("NativeArcadePowerBoard"), "struct NativeArcadePowerEffect:", "private struct NativeArcadePowerEffectKey"),
    segment(flight, "enum FlyingGame {", "struct FlyingGamesView:"),
    segment(flight, "private final class FlyingScene:"),
    segment(fruit, "private struct FruitSliceStageProgress", "private final class FruitSliceGame"),
    segment(fruit, "private final class FruitSliceScene:"),
]).replace("private ", "").replace("override func touches", "func touches").replace(
    "SKSpriteNode(imageNamed:", "sprite(named:"
).replace("override func didMove(to view: SKView)", "func prepare()")
checks = r"""
@main struct MotionChecks {
    @MainActor static func main() {
        var failures = Set<String>()
        func require(_ condition: Bool, _ message: String) {
            if !condition { failures.insert(message) }
        }
        for size in [CGSize(width: 320, height: 480), CGSize(width: 390, height: 755), CGSize(width: 834, height: 1140)] {
            let slice = FruitSliceScene(stage: 0)
            slice.size = size
            slice.prepare()
            require(slice.childNode(withName: "//fruit-stand") != nil, "Missing fruit stand")
            slice.throwFruit()
            require(slice.fruit.last!.node.position.y > 0, "Toss did not launch from a stocked well")
            slice.restart()
            require(slice.childNode(withName: "//fruit-stand") != nil, "Replay lost the counter")
            for level in 1...3 {
                let warm = FlyingScene(game: .glide, goal: 3)
                warm.size = size
                warm.level = level
                var points = 0
                warm.onStar = { points += $0 }
                warm.prepareLaunch(hearts: 2)
                for frame in 0...600 { warm.update(Double(frame) / 60) }
                require(warm.hearts == 2 && warm.progress == 0 && points == 0,
                        "A hover must never advance or cost a heart")
                let tap = UITouch()
                warm.touchesBegan([tap], with: nil)
                warm.touchesEnded([tap], with: nil)
                for frame in 601...698 { warm.update(Double(frame) / 60) }
                require(points == 1 && warm.hearts == 2, "First real tap did not catch the first star exactly once")
            }
            let glide = FlyingScene(game: .glide, goal: 3)
            glide.size = size
            var stars = 0
            glide.onStar = { stars += $0 }
            glide.start(hearts: 3)
            glide.addGate()
            let gate = glide.gates[0]
            gate.node.position.x = glide.balloon.position.x + 56
            glide.updateGlide(0, worldSeconds: 0)
            require(stars == 0, "Missed star counted")
            gate.node.position.x = glide.balloon.position.x
            glide.balloon.position.y = gate.middle
            glide.updateGlide(0, worldSeconds: 0)
            require(gate.node.childNode(withName: "flying-star") == nil, "Glide flew through an uncollectable star")
            require(glide.progress == 0 && glide.hearts == 3, "A star is not a gate or a collision")
            for _ in 0...8 { glide.updateGlide(0, worldSeconds: 0) }
            require(stars == 1, "Held contact must give one star only")
            glide.stage = 2
            glide.addGate()
            glide.addGate()
            glide.gates[2].node.position.x = glide.balloon.position.x
            glide.balloon.position.y = glide.gates[2].middle
            for _ in 0...8 { glide.updateGlide(0, worldSeconds: 0) }
            require(stars == 4, "Golden star should award exactly three")
            for stage in 0...2 {
                let rise = FlyingScene(game: .rise, goal: 8 + stage)
                rise.size = size
                rise.stage = stage
                rise.start(hearts: 3)
                rise.update(0)
                for frame in 1...125 { rise.update(Double(frame) / 60) }
                let points = rise.blocks.map { $0.node.position }
                require(points.count >= 2 && abs(points[0].y - points[1].y) < 1 && abs(points[0].x - points[1].x) > 65,
                        "First Rise group should make a safe gate")
                require(rise.progress == 0, "Rise credited a block without a shield drag")
                if stage > 0 { require(abs(rise.balloon.position.x - size.width / 2) > 1, "Missing balloon sway") }
            }
        }
        for failure in failures.sorted() { print("FAIL", failure) }
        if !failures.isEmpty { exit(1) }
        print("Motion arcade checks passed at 3 sizes, including all 3 Rise skies")
    }
}
"""
if "func prepareLaunch(" not in flight:
    checks = checks.replace("warm.prepareLaunch(hearts: 2)", "warm.start(hearts: 2)")
if "var onStar:" not in flight:
    checks = "\n".join(line for line in checks.splitlines() if ".onStar =" not in line) + "\n"
with tempfile.TemporaryDirectory() as temp:
    work = Path(temp)
    program = work / "motion.swift"
    program.write_text(scenes + checks)
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-module-cache-path",
                    str(work / "cache"), str(program), "-o", str(work / "motion")], check=True)
    sys.exit(subprocess.run([str(work / "motion")]).returncode)
