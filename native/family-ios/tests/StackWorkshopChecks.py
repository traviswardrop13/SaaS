#!/usr/bin/env python3
"""Run the real Swift stacking handlers on macOS. Pass a pre-fix family-ios path to compare."""
from pathlib import Path
import runpy
import subprocess
import tempfile

tools = runpy.run_path(str(Path(__file__).with_name("arcade-checks.py")))
read, block, state = [tools[name] for name in ("read", "block", "state")]
arcade = read("ArcadeRoundView")
board = block(arcade, "private struct StackerBoard:")
swift = """
import Foundation
enum Phase { case active, inactive }
""" + read("NativeArcadeMotionClock") + read("NativeArcadeDifficulty")
swift += block(read("NativeArcadePowerBoard"), "struct NativeArcadePowerEffect:")
swift += """
final class Stacker {
    var level = 1, stage = 0, running = true
    var now: TimeInterval = 0
    var scenePhase = Phase.active, power = NativeArcadePowerEffect()
    var placed = 0, lost = 0
    func advance() { placed += 1 }
    func onMiss() -> Bool { lost += 1; return false }
""" + state(board) + "\n" + block(board, "private struct Block").replace("private ", "") + "\n"
swift += block(board, "private var speed").replace("private ", "") + "\n"
if "private enum Celebration" in board:
    swift += block(board, "private enum Celebration").replace("private ", "") + "\n"
    swift += block(board, "private func celebration").replace("private ", "") + "\n"
swift += board[board.index("private func movingCenter"):].replace("private ", "").replace("Date()", "Date(timeIntervalSinceReferenceDate: now)")
swift += """
let tower = Stacker()
precondition(tower.blocks.count == 5, "Workshop must start on all five charge blocks")
"""
if "private enum Celebration" in board:
    swift += "enum Workshop {\n" + block(arcade, "enum Sound {") + "\n"
    swift += block(arcade, "private static func wave(_ sound: Sound)").replace("private ", "") + "\n}\n"
    swift += """
precondition(tower.blocks.map { $0.paint } == ["green", "yellow", "orange", "coral", "purple"])
for width: CGFloat in [320, 390, 640] {
    let unit = Stacker.Block.unit(width)
    precondition(abs(unit * Stacker.Block.base - min(240, width * 0.62)) < 0.01)
    let game = Stacker()
    game.playWidth = width
    game.clock.restart(at: 0, speed: game.speed)
    let start = game.movingCenter(at: Date(timeIntervalSinceReferenceDate: 0))
    precondition(abs((start - 0.5 - 0.58 / 2) * unit + width / 2 + 8) < 0.01)
    // Deliberately land with a 20% overhang, then drop a gold block squarely on it.
    let span = (width + 16) / unit - 0.58
    game.now = (0.5 - 0.58 * 0.2 / span) / game.speed
    game.drop()
    precondition(game.offcut != nil && game.lost == 0 && game.placed == 1)
    precondition(abs(game.blocks.last!.width - 0.58 * 0.8) < 0.0001)
    precondition(abs(game.offcut!.width - 0.58 * 0.2) < 0.0001)
    game.golden = true
    game.now += 0.5 / game.speed
    game.drop()
    precondition(game.blocks.last!.paint == "gold" && game.blocks.last!.width == Stacker.Block.base)

    for level in 1...3 {
        var previous = Stacker.Block.foundation
        for floor in 0..<3 {
            let run = Stacker()
            run.playWidth = width
            run.blocks = previous
            run.level = level
            run.stage = floor
            run.clock.restart(at: 0, speed: run.speed)
            run.animationClock.restart(at: 0, speed: 1)
            let goal = NativeArcadeDifficulty.stackGoal(level: level, stage: floor)
            var callbacks = 0
            for _ in 0..<goal {
                run.now += 0.5 / run.speed
                run.drop(whenComplete: { callbacks += 1 })
            }
            precondition(run.placed == goal - 1 && run.lost == 0 && callbacks == 1)
            precondition(run.blocks.count == previous.count + goal && run.streak == goal)
            precondition(run.finish == run.now && run.speed == 0)
            run.drop(whenComplete: { callbacks += 1 })
            precondition(run.blocks.count == previous.count + goal && callbacks == 1)
            previous = run.blocks
            func phase(_ delta: TimeInterval) -> Stacker.Celebration {
                run.celebration(at: run.now + delta, height: 755)
            }
            precondition(phase(1) == .floor)
            if floor < 2 {
                precondition(phase(2.21) == .done)
            } else {
                precondition(phase(2.21) == .ready && phase(8.19) == .ready)
                precondition(phase(8.21) == .launching && phase(9.5) == .moon && phase(12) == .done)
                run.launched = run.now + 3
                precondition(phase(3.01) == .launching && phase(4.5) == .moon && phase(6.2) == .done)
                run.animationClock.setSpeed(0, at: run.now + 3)
                let held = run.animationClock.position(at: run.now + 30)
                precondition(held == run.launched)
            }
        }
    }
}
for sound in [Workshop.Sound.thunk, .perfect, .miss, .gold, .blast] {
    let bytes = Workshop.wave(sound)
    precondition(bytes.starts(with: "RIFF".utf8))
    precondition(bytes.count == 44 + Int(24000 * sound.duration) * 2)
    precondition(bytes.dropFirst(44).contains { $0 != 0 })
}
print("Stacker · five charge blocks, 27 floors, overhangs, gold, paused and automatic rockets, 5 sounds")
"""
with tempfile.TemporaryDirectory(prefix="sona-stack-") as tmp:
    source = Path(tmp) / "main.swift"
    binary = Path(tmp) / "stack"
    source.write_text(swift)
    subprocess.run(["swiftc", "-module-cache-path", tmp + "/modules", str(source), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
