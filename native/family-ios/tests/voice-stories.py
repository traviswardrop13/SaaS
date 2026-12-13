#!/usr/bin/env python3
"""Voice-specific story board checks. Optional first argument is the untouched release to compare."""
from pathlib import Path
import runpy

context = runpy.run_path(str(Path(__file__).with_name("story-checks.py")))
swift = context["swift"]
checks = r"""
let coast = NativeLighthouseRound()
coast.bind(8)
let far = CGPoint(x:75, y:-56)
check(!coast.illuminated(far, by: .zero), "silent light spread")
coast.earn()
check(coast.illuminated(far, by: .zero), "beam did not widen")
coast.speechGameProgress!.isMoveActive = false
check(!coast.illuminated(far, by: .zero), "beam carried onto locked turn")

let spring = NativeWindupRound()
spring.bind(8); spring.earn()
for i in 0...32 {
    let a = Double(i) * .pi / 16
    spring.wind(.init(x:50*cos(a),y:50*sin(a)), center:.zero,radius:50)
}
check(spring.turns > 1.15 && !spring.awake, "key lacks earned acceleration")
let magnet = NativeBridgeRound()
magnet.bind(8); magnet.earn(); magnet.quarterTurns = 0
magnet.drop(at:.init(x:80,y:0), hole:.zero, side:100)
check(magnet.seated && magnet.speechGameProgress!.moves == 0, "stone magnet did not help a near drop")

let engine = RailwayRound(turns:8,onFinish:{})
engine.bind(8)
for i in engine.track.indices { engine.earn(); engine.turnTrack(i) }
engine.earn(); engine.route = engine.destination[0]
for _ in 0..<60 { engine.driveBy(0.1) }
check(engine.atPlatform && engine.station == 0,"train skipped its station or arrived for free")
let concert = ConcertRound()
concert.bind(8); concert.earn(); concert.play(0); concert.play(2)
check(concert.beat == 1, "wrong note erased powered progress")
concert.speechGameProgress!.powered = false
concert.play(2)
check(concert.beat == 0, "preview earned a shield")

let planting = RooftopRound()
planting.bind(8)
for side in [-1.0,1.0] {
    planting.speechGameProgress!.isMoveActive = false
    planting.strength = planting.target - planting.breeze + side * 0.09
    check(!planting.aimed, "seed pulled without speech")
    planting.earn()
    check(planting.aimed, "seed pull missed")
    check(planting.horizontalFlight(at:0) == 0 && planting.landing == planting.horizontalFlight(at:1), "seed arc disconnected")
    planting.strength += side * 0.08
    check(!planting.aimed, "wild shot counted")
}
"""

# Exercise newer helpers when present. The existing controls above also run
# against earlier releases so that a red run measures actual board behavior.
if "func pilotRoute(" in context["village"]:
    checks += r"""
var routes = 0
for size in [CGSize(width:288,height:290), CGSize(width:360,height:500),CGSize(width:730,height:600)] {
    let reeds = CGRect(x:size.width * 0.44,y:size.height * 0.34,width:size.width * 0.11,height:size.height * 0.26)
    let obstacle = reeds.insetBy(dx:-18,dy:-18)
    for row in 2...8 { for col in 1...9 {
        let start = CGPoint(x:size.width * CGFloat(col)/10,y:size.height * CGFloat(row)/10)
        if VillageGeometry.crosses(start,start,rect:obstacle) { continue }
        for dock in VillagePostboat().docks {
            let end = CGPoint(x:size.width*dock.x,y:size.height*dock.y)
            let path = VillageGeometry.pilotRoute(from:start, to:end, reeds:reeds)
            check(path.first == start && path.last == end, "route went missing")
            for (a,b) in zip(path,path.dropFirst()) {
                check(!VillageGeometry.crosses(a,b,rect:obstacle), "pilot led boat into reeds")
                check(a.y >= 0.17*size.height && a.y <= 0.87*size.height,"route out of reach")
            }
            routes += 1
        }
    }}
}
print("Tested \(routes) pilot routes")
"""
if "func setHeight(" in context["workshop"]:
    checks += r"""
let lift = NestLiftRound()
lift.bind(8); lift.earn()
lift.setHeight(1.78)
check(lift.lift == 0, "unbalanced basket moved")
lift.weights = 2; lift.setHeight(1.78)
check(lift.lift == 2, "basket magnet missed")
lift.setHeight(1.4)
check(lift.lift == 1.4,"basket stuck")
lift.speechGameProgress!.isMoveActive = false
lift.setHeight(2)
check(lift.lift == 1.4,"locked basket moved")
"""

for source, boards in [
    ("classic", "NativeLighthouseRound NativeWindupRound NativeBridgeRound"),
    ("village", "VillageWaterwheel VillagePostboat VillageBakery VillageBridge VillageLantern"),
    ("workshop", "RailwayRound KiteRound NestLiftRound ConcertRound RooftopRound ObservatoryRound"),
]:
    for board in boards.split():
        part = context["block"](context[source], f"private struct {board}: View")
        if "speechGameProgress?.hasVoicePower == true" not in part:
            checks += f'check(false,"{board} missing a gated voice effect")\n'
checks += 'if failures > 0 { exit(1) }\nprint("14 voice-powered adventure boards passed")\n'
context["run"](swift + checks)
