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
    # Drive the production piano tick and tap handlers with a fixed clock.
    tick = block(piano, ".onReceive(timer)").split("_ in", 1)[1][:-1]
    result = (HERE / "ArcadeChecks.swift").read_text()
    for f in ("NativeArcadeMotionClock", "NativeArcadeDifficulty", "NativeArcadeRun"):
        result += "\n" + read(f)
    result += "\n" + block(read("NativeArcadePowerBoard"), "struct NativeArcadePowerEffect:")
    # An older checkout passed in for comparison has no cues.
    cue = SRC / "ArcadeCue.swift"
    result += "\n" + (cue.read_text() if cue.exists() else "enum ArcadeCue: Hashable { case star(Int), lane }")
    result += "\n" + block(flying, "enum FlyingGame {")
    if "enum RiseSight:" in flying:
        result += "\n" + block(flying, "enum RiseSight:")
    # SpriteKit's geometry, nodes and actions run natively on macOS. UIKit
    # touches and the bundled textures are the only scene substitutions.
    scene = block(flying, "private final class FlyingScene:")
    scene = scene.replace("private ", "").replace("override func touches", "func touches")
    scene = scene.replace("SKSpriteNode(imageNamed:", "sprite(named:")
    result += "\n" + scene
    result += "\n" + read("PianoRoll") + "\n" + read("PianoSound")
    result += """
final class Piano {
    struct Context { let startingBest = 0; let record: NativeArcadeRoundRecord? = .init() }
    var round: Context? = .init()
    var roll: PianoRoll
    let layout: PianoRoll.Layout
    var power = NativeArcadePowerEffect()
    var move = 0, errors = 0, skipped = 0
    var running = true, voiceOver = false, reduceMotion = false
    var scenePhase = Phase.active
    var now = 0.0, lastTick: Double? = 0
    var pitches = [Int]()
    var outOnMiss = false
    let audio = AudioGate()
    init(level: Int = 1, stage: Int = 0, size: CGSize = CGSize(width: 390, height: 743)) {
        roll = PianoRoll(song: NativeArcadeDifficulty.songs(level: level)[stage], stage: stage, level: level)
        layout = PianoRoll.Layout(size)
    }
    var piano: Piano { self }
    func play(_ key: Int, volume: Float = 1) { pitches.append(key) }
    func willPlayAudio(_ duration: TimeInterval) -> Bool { audio.willPlayGameAudio(duration: duration) }
    func hit() { move += 1 }
    func skip() { move += 1; skipped += 1 }
    func miss() -> (lostHeart: Bool, outOfHearts: Bool) {
        if power.protectsHearts { return (false, false) }
        errors += 1
        if outOnMiss { running = false }
        return (true, outOnMiss)
    }
    func tap(_ lane: Int) { tap(lane, layout) }
    func wait(_ frames: Int) { for _ in 0..<frames { now += 1.0 / 60; tick() } }
"""
    for name in ("private var active", "private var playing", "private func tap(", "private func sound("):
        result += block(piano, name).replace("private ", "") + "\n"
    result += "func tick() {\n" + tick.replace("ProcessInfo.processInfo.systemUptime", "self.now") + "\n}\n}\n"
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
    result += "\n" + block(sprint, "struct SprintCourse {")
    result += """
final class Sprint {
    var scenePhase = Phase.active
    var startingHearts = 3, now: TimeInterval = 0
    var power = NativeArcadePowerEffect(live: true)
    var arcadeRound: Round? = Round()
    var onLifeLost: (() -> Void)?
    var mayPlayCue: (TimeInterval, Bool) -> Bool = { _, _ in true }
    let cues = CueLog()
"""
    result += state(sprint) + "\n"
    result += section(sprint, "private func advance()", "private func close").replace("private ", "")
    lane_tap = block(sprint[sprint.index("private var laneButtons:"):], "Button {")
    result += "func tapLane(_ index: Int) " + lane_tap.removeprefix("Button ") + "\n"
    appearance = block(sprint, ".onAppear {")
    result += "func prepare() " + appearance.replace(".onAppear ", "") + "\n}\n"
    result += """
final class CueLog {
    var played = [ArcadeCue]()
    func play(_ cue: ArcadeCue, volume: Float?, allowed: (TimeInterval, Bool) -> Bool) { played.append(cue) }
}
final class AudioGate {
    struct Selection { var voiceOn = true; var volume: Float = 0.8 }
    var selection: Selection? = .init(), suppressesGameAudio = false
    var gameplayAudioEnd = -Double.infinity
    // Capture commands emitted by the piano. Audio detection and real speaker
    // gating run separately in arcade-voice-checks.py against the live service.
    func willPlayGameAudio(duration: TimeInterval) -> Bool {
        guard let selection, selection.volume > 0, !suppressesGameAudio else { return false }
        gameplayAudioEnd = max(gameplayAudioEnd, duration * 1_000)
        return true
    }
}
"""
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
