#!/usr/bin/env python3
"""Run the native finger-game models without a device. Accept a second project root for before/after checks.

The models below come from the app files, including the gesture handlers that
can run without SwiftUI. Only view state, screen metrics and haptics are
substituted. UI wiring checks are explicitly separated from simulated play.
"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

project = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]).resolve()
sources = project / "SonaNativePreview/Sources"
rules = project / "modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules"
read = lambda name: (sources / (name + ".swift")).read_text()
maker, meadow, discovery = (read(name + "GamesView") for name in ("Maker", "Meadow", "Discovery"))
cfg = json.loads((rules / "say-game-selection.js").read_text().split("const nativeSayGameConfig = ", 1)[1].split(";", 1)[0])
failures = []


def check(condition, name):
    print(("PASS " if condition else "FAIL ") + name, flush=True)
    if not condition:
        failures.append(name)


def block(code, marker):
    """Extract a complete Swift declaration, including its production body."""
    start = code.index(marker)
    depth = 0
    for i in range(code.index("{", start), len(code)):
        depth += (code[i] == "{") - (code[i] == "}")
        if not depth:
            return code[start:i + 1].replace("private ", "")
    raise ValueError(marker)


def methods(code, view, *names):
    body = block(code, "struct " + view + ": View")
    return "\n".join(block(body, "func " + name + "(") for name in names)


# Explicit UI contracts. This is not a screenshot test or microphone test.
check("hold Lower" not in cfg["castle"]["intro"] and "Drop the block" in maker, "Castle names its actual drop control")
check("water drop" not in cfg["flower"]["intro"] or '"drop.fill"' in meadow, "Flower refill matches the instruction")
check("treasure-chest.webp" in read("JourneyGamesView"), "Treasure chest survives the switch to the win screen")
check("ScrollView" in block(discovery, "private var finishCard:"), "Dino win controls can scroll on short screens")
check("brushGoal" in block(maker, "private func brushControls(").split("MakerAction")[0],
      "Pizza coverage meter reaches its goal when the next step opens")
check("isMoveActive" in block(meadow, "private func successfulMove("), "Meadow rejects inactive motor callbacks")
check("isMoveActive" in block(read("JourneyGamesView"), "private func advance("), "Journey rejects inactive motor callbacks")
check("watering" in cfg["flower"]["intro"] and all(cfg[key]["sayings"] == repetitions and cfg[key]["steps"] == moves
      for keys, moves, repetitions in [(["bubbles"], 5, 1),
          (["peekaboo", "balloon", "flower", "rocket", "snowman", "train", "stars", "cake"], 5, 2),
          (["dino", "racecar", "treasure", "space", "robot", "castle", "pizza"], 8, 2)] for key in keys),
      "Each tested board agrees with its spoken move plan")
check("dropping" in maker and "isMoveActive" in block(maker, "private func drop("), "Castle locks the crane during a word")
check("active" in block(meadow, "private func deliver(") or "isMoveActive" in block(meadow, "private func deliver("),
      "Balloon rejects releases while inactive")
check("trainTrack" in meadow and "driveControls" in meadow and "Hold to drive" in meadow,
      "Train movement and drive controls occupy separate rows")
check("content(height: nil)" in maker, "Robot paint row shares space with board controls")
check("stage >= 3" in meadow and "placedFruit" in meadow, "Cake keeps the child's fruit on-screen while placing candles")

swift = "import CoreGraphics\n" + "\n".join(read(name) for name in ("NativeDinoDig", "NativeRobotCircuit", "NativeRaceCourse", "NativeArcadeDifficulty",
                                          "NativeSpaceFlight", "NativeChefPower"))
swift += r"""
var failures = 0
func check(_ ok: Bool, _ label: String) {
    if !ok { print("FAIL", label); failures += 1 }
}
final class Progress {
    var isMoveActive = true, isHelpActive = false
    let hasVoicePower = false
    var calls = 0, count = 5
    func advance() { calls += 1; isMoveActive = false }
}
enum MeadowStyle { static func tick() {} }
enum Scene { case active, inactive }
final class Power { var active = false; func clear() { active = false }; func touch() {} }
"""
for marker in ("enum MeadowHelpPhysics", "enum MeadowGeometry", "struct MeadowFlowerWater"):
    swift += "\n" + block(meadow, marker)
if "enum MeadowBoardLayout" in meadow:
    swift += "\n" + block(meadow, "enum MeadowBoardLayout")
    swift += """
final class Toppings {
    var placed = [Int:Int](), power = Power(), isCandles = false, wins = 0
    var count: Int { isCandles ? 3 : 4 }
    func onComplete() { wins += 1 }
""" + methods(meadow, "MeadowCakeToppings", "target", "nearestSlot", "place") + """
}
for isCandles in [false,true] {
    let toppings = Toppings()
    toppings.isCandles = isCandles
    let size = CGSize(width: 358, height: 554)
    for index in 0..<toppings.count {
        let reverse = toppings.count - 1 - index
        let goal = toppings.target(reverse, size: size)
        check(toppings.nearestSlot(to: goal, size: size) == reverse, "Each item fits any empty matching spot")
        toppings.place(index, in: reverse)
        toppings.place(index, in: reverse)
    }
    check(toppings.wins == 1 && toppings.placed.count == toppings.count, "Toppings complete once with no duplicate slots")
}
for h: CGFloat in [320, 460, 610, 830, 1040, 1150] {
    let size = CGSize(width: min(h, 668), height: h)
    let centers = MeadowBoardLayout.snowCenters(size), diameters = MeadowBoardLayout.snowDiameters(size)
    for i in 0..<2 {
        let spacing = centers[i].y - centers[i+1].y
        let half = (diameters[i] + diameters[i+1]) / 2
        check(spacing <= half && spacing >= half * 0.8, "Snowballs stay together without burying the next piece")
    }
}
"""
else:
    # Before the adaptive layout, these three expressions were inline in their views.
    # Extract them verbatim to exercise the original geometry with the same test.
    rocket_view = block(meadow, "struct MeadowRocket: View")
    before_start = rocket_view.split("let start = ", 1)[1].splitlines()[0].replace("geo.size", "size")
    before_target = rocket_view.split("let target = ", 1)[1].splitlines()[0].replace("geo.size", "size")
    before_star = block(meadow, "struct MeadowStars: View").split(".map { ", 1)[1].split(" }", 1)[0]
    swift += """
enum MeadowBoardLayout {
    static func launchPoint(_ size: CGSize) -> CGPoint { """ + before_start + """ }
    static func planet(_ planets: Int, size: CGSize) -> CGPoint { """ + before_target + """ }
    static func star(_ point: CGPoint, size: CGSize) -> CGPoint { """ + before_star.replace("geo.size", "size").replace("$0", "point") + """ }
}
"""
swift += """
final class Pop {
    var scenePhase = Scene.active
    var wave = 0, popped: Set<Int> = [], completedPops = 0, bonus = false, giant = false
    var level = 1, waves = 5, wins = 0, speechGameProgress: Progress? = Progress()
    func onComplete() { wins += 1 }
""" + "\n".join(block(discovery, "private var " + name + ":") for name in ("bubbles", "total", "twinPair")
               if "private var " + name + ":" in discovery) + "\n" + methods(discovery, "BubblePopRound", "pop", "finishGiant") + """
}
final class Peek {
    var scenePhase = Scene.active
    enum Phase { case watch, shuffling, guess, found }
    var phase = Phase.guess, order = [0,1,2], hidingDoor = 1, wrongDoor: Int?, finds = 0, clue = false
    var goal = 5, wins = 0, speechGameProgress: Progress? = Progress()
    func onComplete() { wins += 1 }
""" + (block(discovery, "private var excludedDoor:") + "\n" if "private var excludedDoor:" in discovery else "") + methods(discovery, "PeekabooRound", "guess", "nextFind") + """
}
final class Train {
    var position = 0.08, station = 0, driving = false, misses = 0, previousTick: Date?, easyStops = 0.0
    var goal = 5, speechGameProgress: Progress? = Progress(), wins = 0, scenePhase = Scene.active
    func onMove() { speechGameProgress?.advance() }; func onComplete() { wins += 1 }
""" + block(meadow, "private var stops:") + "\n" + methods(meadow, "MeadowTrain", "advance", "nudge", "stop") + """
}
final class Balloon {
    var goal = 5, wins = 0, pumps = 0, delivered = 0, offset = CGSize.zero, power = Power()
    var scenePhase = Scene.active, speechGameProgress: Progress? = Progress()
    func onMove() { speechGameProgress?.advance() }; func onComplete() { wins += 1 }
""" + methods(meadow, "MeadowBalloon", "deliver") + """
}
final class Rocket {
    var misses = 0
""" + methods(meadow, "MeadowRocket", "predicted") + """
}
final class Snow {
    var goal = 5, wins = 0, stacked = 0, travel: CGFloat = 0, offset = CGSize.zero, power = Power()
    var face = Set<String>(), clothes = Set<String>(), scenePhase = Scene.active, speechGameProgress: Progress? = Progress()
    func onMove() { speechGameProgress?.advance() }; func onComplete() { wins += 1 }
""" + methods(meadow, "MeadowSnowman", "stack", "place") + """
}
final class Castle {
    var speechGameProgress: Progress? = Progress()
""" + block(maker, "private var slots:") + "\n" + methods(maker, "CastleCraneRound", "blockWidth") + """
}
final class Kitchen {
    var step = Step.roll, rolled: CGFloat = 0, previousPoint: CGPoint?, sauce = Set<Int>(), cheese = Set<Int>()
    enum Topping: CaseIterable { case pepperoni, pepper, mushroom }
    var order = Topping.allCases, toppings = [Int:Topping](), cells = 19, chefSeconds = 0.0, heating = false
    var chefPowered: Bool { chefSeconds > 0 }
    var cuts = Set<Int>(), wins = 0, speechGameProgress: Progress? = Progress()
    func onComplete() { wins += 1 }
""" + block(maker, "private enum Step:") + "\n" + block(maker, "private var pizzaCells:") + "\n" + block(maker, "private var brushGoal:") + "\n" + methods(maker, "PizzaKitchenRound", "insidePizza", "brush", "placeTopping", "advance", "cut") + """
}
"""
swift += """
final class Stars {
    var guided = true, picture = 0
""" + block(meadow, "private var pictures:").replace("return previewPictures","return []") + """
}
final class Cake {
    var power = Power(), stirred: CGFloat = 0, lastAngle: CGFloat?, stage = 0, goal = 5, wins = 0
    var speechGameProgress: Progress? = Progress()
    func onMove() { speechGameProgress?.advance() }; func onComplete() { wins += 1 }
""" + methods(meadow, "MeadowCake", "stir", "advanceStep") + """
}
"""
swift += r"""
let stars = Stars()
for size in [CGSize(width: 280,height: 316),CGSize(width: 350,height: 545),CGSize(width: 660,height: 1040)] {
    for path in stars.pictures {
        let points = path.map { MeadowBoardLayout.star($0, size: size) }
        check(points.allSatisfy { $0.y > 70 }, "Star centers clear the top caption")
        var index = 0
        for (previous, current) in zip([points[0]] + points, points) {
            while index < points.count && MeadowGeometry.segmentDistance(points[index], from: previous, to: current) < MeadowHelpPhysics.starReach(base: 32, powered: false) { index += 1 }
        }
        check(index == points.count, "All stars reachable")
    }
}
print("Bedtime Stars 15 paths")
let cake = Cake()
for _ in 0..<8 { cake.stir(.pi/2) }
check(cake.stage == 1, "Mixing unlocks the pour")
for _ in 0..<4 {
    cake.speechGameProgress!.isMoveActive = true
    cake.advanceStep()
}
cake.advanceStep()
check(cake.wins == 1 && cake.speechGameProgress!.calls == 5, "Birthday Cake five separate moves")
print("Birthday Cake two circles and five stage transitions")
for level in 1...3 {
    let pop = Pop(); pop.level = level
    pop.speechGameProgress!.isMoveActive = false
    pop.pop(0); check(pop.completedPops == 0, "Bubble Pop accepts no early tap")
    for _ in 0..<pop.waves {
        pop.speechGameProgress!.isMoveActive = true
        for i in 0..<pop.bubbles { pop.pop(i) }
        if pop.bonus { for i in 0..<3 { pop.pop(i) } }
    }
    check(pop.giant && pop.wins == 0, "Giant waits for a tap")
    pop.finishGiant(); pop.finishGiant()
    check(pop.wins == 1 && pop.completedPops == pop.total && pop.speechGameProgress!.calls == 5, "Bubble waves plus giant")
    print("Bubble Pop", level, pop.completedPops, "pops")
}
let peek = Peek()
for _ in 0..<5 {
    peek.phase = .guess; peek.speechGameProgress!.isMoveActive = true
    peek.guess((peek.hidingDoor + 1) % 3)
    check(peek.clue && peek.phase == .guess && peek.speechGameProgress!.isMoveActive, "Peekaboo highlights the correct door without taking the turn")
    peek.guess(peek.hidingDoor); peek.guess(peek.hidingDoor)
    peek.nextFind()
    check(!peek.clue && peek.wrongDoor == nil, "Peekaboo clears clues")
}
check(peek.wins == 1 && peek.speechGameProgress!.calls == 5, "Peekaboo finishes once")
print("Peekaboo", peek.finds, "finds")
let catalog = try JSONDecoder().decode(NativeDinoCatalog.self, from: Data(contentsOf: URL(fileURLWithPath: "SonaNativePreview/Resources/ArcadeDino/dino-catalog.json")))
var digs = 0
for height: CGFloat in [220, 350, 530, 920] {
    for level in 1...3 {
        var collection = NativeDinoCollection.empty
        for _ in catalog.dinos {
            var dig = NativeDinoDig(catalog: catalog, collection: collection, level: level)
            dig.resize(CGSize(width: min(height * 440/560, 350), height: height))
            for n in 1...8 {
                dig.accessibleBrush()
                check(dig.phase == .idle && dig.cleared.isEmpty, "No dino brush before earned turn")
                check(dig.earnBrush(), "Earned dino brush")
                check(!dig.boneCells.isEmpty, "Bone intersects sand grid")
                dig.accessibleBrush()
                for _ in 0..<60 { _ = dig.advance(seconds: 0.05) }
                check(dig.found == n, "Each brush reveals the next bone")
                digs += 1
            }
            if let result = dig.wake() { collection = result.collection }
        }
        check(collection.got.count == catalog.dinos.count, "All dinos collected")
    }
}
print("Dino Dig", digs, "bone placements")
for width: Double in [280, 354, 564] {
    var race = NativeRaceCourse()
    for i in 0..<8 {
        race.startLeg(i, little: i % 2 == 1)
        race.steer(to: race.ringX)
        var arrived = 0, done = 0
        for _ in 0..<1600 {
            if let event = race.tick(seconds: 1/45, width: width, active: true, steering: false, braking: false) {
                switch event { case .arrived: arrived += 1; case .done: done += 1 }
            }
        }
        check(arrived == 1 && done == 1, "Race Car reaches each pit once")
    }
    for simple in [false, true] {
        let trip = NativeSpaceFlight.Trip(worlds: NativeSpaceFlight.worlds, pads: [0.5,0.72,0.24,0.57,0.3,0.77,0.35,0.58])
        for i in 0..<8 {
            var flight = NativeSpaceFlight(stage: i, little: simple, trip: trip)
            flight.resize(width: width, height: width * 1.38)
            flight.start()
            let before = flight.x
            _ = flight.step(seconds: 60, steering: 1, thrust: true, active: false)
            check(flight.x == before, "Space pauses")
            var landed = 0, done = 0
            for _ in 0..<1200 {
                if flight.phase == .ready { flight.start() }
                let event = flight.step(seconds: 0.04, steering: 0, thrust: false, active: true)
                if event == .touchdown { landed += 1 }
                if event == .done { done += 1; break }
            }
            check(landed == 1 && done == 1, "Space Trip assisted landing \(i)")
        }
    }
}
print("Race Car 24 pit stops and Space Trip 48 assisted flights")
let balloon = Balloon(), train = Train(), snow = Snow()
var flower = MeadowFlowerWater(count: 5)
balloon.pumps = 6; balloon.scenePhase = .inactive; balloon.deliver()
check(balloon.delivered == 0, "A cancelled balloon drag cannot advance")
balloon.scenePhase = .active
for i in 0..<5 {
    balloon.speechGameProgress!.isMoveActive = true
    balloon.pumps = 5; balloon.deliver()
    check(balloon.delivered == i, "Only full balloons")
    balloon.pumps = 6; balloon.deliver()
    train.speechGameProgress!.isMoveActive = true
    train.advance(1); train.stop()
    check(train.station == i, "Overshooting the stop keeps a turn")
    for _ in 0..<10 where train.station == i { train.nudge() }
    check(flower.beginPour(powered: false), "Can begins pouring")
    check(!flower.pour(duration: 0.3, overSoil: false), "Spill never blooms")
    flower.refill(powered: true)
    check(flower.pour(duration: 2.5, overSoil: true), "One bloom per aligned pour")
    snow.speechGameProgress!.isMoveActive = true
    if i < 3 { snow.travel = 180; snow.stack() }
    else if i == 3 { snow.place("coal"); snow.place("coal"); snow.place("nose") }
    else { snow.place("hat"); snow.place("bow"); snow.place("arms") }
}
check(balloon.wins == 1 && train.wins == 1 && snow.wins == 1 && flower.grown == 5, "Five moves finish each meadow game")
print("Balloon Party, Choo-Choo Train, Grow a Flower, Build a Snowman, five moves each")
let rocket = Rocket()
for h: CGFloat in [320, 460, 610, 830, 1040, 1150] {
    let board = CGSize(width: min(h, 668), height: h)
    let start = MeadowBoardLayout.launchPoint(board)
    for index in 0..<3 {
        let target = MeadowBoardLayout.planet(index, size: board)
        let pull = CGSize(width: (start.x - target.x) / 3.5, height: min(100, (start.y - target.y) / 4.2))
        check(pull.height > 18 && abs(pull.width) <= 75 && start.y + pull.height < h, "Reachable throw gesture")
        let hit = rocket.predicted(start: start, pull: pull, size: board, target: target)
        check(MeadowGeometry.distance(hit, target) < 72, "Rocket first shot reaches target at height \(h)")
    }
}
print("Rocket Blast 18 first-throw paths")
var previous = [Int]()
for i in 0..<80 {
    var circuit = NativeRobotCircuit(part: i % 8, count: 8, little: i % 2 == 1, previousRoute: previous)
    previous = circuit.route
    check(!circuit.testPower(part: i % 8), "Robot starts disconnected")
    for tile in circuit.route {
        for _ in 0..<4 where circuit.tiles[tile].mask != circuit.tiles[tile].correctMask { circuit.turn(tile) }
    }
    check(circuit.testPower(part: i % 8), "Robot route connects")
    var calls = 0
    for _ in 0..<30 where circuit.step(seconds: 0.1, active: true) { calls += 1 }
    check(calls == 1, "Robot part reports once")
}
print("Robot Builder 80 circuits")
let castle = Castle()
castle.speechGameProgress!.count = 8
for (i,p) in castle.slots.enumerated() {
    for (j,q) in castle.slots.enumerated() where j > i {
        check(abs(q.x-p.x) >= (castle.blockWidth(i)+castle.blockWidth(j))/2 || abs(q.y-p.y) >= 0.1599,
            "Castle pieces \(i+1), \(j+1) stay separate")
    }
}
print("Castle Builder 8 slots")
let pizza = Kitchen()
pizza.speechGameProgress!.count = 8
for i in 0...50 { pizza.brush(.init(x: 0.5,y: 0.5), physical: .init(x: Double(25*i), y: 0)) }
check(pizza.rolled == 1000, "Pizza rolling")
pizza.advance(to: .sauce)
for next in [Kitchen.Step.cheese, .topFirst] {
    pizza.speechGameProgress!.isMoveActive = true
    for n in pizza.pizzaCells { pizza.brush(.init(x: (Double(n%19)+0.5)/19, y: (Double(n/19)+0.5)/19), physical: .zero) }
    check((pizza.step == .sauce ? pizza.sauce : pizza.cheese).count >= pizza.brushGoal, "Whole pizza can be spread")
    pizza.advance(to: next)
}
for group in 0..<3 {
    pizza.speechGameProgress!.isMoveActive = true
    for i in 0..<3 { pizza.placeTopping(at: group*3+i, group: group) }
}
check(pizza.step == .bake, "Three sets of toppings")
pizza.speechGameProgress!.isMoveActive = true
pizza.advance(to: .cut)
pizza.speechGameProgress!.isMoveActive = true
for i in 0..<4 { pizza.cut(i); pizza.cut(i) }
check(pizza.wins == 1 && pizza.speechGameProgress!.calls == 8, "Eight Pizza Chef steps")
check(NativeChefPower.ovenTickNanoseconds(powered: true) <= NativeChefPower.ovenTickNanoseconds(powered: false),
      "Chef power never makes baking take longer")
print("Pizza Chef 8 moves")
if failures > 0 { exit(1) }
"""
# Reuse the game’s seeded eight-leg trace and the actual bridge to the JavaScript engine.
subprocess.run(["node", "-e", r"""
const fs = require('fs'), vm = require('vm'), base = 'modules/SonaFamilyRules/';
const path = base + 'Sources/SonaFamilyRules/', js = path + 'Rules/';
const read = file => fs.readFileSync(file,'utf8'), context = vm.createContext({});
vm.runInContext(read(js + 'treasure-native-host.js'),context);
const expose = read(path+'NativeTreasureMotion.swift').split('let expose = ' + '"'.repeat(3))[1].split('"'.repeat(3))[0];
vm.runInContext(read(js+'treasure.js').replace('  window.Treasure={',expose+'  window.Treasure={'),context);
const test = JSON.parse(read(base+'Tools/treasure-motion/reference.json')).scenarios.find(s=>s.name==='eight_real_sails');
context.nativeTreasureStart(JSON.stringify({seed:test.seed,unit:test.unit}));
let state;
for(const {expected,count,...action} of test.events) {
  for(let i=0;i<(count || 1);i++) state=JSON.parse(context.nativeTreasureCommand(JSON.stringify(action)));
  if (expected.completions!==state.completions || expected.arrivals!==state.arrivals) throw Error('Treasure Map route failed');
}
if (state.completions !== 8 || !JSON.parse(context.nativeTreasureCommand('{"action":"finale"}')).finished) throw Error('No chest');
console.log('Treasure Map eight sails and chest');
"""], cwd=project, check=True)
with tempfile.TemporaryDirectory(prefix="sona-play-") as work:
    exe = Path(work) / "run"
    source = Path(work) / "main.swift"
    source.write_text(swift)
    subprocess.run(["xcrun", "swiftc", "-module-cache-path", str(Path(work) / "cache"), str(source), "-o", str(exe)], check=True)
    check(subprocess.run([str(exe)], cwd=project).returncode == 0, "Swift board simulations")
if failures:
    sys.exit("Failed checks: " + ", ".join(failures))
