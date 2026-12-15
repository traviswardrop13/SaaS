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
if 'SportMatch(' not in read('ArcadeRoundView'):
    sys.exit('FAIL Hoops and Soccer still skip the playable shot and celebration clock')
dino = read('NativeDinoDig')
pop = block(discovery, 'struct BubblePopRound: View')
peek = block(discovery, 'struct PeekabooRound: View')
checks = read("SportMatch") + r"""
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
@MainActor func voiceShots(_ soccer: Bool, _ level: Int) {
    let home = SportCamera(size:.zero,soccer:soccer).home
    func ready(_ goals: Int) -> SportMatch {
        var game = SportMatch(soccer:soccer,level:level,goals:goals)
        for _ in 0..<48 { _ = game.tick(1.0/60,active:true) }
        return game
    }
    var game = ready(0)
    let speech = Progress()
    speech.isMoveActive = false
    check(!game.fire(aim:0,power:1,from:home,powered:false,active:speech.isMoveActive), "A locked board rejects shots")
    speech.isMoveActive = true
    let clean = soccer ? game.openSide : game.target
    check(!game.fire(aim:clean,power:1,from:home,powered:true,active:false), "No shots when paused")
    check(game.fire(aim:clean,power:1,from:home,powered:true,active:true), "Earned shot accepted")
    for _ in 0..<30 { _ = game.tick(1.0/60,active:true) }
    let paused = game.ball
    speech.isMoveActive = false
    for _ in 0..<180 { check(!game.tick(1.0/60,active:speech.isMoveActive), "No scoring a stale shot") }
    check(game.ball == paused && game.phase == .flying, "Paused shot remains frozen")
    speech.isMoveActive = true
    for _ in 0..<180 { if game.tick(1.0/60,active:speech.isMoveActive) { speech.advance() } }
    check(speech.moves == 1, "Resume delivered exactly one point")
    func attempt(_ waiting: SportMatch, _ aim: Double, _ powered: Bool) -> (Bool,Double) {
        var shot = waiting
        _ = shot.fire(aim:aim,power:1,from:home,powered:powered,active:true)
        let x = shot.destination.x
        for _ in 0..<230 { if shot.tick(1.0/60,active:true) { return (true,x) } }
        return (false,x)
    }
    for direction in [-1.0,1.0] {
        var waiting = ready(5)
        for _ in 0..<300 {
            if soccer ? abs(waiting.predicted) < 0.05 : (waiting.predicted - waiting.target) * direction < 0 { break }
            _ = waiting.tick(1.0/60,active:true)
        }
        let target = soccer ? waiting.predicted : waiting.target
        let close = target + direction * 0.67
        check(!attempt(waiting,close,false).0, "Near miss earns no assist in preview")
        let assisted = attempt(waiting,close,true)
        check(assisted.0, "Voice bends a near save or pulls a near shot to the rim")
        if soccer {
            check(abs(assisted.1-target) > 0.85 && abs(assisted.1) < 1.95, "Bent kick avoids keeper and posts")
        } else { check(abs(assisted.1-waiting.predicted) < 0.001, "Magnet tracks a moving rim") }
        check(!attempt(waiting,soccer ? target : direction * 4,true).0, "A wide miss or direct block still needs a retry")
        let good = soccer ? direction * 1.6 : waiting.target
        let made = attempt(waiting,good,true)
        check(made.0 && abs(made.1 - (soccer ? good : waiting.predicted)) < 0.001, "Clean shot kept its aim")
    }
    if soccer {
        var moving = ready(5)
        var checkedPost = false
        for _ in 0..<280 {
            let aimed = moving.openSide
            var shot = moving
            _ = shot.fire(aim:aimed,power:1,from:home,powered:true,active:true)
            check(abs(aimed-moving.predicted) > 0.85 && shot.destination.z > 6.3, "Gold guide points to a makeable shot")
            if !checkedPost && abs(moving.predicted) > 1.1 && abs(moving.predicted) < 1.25 {
                check(!attempt(moving,moving.predicted + (moving.predicted < 0 ? -0.64 : 0.64),true).0, "Bend cannot go outside the post")
                checkedPost = true
            }
            _ = moving.tick(0.037,active:true)
        }
        check(checkedPost, "Did not reach post")
    }
}
@main struct Tests {
    @MainActor static func main() async throws {
        Peek().run()
        let url = URL(fileURLWithPath:"SonaNativePreview/Resources/ArcadeDino/dino-catalog.json")
        let catalog = try JSONDecoder().decode(NativeDinoCatalog.self, from: Data(contentsOf:url))
        for level in 1...3 {
            Pop().run(level)
            for soccer in [false,true] { voiceShots(soccer, level) }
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
with tempfile.TemporaryDirectory(prefix='sona-sport-') as folder:
    file = Path(folder)/'Checks.swift'
    file.write_text(dino + '\n' + read('NativeArcadeDifficulty') + '\n' + checks)
    binary = Path(folder)/'check'
    subprocess.run(['xcrun','swiftc','-parse-as-library','-module-cache-path',
                    str(Path(tempfile.gettempdir())/'sona-sport-modules'), str(file), '-o', str(binary)], check=True)
    sys.exit(subprocess.run([str(binary)], cwd=root).returncode)
