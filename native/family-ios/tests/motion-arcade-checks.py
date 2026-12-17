"""Run Swift/SpriteKit contact and continuous flight checks against a local family-ios checkout.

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
            require(slice.fruit.count == 1 && slice.fruit[0].held && slice.frame.contains(slice.fruit[0].node.position), "Serve one playable fruit before a swipe")
            slice.throwFruit()
            require(slice.fruit.last!.node.position.y > 0, "Toss did not launch from a stocked well")
            slice.restart()
            require(slice.fruit.count == 1 && slice.fruit[0].held && slice.frame.contains(slice.fruit[0].node.position), "Replay must restore the playable fruit")
            for level in 1...3 {
                let warm = FlyingScene(game: .glide)
                warm.size = size
                warm.level = level
                var points = 0
                warm.onStar = { points += $0 }
                warm.prepareLaunch(hearts: 2)
                let first = warm.gates[0].node.position.x
                let second = warm.gates.dropFirst().first?.node.position.x ??
                    size.width + 65 + warm.nextSpawn * warm.flightSpeed
                require(abs((second - first) / warm.flightSpeed - NativeArcadeDifficulty.glideSpacing(level: level)) < 0.01,
                        "Wide screens must not add dead time before the second star")
                for frame in 0...600 { warm.update(Double(frame) / 60) }
                require(warm.hearts == 2 && warm.progress == 0 && points == 0,
                        "A hover must never advance or cost a heart")
                let tap = UITouch()
                warm.touchesBegan([tap], with: nil)
                warm.touchesEnded([tap], with: nil)
                for frame in 601...698 { warm.update(Double(frame) / 60) }
                require(points == 1 && warm.hearts == 2, "First real tap did not catch the first star exactly once")
            }
            let glide = FlyingScene(game: .glide)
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
            glide.addGate()
            glide.addGate()
            glide.gates[2].node.position.x = glide.balloon.position.x
            glide.balloon.position.y = glide.gates[2].middle
            for _ in 0...8 { glide.updateGlide(0, worldSeconds: 0) }
            require(stars == 4, "Golden star should award exactly three")
            // Keep flying and steering across all the old scope boundaries.
            // Only the production touch handlers steer, no repositioning objects.
            for game in [FlyingGame.glide, .rise] {
                let scene = FlyingScene(game: game)
                scene.size = size
                var ends = 0
                scene.onStop = { ends += 1 }
                scene.prepareLaunch(hearts: 3)
                let drag = UITouch()
                scene.touchesBegan([drag], with: nil)
                for frame in 0...10800 {
                    if frame == 1800 { scene.power = .init(speed: 0.75, revision: 1, live: true) }
                    if frame == 2100 { scene.power = .init(speed: 1.4, revision: 1, live: true) }
                    if frame == 7200 { scene.power = .init(speed: 1.6, revision: 1, live: true) }
                    scene.update(Double(frame) / 60)
                    if !scene.playing { break }
                    if game == .glide {
                        let center = scene.gates.first(where: { !$0.crossed })?.middle ?? size.height * 0.47
                        if scene.balloon.position.y < center - 31 && scene.verticalSpeed < 0 {
                            scene.touchesBegan([drag], with: nil)
                            scene.touchesEnded([drag], with: nil)
                        }
                    } else {
                        if frame == 68 {
                            let points = scene.blocks.map { $0.node.position }
                            require(points.count >= 2 && abs(points[0].y - points[1].y) < 1 && abs(points[0].x - points[1].x) > 65,
                                    "First Rise group should make a safe gate")
                            require(scene.progress == 0, "Rise credited a block without a shield drag")
                        }
                        if let block = scene.blocks.first(where: { !$0.pushed && $0.node.position.y < size.height * 0.64 }) {
                            drag.point = scene.shield.position
                            scene.touchesBegan([drag], with: nil)
                            drag.point = block.node.position
                            scene.touchesMoved([drag], with: nil)
                            scene.touchesEnded([drag], with: nil)
                        }
                    }
                    require(scene.gates.count <= 12 && scene.blocks.count <= 24, "Unbounded active objects")
                }
                require(ends == 0 && scene.playing && scene.progress > 40,
                        "\(game.title) stopped or stalled during three minutes at \(size) with \(scene.progress) and \(scene.hearts) hearts")
                let stopped = FlyingScene(game: game)
                stopped.size = size
                var losses = 0
                stopped.onStop = { losses += 1 }
                stopped.power = .init(speed: 0.75, revision: 1, live: true)
                stopped.prepareLaunch(hearts: 3)
                stopped.beginInput()
                stopped.update(0)
                stopped.power = .init(speed: 0)
                let startY = stopped.balloon.position.y
                for i in 1...400 { stopped.update(Double(i) / 30) }
                require(stopped.hearts == 3 && stopped.balloon.position.y == startY && stopped.elapsed == 0, "Paused \(game.title) advanced")
                stopped.power = .init(speed: 0.75, revision: 1, live: true)
                for i in 401...4000 { stopped.update(Double(i) / 30) }
                require(losses == 1 && stopped.hearts == 0 && !stopped.playing, "Idle \(game.title) should lose even while slowed")
            }
        }
        for failure in failures.sorted() { print("FAIL", failure) }
        if !failures.isEmpty { exit(1) }
        print("Motion arcade checks passed at 3 sizes, including 180-second continuous Glide and Rise runs")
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
