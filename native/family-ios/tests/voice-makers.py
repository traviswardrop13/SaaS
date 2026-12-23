#!/usr/bin/env python3
"""Check spoken-move assists in the actual Meadow and Maker Swift boards."""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
src = root / "SonaNativePreview/Sources"
read = lambda name: (src / (name + ".swift")).read_text()
meadow, maker = read("MeadowGamesView"), read("MakerGamesView")

def declaration(code, marker):
    start = code.index(marker)
    depth = 0
    for i in range(code.index("{", start), len(code)):
        depth += (code[i] == "{") - (code[i] == "}")
        if depth == 0:
            return code[start:i+1]

# Wiring checks are separate from the Swift execution below. The old app has
# optional help but no affordance linked to the ordinary spoken move.
missing = []
for code, prop, view, action in [
    (meadow, "meadowVoice", "MeadowBalloon", "voice.balloonReach"),
    (meadow, "meadowVoice", "MeadowFlower", "voice.growth"),
    (meadow, "meadowVoice", "MeadowRocket", "voice.destination"),
    (meadow, "meadowVoice", "MeadowSnowman", "voice.snowReach"),
    (meadow, "meadowVoice", "MeadowTrain", "voice.velocity"),
    (meadow, "meadowVoice", "MeadowStars", "voice.starReach"),
    (meadow, "meadowVoice", "MeadowCake", "voice.whisk"),
    (meadow, "meadowVoice", "MeadowCakePour", "voice.whisk"),
    (meadow, "meadowVoice", "MeadowCakeToppings", "voice.toppingReach"),
    (maker, "makerVoice", "RobotCircuitRound", "voice.nextWire"),
    (maker, "makerVoice", "CastleCraneRound", "voice.dropTolerance"),
    (maker, "makerVoice", "PizzaKitchenRound", "voice.rolling"),
]:
    board = declaration(code, "struct " + view + ": View")
    if f"@Environment(\\.{prop})" not in board or action not in board:
        missing.append(view)
if missing:
    sys.exit("No earned-move assist connected for " + ", ".join(missing))
for code, prop in [(meadow, "meadowVoice"), (maker, "makerVoice")]:
    activation = declaration(code, "var " + prop + ":")
    assert "scenePhase == .active && speechGameProgress?.hasVoicePower == true" in activation

swift = "\n".join(["import Foundation", "import CoreGraphics", read("NativeRobotCircuit"), read("NativeChefPower"),
                   declaration(meadow, "struct MeadowVoice {"), declaration(meadow, "enum MeadowHelpPhysics"),
                   declaration(meadow, "struct MeadowFlowerWater"), declaration(meadow, "enum MeadowGeometry"),
                   declaration(maker, "struct MakerVoice {")]) + r"""
var checks = 0
func verify(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { fatalError(what) }
}
let off = MeadowVoice(active: false), on = MeadowVoice(active: true)
verify(off.balloonReach(70) == 70 && on.balloonReach(70) > 70, "Ring catches a near hit")
verify(on.balloonReach(70) < on.balloonReach(70 * MeadowHelpPhysics.balloonRingScale(powered:true)), "Big ring still helps")
func waterTime(_ mode: MeadowVoice) -> Int {
    var water = MeadowFlowerWater(count: 5)
    verify(water.beginPour(powered:false), "Can starts full")
    for _ in 0..<15 { _ = water.pour(duration:0.03, overSoil:false, gain:mode.growth) }
    verify(water.amounts.allSatisfy { $0 == 0 }, "Missed water does not grow plants")
    for ticks in 1...100 {
        if water.pour(duration:0.03, overSoil:true, gain:mode.growth) {
            verify(water.grown == 1 && water.amounts[1] == 0, "Only the active flower grows")
            return ticks
        }
    }
    fatalError("Could not bloom")
}
verify(waterTime(on) < waterTime(off), "Sunshine speeds growth")
let target = CGPoint(x:42,y:99), near = CGPoint(x:123,y:99), far = CGPoint(x:180,y:99)
verify(off.destination(near, target:target, radius:72) == near, "No gravity on preview")
verify(on.destination(near, target:target, radius:72) == target, "Visible trajectory locks to a near target")
verify(on.destination(far, target:target, radius:72) == far, "Long misses stay misses")
verify(on.snowReach(55) > off.snowReach(55) && on.snowReach(55) < 72, "Frost only catches close pieces")
verify(on.snowReach(55) < on.snowReach(MeadowHelpPhysics.snowMagnet(base:55,accessory:true,powered:true)), "Optional snow assistance still helps")
for speed in [0.14, 0.10, 0.07] {
    verify(off.velocity(speed, distance:0) == speed && on.velocity(speed, distance:0.2) == speed, "No drag outside the flag")
    let braking = on.velocity(speed, distance:0.03)
    verify(braking > 0 && braking < speed, "Train slows but needs a brake")
    var position = 0.08, ticksInRange = 0
    for _ in 0..<180 {
        if abs(position - 0.2) < 0.055 { ticksInRange += 1 }
        position += on.velocity(speed, distance:abs(position - 0.2)) / 30
    }
    verify(ticksInRange > 25 && position > 0.26, "Hold alone overshoots")
}
verify(off.starReach(32) == 32 && 32 < on.starReach(32) && on.starReach(32) < MeadowHelpPhysics.starReach(base:32,powered:true), "Comet reach is modest")
verify(off.whisk == 1 && on.whisk > 1 && on.whisk < 1.7, "Mix and pour gain")
verify(on.toppingReach(65) > off.toppingReach(65), "Topping reach")
let raw = MakerVoice(active:false), spark = MakerVoice(active:true)
for part in 0..<8 {
    for _ in 0..<12 {
        var puzzle = NativeRobotCircuit(part:part, count:8, little:false, previousRoute:[])
        verify(raw.nextWire(puzzle) == nil, "No preview hint")
        var moves = 0
        while let index = spark.nextWire(puzzle) {
            verify(!puzzle.connected && puzzle.route.contains(index), "Spark marks a real tile")
            puzzle.turn(index)
            moves += 1
            verify(moves <= 27, "Hint leads somewhere")
        }
        verify(moves > 0 && puzzle.connected && !puzzle.solved, "Child still needs Test power")
    }
}
verify(raw.dropTolerance(0.095) == 0.095 && spark.dropTolerance(0.095) > 0.10, "Landing beam catches small offsets")
verify(spark.dropTolerance(0.095) < spark.dropTolerance(0.095 * 2.2), "Steady rope still more forgiving")
verify(raw.rolling == 1 && spark.rolling > 1, "Dough stretches")
for chef in [false,true] {
    let base = NativeChefPower.brushRadiusSquared(powered:chef)
    verify(spark.brushSquared * base > base && raw.brushSquared == 1, "Brush is wider")
    let heat = NativeChefPower.ovenTickNanoseconds(powered:chef)
    verify(spark.bakeTick(heat) > 0 && spark.bakeTick(heat) < heat && raw.bakeTick(heat) == heat, "Oven still needs a hold")
    let alignment = NativeChefPower.minimumCutAlignment(base:0.98,powered:chef)
    verify(spark.cutAlignment(alignment) < alignment && raw.cutAlignment(alignment) == alignment, "Powered cutter")
}
verify(spark.cutAlignment(0) == 0, "Cut help cannot become stricter")
print("PASS Meadow and Maker voice assists, 10 games and", checks, "checks")
"""
with tempfile.TemporaryDirectory(prefix="sona-voice-makers-") as tmp:
    script = Path(tmp) / "main.swift"
    script.write_text(swift)
    subprocess.run(["xcrun", "swift", "-module-cache-path", str(Path(tmp) / "cache"), str(script)], check=True)
