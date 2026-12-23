#!/usr/bin/env python3
"""Exercise the 14 native daily boards without a microphone, simulator or user data.

Run with python3 tests/story-checks.py [path to a different release root].
Read actual native word plans in an offline JS VM. Extract board state, input
handlers and geometry from the Swift files. Substitute the view environment,
speech grants, haptics and sound player, then drive the real actions in swiftc.
These checks do not measure rendering, recognition or device touch routing.
"""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
source = root / "SonaNativePreview" / "Sources"
classic = (source / "StoryGamesView.swift").read_text()
village = (source / "StoryVillageGamesView.swift").read_text()
workshop = (source / "StoryWorkshopGamesView.swift").read_text()

# All game plans come from Sona's actual offline policy, including its age split.
plans = subprocess.check_output(["node", "-e", r"""
const fs = require('fs'), vm = require('vm'), assert = require('assert/strict');
const ctx = vm.createContext({});
const load = name => vm.runInContext(fs.readFileSync(name + '.js', 'utf8'),ctx);
load('host');
ctx.nativeInstall(JSON.stringify({storage:{}}));
['sona', 'story-game-copy', 'say-game-selection'].forEach(load);
const S = ctx.Sona, plans = {};
let count = 0;
for (const age of [3,8]) {
  for (const sound of S.ALL_SOUNDS) {
    S.saveProfile({childAge:String(age), focusSounds:[sound], targetSound:sound});
    for (const {game} of S.STORY_DAYS) {
      const {result:r} = JSON.parse(ctx.nativeRun(JSON.stringify({operation:'speechGame',input:{game}})));
      assert.equal(r.sound,sound);
      assert.equal(r.sayings,S.STORY_SAY_TIMES);
      assert.ok(r.sayings > 0 && r.targets.length > 0);
      assert.ok(r.intro && r.intro.length <= 200);
      for (const t of r.targets) {
        assert.ok(t.word && t.promptPieces.map(p=>p.text).join('')===t.word);
      }
      const key = game + age;
      if (plans[key]) assert.equal(plans[key], r.targets.length);
      plans[key] = r.targets.length;
      count++;
    }
  }
}
assert.equal(Object.keys(plans).length,28);
console.error('Native story plans checked:',count);
console.log('let counts = [' + Object.entries(plans).map(([id,n]) => JSON.stringify(id)+':'+n).join(',') + ']');
"""], cwd=root / "modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules", text=True)

def block(text, anchor):
    """Body of one Swift declaration or action. Fail loudly if its anchor changes."""
    start = text.index("{", text.index(anchor) + len(anchor))
    level = 1
    for i in range(start + 1, len(text)):
        level += (text[i] == "{") - (text[i] == "}")
        if level == 0:
            return text[start + 1:i]
    raise AssertionError(anchor)

def extract(text, name, extra=None):
    part = block(text, "private struct " + name + ": View")
    # Keep the real stored fields, computed properties and non-view methods.
    lines = []
    for member in re.split(r"\n(?=    (?:@|var |let |private |init\())", part):
        line = member.splitlines()[0] if member else ""
        if ("some View" in line or "Timer.publish" in line or "@Environment(" in line
                or "let onComplete:" in line or "let onFinish:" in line):
            continue
        if line.lstrip().startswith("init("):
            member = member.replace("self.onFinish = onFinish", "").replace("_track = State(initialValue: pattern)", "track = pattern")
        lines.append(member.replace("@StateObject ", "").replace("@State ", "").replace("private ", ""))
    body = "\n".join(lines)
    return ("final class " + name + ": Board {\n" + body + "\n"
            + (extra(part) if extra else "") + "\n}\n")

swift = r"""
import Foundation
import CoreGraphics
enum Scene { case active, inactive }
final class StoryMovePower { var active = true }
enum VillageStyle { static func tick() {} }
final class PondNotes { var played = 0; func play(_ key: Int, volume: Float) { played += 1 } }
final class PianoVoice { var played = 0; func play(_ key: Int) { played += 1 } }
var failures = 0
func check(_ ok: Bool, _ why: String) {
    if !ok { print("FAIL \(why)"); failures += 1 }
}
final class Progress {
    var count = 0
    var isMoveActive = false
    var powered = true
    var hasVoicePower: Bool { powered && isMoveActive }
    var effectsVolume: Float? = 0
    var moves = 0
    func advance() {
        check(isMoveActive, "move was not enabled")
        moves += 1; isMoveActive = false
    }
}
class Board {
    var speechGameProgress: Progress? = Progress()
    var scenePhase = Scene.active, scene = Scene.active
    var reduceMotion = false, voiceOver = false
    var finishes = 0
    var onFinish: () -> Void = {}
    func onComplete() { finishes += 1 }
    func bind(_ count: Int) {
        speechGameProgress!.count = count
        onFinish = { [unowned self] in self.onComplete() }
    }
    func earn() { speechGameProgress!.isMoveActive = true }
    func done(_ name: String) {
        let p = speechGameProgress!
        check(finishes == 1 && p.moves == p.count && !p.isMoveActive,
              "\(name) finished \(finishes) times with \(p.moves) of \(p.count) moves")
        print("\(name): \(p.moves) moves")
    }
}
""" + plans

for name in ["VillagePowerGeometry", "VillageGeometry", "WorkshopPowerGeometry"]:
    swift += "enum " + name + " {" + block(village if name.startswith("Village") else workshop, "private enum " + name) + "}\n"

swift += extract(classic, "NativeLighthouseRound", lambda s:
    "func tick(_ now: Date) {" + block(s, ".onReceive(clock)").split("now in",1)[1] + "}")
swift += extract(classic, "NativeWindupRound")
swift += extract(classic, "NativeBridgeRound")
# Exercise the same drag action against the original inline scoring code, too.
def trough_drop(part):
    if 'private func drop(' in part:
        return ''
    start = part.index('let distance = VillageGeometry.distance(end, target)')
    end = part.index('\n                        })',start)
    return """
    func drop(_ index: Int, at end: CGPoint, nodes: [CGPoint]) {
        let a = nodes[index], b = nodes[index+1]
        let target = CGPoint(x:(a.x+b.x)/2, y:(a.y+b.y)/2)
    """ + part[start:end] + "\n}\n"

swift += extract(village, "VillageWaterwheel", lambda s: trough_drop(s) +
    "func openGate() {" + block(s, 'VillageButton(title: "Open the water gate"') + "}")
swift += extract(village, "VillagePostboat")
swift += extract(village, "VillageBakery")
def load_clearance(part):
    setup = part[part.index("GeometryReader { geo in")+len("GeometryReader { geo in"):part.index("let load = CGPoint")]
    return """
    func checkClearance(_ size: CGSize) {
    """ + setup.replace("geo.size","size") + """
        check(source.y + pieceWidth / 2 <= size.height - 68, "crane load touches Turn load")
        check(source.y - pieceWidth / 2 >= target.y + 19, "crane load overlaps slot")
        check(pieceWidth <= size.width * 0.8 / CGFloat(pieces) + 0.01, "crane slots overlap")
    }"""
swift += extract(village, "VillageBridge", load_clearance)
swift += extract(village, "VillageLantern", lambda s:
    "func toggle(_ lamp: Int) {" + block(s[s.index('frame(width: 17, height: 17)'):], 'Button ') + "}\n"
    + "func finish() {" + block(s, 'VillageButton(title: "The woodland is glowing"') + "}")
swift += extract(workshop, "RailwayRound", lambda s:
    "func stop() {" + block(s, 'Button("Stop at ') + "}")
swift += extract(workshop, "KiteRound", lambda s:
    "func fly() {" + block(s, 'Button("Fly the kite")') + "}")
swift += extract(workshop, "NestLiftRound")
swift += extract(workshop, "ConcertRound")
swift += extract(workshop, "RooftopRound", lambda s:
    "func launch() {" + block(s, 'Button("Launch seed")') + "}")
swift += extract(workshop, "ObservatoryRound", lambda s:
    "func spin() {" + block(s, 'Button("Turn the wheel') + "}")

# Older projects had these expressions inline. Keep testing their original
# calculations instead of failing to compile because a helper is absent.
if "func parcelCenter(" not in village:
    parcel = re.search(r"let parcel = (CGPoint.+)", village).group(1)
    swift += "extension VillageGeometry { static func parcelCenter(boat boatPoint: CGPoint, size: CGSize) -> CGPoint { " + parcel + " } }\n"
if "func socketMatches(" not in village:
    test = re.search(r"if (VillageGeometry.distance.+?) \{ connect\(", village).group(1)
    swift += "extension VillageGeometry { static func socketMatches(_ end:CGPoint,target:CGPoint,role:Int,radius:CGFloat) -> Bool { " + test + " } }\n"
if "func planterRect(" not in workshop:
    planter = re.search(r"let planter = (CGRect.+)", workshop).group(1)
    swift += "extension RooftopRound { func planterRect(in size:CGSize) -> CGRect { let baseline = size.height * 0.83; let planterX = size.width * (0.07 + target * 0.86); return " + planter + " } }\n"
for symbol in ["harp", "balance.scale"]:
    if '"' + symbol + '"' in workshop:
        swift += 'check(false, "Unavailable game symbol ' + symbol + '")\n'
for name in ["finger", "dragStart", "previousPoint"]:
    if re.search(r'if [^\n]*' + name + r' == nil, [^\n]*let requestHelp', classic):
        swift += 'check(false, "Help removal resizes the active board for ' + name + '")\n'

swift += r"""
for size in [CGSize(width:288, height:290), CGSize(width:358,height:500), CGSize(width:688,height:720)] {
    let pos = VillageGeometry.parcelCenter(boat:CGPoint(x:size.width*0.90,y:size.height*0.48),size:size)
    check(pos.x + 29 <= size.width, "parcel beyond edge: \(size.width)")
    let seed = RooftopRound()
    let box = seed.planterRect(in:size)
    for offset in [-0.075, -0.061, 0.061, 0.075] {
        let x = size.width * (0.07 + (seed.target + offset) * 0.86)
        check(box.contains(CGPoint(x:x,y:box.midY)) == (abs(offset) < 0.07), "visible planter/scoring mismatch \(size.width)")
    }
}
for role in 0...1 {
    let socket = CGPoint(x:role == 0 ? 10 : 56,y:0)
    let other = CGPoint(x:role == 0 ? 56 : 10,y:0)
    let radius = VillagePowerGeometry.socketCatch(powered:true)
    check(!VillageGeometry.socketMatches(other,target:socket,role:role,radius:radius),"lantern connected at wrong pin")
    check(VillageGeometry.socketMatches(socket,target:socket,role:role,radius:radius),"missed matching pin")
}
for age in [3, 8] {
    func turns(_ game: String) -> Int { counts[game + String(age)]! }
    let sea = NativeLighthouseRound()
    sea.bind(turns("lighthouse")); sea.boardSize = CGSize(width: 320, height: 407)
    var now = Date()
    func shine(_ point: CGPoint) {
        sea.finger = point; now.addTimeInterval(0.06); sea.tick(now)
    }
    for index in 0..<sea.boatCount {
        let boat = sea.point(sea.anchors[index], in: sea.boardSize)
        for _ in 0..<12 { shine(boat) }
        check(sea.stage == index, "Light jumped to a boat while waiting")
        sea.earn()
        for _ in 0..<12 where sea.stage == index { shine(boat) }
    }
    check(sea.windows.count == (age == 3 ? 6 : 12), "Light the Way window count for age \(age)")
    sea.earn()
    for window in sea.windows where sea.finishes == 0 { shine(sea.point(window, in: sea.boardSize)) }
    sea.done("Light the Way")

    let key = NativeWindupRound()
    key.bind(turns("windup"))
    func wind(_ revolutions: Double) {
        for i in 0...Int(revolutions * 32) where !key.awake {
            let angle = Double(i) * .pi / 16
            key.wind(CGPoint(x: 50 * cos(angle), y: 50 * sin(angle)), center: .zero, radius: 50)
        }
        key.release()
    }
    for _ in 0..<turns("windup") {
        key.earn(); wind(key.need + 1.0/32)
        check(key.awake, "dial did not wake \(key.stage)")
        key.advance()
    }
    key.done("Wind-Up Toys")
    let invalidKey = NativeWindupRound()
    invalidKey.bind(turns("windup")); invalidKey.earn()
    invalidKey.wind(.zero,center:.zero,radius:0)
    invalidKey.wind(.init(x:40,y:40),center:.zero,radius:0)
    check(invalidKey.turns == 0, "zero-size dial advanced")
    let stone = NativeBridgeRound()
    stone.bind(turns("bridge"))
    for _ in 0..<turns("bridge") {
        stone.earn()
        stone.drop(at: CGPoint(x:300,y:300), hole:.zero, side:90)
        check(!stone.seated && stone.misses == 0, "miss away from opening")
        if !stone.little {
            stone.drop(at:.zero, hole:.zero, side:90)
            check(!stone.seated && stone.misses == 1, "wrong orientation snapped")
            for _ in 0..<4 where stone.quarterTurns != 0 { stone.turn() }
        }
        stone.drop(at:.zero, hole:.zero, side:90); stone.advance()
    }
    stone.done("Puzzle Bridge")

    let water = VillageWaterwheel()
    water.bind(turns("waterwheel"))
    let nodes = (0...water.troughs).map { CGPoint(x:$0 * 40, y:$0 * 10) }
    for i in 0..<water.troughs {
        water.earn()
        let slot = water.troughs - 1 - i
        let end = CGPoint(x:slot*40 + 20, y:slot*10 + 5)
        water.drop(i, at:end, nodes:nodes)
        check(water.placed.count == i, "a sideways trough was accepted")
        water.selected = i
        for _ in 0..<(i.isMultiple(of: 2) ? 3 : 1) { water.turn() }
        water.drop(i, at:end, nodes:nodes)
        water.drop(i, at:end, nodes:nodes)
        if water.placed.count != i+1 {
            check(false, "Waterwheel rejected an aligned piece on a free slot")
            break
        }
    }
    if water.placed.count == water.troughs { water.earn(); water.openGate(); water.done("Waterwheel") }
    let post = VillagePostboat()
    post.bind(turns("postboat"))
    let size = CGSize(width: 300, height: 390)
    let reeds = CGRect(x:132, y:132.6, width:33, height:101.4)
    for i in 0..<turns("postboat") {
        post.earn()
        let dock = post.docks[i % post.docks.count]
        // Follow a safe course below the reeds, then approach from the side.
        for waypoint in [CGPoint(x:post.boat.x,y:0.80), CGPoint(x:dock.x,y:0.80), dock] {
            post.previousDrag = nil
            post.steer(CGSize(width:(waypoint.x-post.boat.x)*size.width, height:(waypoint.y-post.boat.y)*size.height),
                       in:size, reeds:reeds)
        }
        check(VillageGeometry.distance(post.boat,dock) < 0.20, "dock unreachable \(i)")
        post.deliver()
    }
    post.done("Postboat")
    let bread = VillageBakery()
    bread.bind(turns("bakery"))
    bread.earn(); bread.pour(); bread.stir(.pi)
    check(bread.stirred == 0, "stir while speech pending")
    bread.earn(); for _ in 0..<16 { bread.stir(.pi / 4) }
    for i in 0..<bread.buns { bread.earn(); bread.shape(i) }
    bread.earn(); bread.bake(1); check(bread.baked == 0, "cold oven")
    bread.heat = 0.56; for _ in 0..<5 { bread.bake(0.25) }
    bread.done("Bakery")
    let door = VillageBridge()
    door.bind(turns("frontdoor"))
    door.checkClearance(CGSize(width: 288, height: 290))
    door.checkClearance(CGSize(width: 358, height: 340))
    door.checkClearance(CGSize(width: 680, height: 385))
    for i in 0..<door.pieces {
        door.earn(); door.lifted = true; door.turned = true; door.place()
        check(door.placed == i+1 && !door.lifted && !door.turned, "load reset")
    }
    door.earn(); door.finishCart(); door.done("Bridge Builder")
    let light = VillageLantern()
    light.bind(turns("lantern"))
    for i in 0..<light.lampCount {
        for role in 0...1 { light.earn(); light.connect(role, lamp:i); light.connect(role, lamp:i) }
    }
    check(light.wired && !light.lit.contains(true), "lamps must still be switched on")
    light.earn()
    for i in 0..<light.lampCount {
        if !light.speechGameProgress!.isMoveActive { light.earn() }
        light.toggle(i)
    }
    check(light.lit.allSatisfy { $0 }, "lanterns unlit")
    light.finish(); light.done("Lantern Walk")
    let train = RailwayRound(turns:turns("trainline"), onFinish:{})
    train.bind(turns("trainline"))
    for i in train.track.indices { train.earn(); train.turnTrack(i); train.turnTrack(i) }
    for destination in train.destination {
        train.earn(); train.route = destination
        train.driveBy(0.10); train.stop()
        check(train.speechGameProgress!.isMoveActive, "train not on platform")
        for _ in 0..<20 where !train.atPlatform { train.driveBy(0.10) }
        train.stop()
    }
    train.done("Valley Train")
    let kite = KiteRound()
    kite.bind(turns("kite"))
    for i in kite.knots.indices { kite.earn(); kite.stitch(i); kite.stitch(i+1) }
    check(kite.seam == kite.knots.count, "extra stitch")
    kite.earn(); kite.weight = 2; kite.fly(); kite.done("Patchwork Kite")
    let nest = NestLiftRound()
    check(Set(nest.bundleWeights).isSuperset(of: Set(1...6)), "Lost heavy loads")
    nest.bind(turns("nestlift"))
    for i in 0..<turns("nestlift") {
        nest.earn()
        for _ in 0..<3 where nest.speechGameProgress!.isMoveActive {
            if !nest.balanced {
                nest.unload()
                check(nest.speechGameProgress!.isMoveActive, "unbalanced delivery")
                for stone in [3, 2, 1] where stone <= nest.bundleWeights[nest.delivery] - nest.weights {
                    nest.toggle(stone)
                }
            }
            check(nest.balanced, "unreachable bundle weight")
            nest.setHeight(Double(nest.levels[nest.delivery]))
            nest.unload()
        }
        check(nest.turn == i + 1, "bundle transition")
    }
    check(nest.delivery == 5 && nest.weights == 6, "final quilt missing")
    nest.done("Nest Lift")
    let band = ConcertRound()
    band.bind(turns("concert"))
    for _ in 0..<turns("concert") {
        band.earn()
        band.beatPhase = 0; band.play(band.pattern[0]); check(band.beat == 0, "offbeat counted")
        band.beatPhase = 0.5
        if band.arranging {
            band.select(2); band.select(2)
            check(band.seats == [2], "duplicate musician seated")
            band.select(0); band.select(1)
        } else if band.conducting {
            band.conduct(up: false)
            check(band.beat == 0, "downbeat without raising baton")
            for _ in band.pattern { band.conduct(up: true); band.conduct(up: false) }
        } else {
            for n in band.pattern { band.play(n) }
        }
    }
    check(Set((0..<turns("concert")).flatMap { i -> [Int] in
        let instrument = ConcertRound(); instrument.bind(turns("concert")); instrument.verse = i
        return instrument.pattern
    }).isSuperset(of: Set(0...5)), "Missing pitched reeds and chimes")
    check(band.notes.played == 0, "muted concert played audio")
    let audible = ConcertRound()
    audible.bind(turns("concert")); audible.earn(); audible.speechGameProgress!.effectsVolume = 0.8
    audible.play(0)
    check(audible.notes.played == 1, "unmuted concert should play a note")
    band.done("Pond Concert")
    let seed = RooftopRound()
    seed.bind(turns("rooftops"))
    for i in 0..<turns("rooftops") {
        seed.earn(); seed.power.active = i % 2 == 0
        seed.strength = 0.10; seed.launch()
        check(seed.flight != nil && seed.speechGameProgress!.isMoveActive, "seed consumed move before landing")
        seed.landSeed()
        check(seed.missed && seed.speechGameProgress!.isMoveActive, "missed seed")
        seed.aimSeed(x: (0.07 + 0.86 * seed.target) * 320, width: 320)
        check(seed.aimed, "dragging to planter did not aim seed")
        seed.reduceMotion = i % 2 != 0
        let preview = seed.landing
        seed.launch()
        if !seed.reduceMotion {
            seed.power.active = false
            check(seed.landing == preview, "wind changed during a shot")
        }
        seed.landSeed()
        check(seed.launchWind == nil, "wind carried into next launch")
        seed.reduceMotion = false
    }
    seed.done("Seed Launcher")
    let sky = ObservatoryRound()
    sky.bind(turns("observatory"))
    for i in sky.required.indices { sky.earn(); sky.selected = sky.required[i]; sky.install(i); sky.install(i) }
    sky.spin()
    check(sky.wheelTurns == 0, "stale wheel tap while waiting for speech")
    for _ in 0..<sky.turnsNeeded { sky.earn(); sky.spin() }
    sky.done("Star Machine")
}
if failures > 0 { exit(1) }
"""

def run(swift):
    with tempfile.TemporaryDirectory(prefix="sona-story-checks-") as tmp:
        command = Path(tmp) / "story"
        script = Path(tmp) / "main.swift"
        script.write_text(swift)
        subprocess.run(["swiftc", "-module-cache-path", tmp + "/modules", str(script), "-o", str(command)], check=True)
        result = subprocess.run([str(command)])
        sys.exit(result.returncode)

if __name__ == "__main__":
    run(swift)
