#!/usr/bin/env python3
"""Exercise the shipped Swift motion and gesture handlers on macOS without a simulator.

Pass another project directory to check the pre-fix source. SwiftUI controls are
replaced by test inputs, time is deterministic and SpriteKit uses blank textures.
No permissions, audio, accounts or network access are involved.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SRC = (Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parent) / "SonaNativePreview/Sources"


def read(name):
    return (SRC / (name + ".swift")).read_text()


def section(src, start, end):
    i = src.index(start)
    return src[i:src.index(end, i + len(start))]


def block(src, name):
    """A Swift function or closure from this project, including its braces."""
    i = src.index(name)
    start = src.index("{", i)
    depth = 0
    for j in range(start, len(src)):
        depth += (src[j] == "{") - (src[j] == "}")
        if not depth:
            return src[i:j + 1]
    raise ValueError(name)


def state(src):
    return "\n".join(line.replace("@State ", "").replace("private ", "")
                     for line in src.splitlines() if "@State " in line)


def make_source():
    arcade = read("ArcadeRoundView")
    piano = block(arcade, "private struct PianoBoard:")
    stack = block(arcade, "private struct StackerBoard:")
    sprint = read("SprintView")
    flying = read("FlyingGamesView")
    power = read("NativeArcadePowerController")
    host = read("NativeGuidedArcadeView")
    # Run the board's exact button and timer closures. Supplying the key from
    # the song rather than a control also exercises repeated pitches.
    key = section(piano, "Button {", "} label: {").removeprefix("Button {")
    tick = block(piano, ".onReceive(timer)").split("date in", 1)[1][:-1]
    result = (HERE / "ArcadeChecks.swift").read_text()
    for f in ("NativeArcadeMotionClock", "NativeArcadeDifficulty", "NativeArcadeRun"):
        result += "\n" + read(f)
    result += "\n" + block(read("NativeArcadePowerBoard"), "struct NativeArcadePowerEffect:")
    result += "\n" + block(flying, "enum FlyingGame {")
    # SpriteKit's geometry, nodes and actions run natively on macOS. UIKit
    # touches and the bundled textures are the only scene substitutions.
    scene = block(flying, "private final class FlyingScene:")
    scene = scene.replace("private ", "").replace("override func touches", "func touches")
    scene = scene.replace("SKSpriteNode(imageNamed:", "sprite(named:")
    result += "\n" + scene
    result += """
final class Piano {
    var power = NativeArcadePowerEffect()
    var song = NativeArcadeDifficulty.songs(level: 1)[0]
    var level = 1, stage = 0, move = 0
    var running = true, voiceOver = false, reduceMotion = false
    var now: TimeInterval = 0, playbackSpeed = 1.0
    var errors = 0, played = 0, skipped = 0
    var piano: Piano { self }
    func play(_ key: Int) { played += 1 }
    func willPlayAudio(_ duration: TimeInterval) -> Bool { true }
    func hit() { move += 1 }
    func skip() { move += 1; skipped += 1 }
    func miss() -> (lostHeart: Bool, outOfHearts: Bool) { errors += 1; return (true, false) }
"""
    result += state(piano) + "\n"
    result += section(piano, "private var waitsAtKeys", "private var playbackSpeed")
    result += "func tap(_ key: Int) { let expected = song.notes[move]\n" + key + "\n}"
    result += "\nfunc tick() { let date = Date(timeIntervalSinceReferenceDate: now)\n" + tick + "\n}\n}\n"
    result += """
final class Stacker {
    var level = 1, stage = 0, running = true
    var now: TimeInterval = 0
    var scenePhase = Phase.active, power = NativeArcadePowerEffect()
    var placed = 0, missedCount = 0
    func advance() { placed += 1 }
    func onMiss() -> Bool { missedCount += 1; return false }
"""
    result += state(stack) + "\n"
    result += block(stack, "private struct Block").replace("private ", "") + "\n"
    result += block(stack, "private var speed").replace("private ", "") + "\n"
    result += stack[stack.index("private func movingCenter"):].replace("private ", "").replace("Date()", "Date(timeIntervalSinceReferenceDate: now)")
    result += """
final class Sprint {
    var startingHearts = 3, stage = 0, now: TimeInterval = 0
    var power = NativeArcadePowerEffect()
    var arcadeRound: Round? = Round()
    var onLifeLost: (() -> Void)? = {}
    var completions = 0
    func onRoundFinished() { completions += 1 }
"""
    result += state(sprint) + "\n"
    result += section(sprint, "private static let courses", "private let timer").replace("private ", "")
    result += block(sprint, "private func arrival").replace("private ", "") + "\n"
    result += section(sprint, "private func rockArrival", "private func close").replace("private ", "")
    appearance = block(sprint, ".onAppear {")
    result += "func prepare() " + appearance.replace(".onAppear ", "") + "\n}\n"
    result += """
final class AudioGate {
    struct Selection { var voiceOn = true; var volume: Float = 0.8 }
    var selection: Selection? = .init(), suppressesGameAudio = false
    var gameplayAudioEnd = -Double.infinity
    func now() -> Double { 0 }
"""
    result += block(power, "func willPlayGameAudio") + "\n}\n"
    # Test the same early-stop closure before and after the outcome parameter
    # was added. An unqualified onFinish() is how the old host reported wins.
    result += """
final class Ending {
    var run = NativeArcadeRun(stageCount: 3), calls = [Bool]()
    func isCurrent() -> Bool { true }
    func onFinish(_ won: Bool = true) { calls.append(won) }
    func end(_ checkpoint: NativeArcadeRun.Checkpoint) """
    result += block(host, "onEnd: { if isCurrent()").removeprefix("onEnd: ") + "\n"
    for modifier in ("allowsHitTesting", "accessibilityHidden"):
        condition = section(host, "." + modifier + "(", "\n").strip()
        result += "func " + modifier + "(_ activeBoard: NativeArcadeRun.Board, leavingBoard: Bool) -> Bool { "
        result += condition[len(modifier) + 2:-1] + " }\n"
    result += "}\n"
    return result


def main():
    with tempfile.TemporaryDirectory(prefix="sona-arcade-") as tmp:
        work = Path(tmp)
        src = work / "BoardChecks.swift"
        src.write_text(make_source())
        binary = work / "checks"
        subprocess.run(["swiftc", "-parse-as-library", "-module-cache-path", str(work / "modules"),
                        str(src), "-o", str(binary)], check=True)
        return subprocess.run([str(binary)]).returncode


if __name__ == "__main__":
    sys.exit(main())
