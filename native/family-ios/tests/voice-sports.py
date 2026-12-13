#!/usr/bin/env python3
"""Run actual Swift gestures, shots and digging with a controlled turn and clock.
Give an earlier Swift project as argument to see the checks fail before the changes.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]).resolve()
sources = root / 'SonaNativePreview/Sources'
def read(name):
    return (sources / (name + '.swift')).read_text()

def block(game, marker):
    start = game.index(marker)
    depth = 0
    for n in range(game.index('{', start), len(game)):
        depth += (game[n] == '{') - (game[n] == '}')
        if not depth:
            return game[start:n + 1].replace('private ', '')
    raise ValueError(marker)

discovery = read('DiscoveryGamesView')
board = read('ArcadeRoundView').split('private struct TargetBoard: View {')[1]
dino = read('NativeDinoDig')
pop = block(discovery, 'struct BubblePopRound: View')
peek = block(discovery, 'struct PeekabooRound: View')
shots = board[board.index('    private func movingTarget'):]
shots = shots.replace('withAnimation(.easeOut(duration: flight)) {','do {')
shots = shots.replace('try? await Task.sleep(nanoseconds: 430_000_000)','await Task.yield()')
checks = r"""
import Foundation
import CoreGraphics
@MainActor var failures = Set<String>()
@MainActor var assertions = 0
@MainActor func check(_ ok: Bool, _ title: String) {
    assertions += 1
    if !ok { failures.insert(title) }
}
enum Phase { case active, inactive }
final class Progress {
    var isMoveActive = true
    var power = true
    var hasVoicePower: Bool { power && isMoveActive }
    var moves = 0
    func advance() { moves += 1; isMoveActive = false }
}
@MainActor final class Pop {
    var scenePhase = Phase.active
    var wave = 0, popped: Set<Int> = [], completedPops = 0, bonus = false, giant = false
    var level = 1, waves = 5, wins = 0, speechGameProgress: Progress? = Progress()
    func onComplete() { wins += 1 }
""" + '\n'.join(block(pop, name) for name in
    ['var bubbles:', 'var total:', 'var twinPair:', 'func pop(', 'func finishGiant('] if name in pop)
if 'var twinPair:' not in pop:
    checks += '\nvar twinPair: Range<Int>? { nil }'
checks += r"""
    func run(_ stage: Int) {
        level = stage
        let speech = speechGameProgress!
        speech.power = false
        pop(0)
        check(completedPops == 1 && twinPair == nil, "Plain bubbles stay single")
        popped.removeAll(); completedPops = 0
        speech.power = true
        scenePhase = .inactive
        pop(0)
        check(completedPops == 0, "A paused board rejects taps")
        popped.removeAll(); completedPops = 0; scenePhase = .active
        for turn in 0..<waves {
            speech.isMoveActive = false
            pop(2)
            check(popped.isEmpty && twinPair == nil, "No bubbles while waiting")
            speech.isMoveActive = true
            let pair = twinPair ?? 0..<2
            check(twinPair != nil && pair.count == 2 && pair.lowerBound % 2 == 0 && pair.upperBound <= bubbles,
                  "A spoken turn links a real pair")
            let tapped = turn % 2 == 0 ? pair.lowerBound : pair.upperBound - 1
            pop(tapped); pop(tapped)
            check(popped == Set(pair) && twinPair == nil, "Either twin pops both exactly once")
            for i in 0..<bubbles { pop(i) }
            if bonus {
                check(twinPair == nil, "Bonus waves cannot reissue a pair")
                for i in 0..<bubbles { pop(i) }
            }
        }
        check(wins == 0 && giant && speech.moves == 4, "Final bubble still needs a tap")
        finishGiant(); finishGiant()
        check(wins == 1 && speech.moves == 5 && completedPops == total, "Exactly five waves and one win")
    }
}
@MainActor final class Peek {
    enum Stage { case watch, shuffling, guess, found }
    var scenePhase = Phase.active
    var phase = Stage.guess, order = [0,1,2], hidingDoor = 1, wrongDoor: Int?, finds = 0, clue = false
    var goal = 5, wins = 0, speechGameProgress: Progress? = Progress()
    func onComplete() { wins += 1 }
""" + '\n'.join(block(peek, name) for name in
    ['var excludedDoor:', 'func guess(', 'func nextFind('] if name in peek)
if 'var excludedDoor:' not in peek:
    checks += '\nvar excludedDoor: Int? { nil }'
checks += r"""
    func run() {
        let speech = speechGameProgress!
        for turn in 0..<goal {
            phase = .guess; hidingDoor = turn % 3
            speech.isMoveActive = false
            guess(hidingDoor)
            check(excludedDoor == nil && finds == turn, "No tracks without an earned turn")
            speech.isMoveActive = true; speech.power = false
            check(excludedDoor == nil, "No tracks in preview")
            speech.power = true
            let blocked = excludedDoor ?? (hidingDoor + 1) % 3
            check(excludedDoor != nil && blocked != hidingDoor && order.contains(blocked), "Tracks leave two doors, including the fox")
            guess(blocked)
            check(wrongDoor == nil && !clue, "Off-trail tap cannot reveal an answer")
            if let decoy = order.first(where: { $0 != blocked && $0 != hidingDoor }) {
                guess(decoy)
                check(clue && excludedDoor == nil && speech.moves == turn, "Clue stays available after a wrong choice")
            }
            guess(hidingDoor); guess(hidingDoor)
            check(finds == turn + 1 && speech.moves == finds, "A fox earns one move")
            nextFind()
        }
        check(wins == 1, "Peekaboo ends exactly once")
    }
}
@MainActor final class Shots {
    let isSoccer: Bool, level: Int
    var goals = 0, started = Date(), ballPosition: CGPoint?, feedback = ""
    var shotTask: Task<Void, Never>?, missedShots = 0, stoppedTarget: CGFloat?
    var speechGameProgress: Progress? = Progress(), scenePhase = Phase.active
    var launchTime: Date?, launchAim: CGFloat = 0.5, reduceMotion = false
    init(_ soccer: Bool, _ stage: Int) { isSoccer = soccer; level = stage }
    func advance() { goals += 1 }
    func attempt(_ x: CGFloat, target: CGFloat = 0.5) async -> (Bool, CGFloat?) {
        let previous = goals
        stoppedTarget = target; missedShots = 0
        fire(at:x, width:300, height:460)
        let landing: CGFloat? = ballPosition.map { $0.x / 300 }
        await shotTask?.value
        return (goals == previous + 1, landing)
    }
    func run() async {
        let speech = speechGameProgress!
        let good: CGFloat = isSoccer ? 0.74 : 0.5
        speech.isMoveActive = false
        let locked = await attempt(good)
        check(!locked.0 && locked.1 == nil, "A locked board rejects shots")
        speech.isMoveActive = true
        scenePhase = .inactive
        let paused = await attempt(good)
        check(!paused.0 && paused.1 == nil, "No shots when paused")
        scenePhase = .active
        let before = goals
        missedShots = 0
        fire(at:good,width:300,height:460)
        speech.isMoveActive = false
        await shotTask?.value
        check(goals == before && ballPosition == nil, "No scoring a stale shot")
        speech.isMoveActive = true
        for direction: CGFloat in [-1,1] {
            let near: CGFloat = 0.5 + direction * (isSoccer ? 0.105 : 0.165)
            speech.power = false
            let close = await attempt(near)
            check(!close.0, "Near miss has no assist in preview")
            speech.power = true
            let saved = await attempt(near)
            check(saved.0, isSoccer ? "Curve kick saves a close kick" : "Magnet rim saves a close shot")
            if let x = saved.1 {
                if isSoccer {
                    check((x - 0.5) * direction > 0.142 && (0.16...0.84).contains(x), "Bent kick avoids keeper and posts")
                } else { check(abs(x - 0.5) < 0.001, "Magnet pulls near shots to the rim") }
            }
            let wild = await attempt(isSoccer ? 0.5 : 0.5 + direction * 0.3)
            check(!wild.0, "A wide miss or direct block still needs another try")
            let clean = await attempt(good)
            check(clean.0 && abs((clean.1 ?? -1) - good) < 0.001, "A successful shot keeps its aim")
        }
        if isSoccer {
            let side = await attempt(0.17, target:0.26)
            check(!side.0, "No bending outside the posts")
            stoppedTarget = nil
            for n in 0..<280 {
                goals = n % 8; missedShots = n % 3
                let date = started.addingTimeInterval(Double(n) * 0.037)
                let left = openCorner(-1, at:date), right = openCorner(1, at:date)
                check(left || right, "Leave at least one corner open")
                if left { check(projectedShot(at:0.22, now:date, powered:true).hit, "Left arrow shows a makeable shot") }
                if right { check(projectedShot(at:0.78, now:date, powered:true).hit, "Right arrow shows a makeable shot") }
            }
        }
    }
""" + shots
checks += r"""
@main struct Tests {
    @MainActor static func main() async throws {
        Peek().run()
        let url = URL(fileURLWithPath:"SonaNativePreview/Resources/ArcadeDino/dino-catalog.json")
        let catalog = try JSONDecoder().decode(NativeDinoCatalog.self, from: Data(contentsOf:url))
        for level in 1...3 {
            Pop().run(level)
            for soccer in [false,true] { await Shots(soccer, level).run() }
            for width: CGFloat in [195, 320, 450] {
                var plain = NativeDinoDig(catalog:catalog,level:level)
                plain.resize(.init(width:width,height:width*1.3))
                check(plain.earnBrush(), "Can earn a brush")
                var superBrush = plain
                for _ in 0..<240 { _ = superBrush.advance(seconds:0.05) }
                check(superBrush.cleared.isEmpty && superBrush.phase == .ready, "A brush never clears sand by itself")
                superBrush = plain
                let point = CGPoint(x:plain.pit.midX,y:plain.pit.midY)
                plain.rub(at:point)
                superBrush.rub(at:point, powered:true)
                check(superBrush.cleared.isStrictSuperset(of:plain.cleared), "Wider brush clears extra sand")
                check(superBrush.rubs == 1 && superBrush.found == 0, "One rub awards no bonus bones")
            }
        }
        print(assertions, "checks of voice powers in Bubble Pop, Peekaboo, Dino Dig, Hoops and Soccer Goal")
        for item in failures.sorted() { print("FAIL",item) }
        if !failures.isEmpty { exit(1) }
    }
}
"""
if 'powered: Bool' not in dino:
    checks = checks.replace('rub(at:point, powered:true)', 'rub(at:point)')
if 'private func openCorner' not in shots:
    # The original board shows no corner guides.
    checks = checks[:checks.index('            stoppedTarget = nil\n            for n in 0..<280')] + '''
            check(false, "No projected soccer guides")
''' + checks[checks.index('        }\n    }\n    private func movingTarget'):]
with tempfile.TemporaryDirectory(prefix='sona-sport-') as folder:
    file = Path(folder)/'Checks.swift'
    file.write_text(dino + '\n' + read('NativeArcadeDifficulty') + '\n' + checks)
    binary = Path(folder)/'check'
    subprocess.run(['xcrun','swiftc','-parse-as-library','-module-cache-path',
                    str(Path(tempfile.gettempdir())/'sona-sport-modules'), str(file), '-o', str(binary)], check=True)
    sys.exit(subprocess.run([str(binary)], cwd=root).returncode)
