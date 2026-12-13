// Fixtures for arcade-checks.py. The script appends the production handlers.
import Foundation
import SpriteKit

enum Phase { case active, inactive }
enum PianoVoice { static let noteDuration = 0.55 }
final class NativeArcadeRoundRecord {
    var currentCount = 0
    func recordMove(qualifies: Bool) { currentCount = qualifies ? currentCount + 1 : 0 }
    func recordPushedBlock() { currentCount += 1 }
    func recordStars() { currentCount += 1 }
}
struct Round { var level = 1; var record: NativeArcadeRoundRecord? = .init() }
struct UIEvent {}
final class UITouch: NSObject {
    var point: CGPoint = .zero
    func location(in scene: SKScene) -> CGPoint { point }
}
func sprite(named: String) -> SKSpriteNode { SKSpriteNode(color: .white, size: .zero) }

@main struct ArcadeChecks {
    static var failures = 0
    static var assertions = 0
    static func check(_ condition: Bool, _ label: String) {
        assertions += 1
        if !condition { print("FAIL", label); failures += 1 }
    }

    static func testPiano() {
        let fourth = Piano()
        fourth.move = 3
        fourth.clock.restart(at: 0, speed: 1)
        fourth.now = 0.1
        fourth.tick()
        fourth.tap(fourth.song.notes[3])
        check(fourth.errors == 0 && fourth.move == 3, "Piano Tiles: early correct key cost a heart")
        fourth.reduceMotion = true
        fourth.tick()
        fourth.tap(fourth.song.notes[3])
        check(fourth.move == 4, "Piano Tiles: stationary note at keys refuses a correct tap")
        let bounce = Piano()
        bounce.tap(0)
        bounce.now = 0.05
        bounce.tap(0)
        check(bounce.move == 1 && bounce.played == 1, "Piano Tiles: double tap played two consecutive Cs")
        let late = Piano()
        late.move = 4
        late.clock.restart(at: 0, speed: 1)
        late.now = 3.2
        late.tick()
        check(late.move == 5 && late.errors == 1 && late.skipped == 1, "Piano Tiles: late tile must use one miss")
        let audio = AudioGate()
        audio.selection?.volume = 0
        check(!audio.willPlayGameAudio(duration: 0.55), "Piano Tiles: muted profile played a note")
        audio.selection?.volume = 0.8
        audio.suppressesGameAudio = true
        check(!audio.willPlayGameAudio(duration: 0.55), "Piano Tiles: note over listening")
        audio.suppressesGameAudio = false
        check(audio.willPlayGameAudio(duration: 0.55) && audio.gameplayAudioEnd == 550, "Piano Tiles: note tail")
        for level in 1...3 {
            for (stage, song) in NativeArcadeDifficulty.songs(level: level).enumerated() {
                let hand = Piano()
                hand.level = level; hand.stage = stage; hand.song = song
                for note in song.notes {
                    hand.clock.restart(at: hand.now, speed: 1)
                    hand.now += song.fall
                    hand.tick()
                    guard hand.move < song.notes.count else { break }
                    hand.tap(note)
                }
                check(hand.move == song.notes.count && hand.played == hand.move && hand.errors == 0, "Piano Tiles: \(song.title)")
            }
        }
        print("Piano Tiles · 12 songs, timing, mute and repeat taps")
    }

    static func testStacker() {
        let rapid = Stacker()
        rapid.clock.restart(at: 0, speed: rapid.speed)
        for _ in 0..<8 { rapid.drop() }
        check(rapid.missedCount > 0 && rapid.placed < 8, "Block Stacker: tapping instantly builds the whole tower")
        check(rapid.blocks.allSatisfy { $0.width >= 0.58 * 0.6 }, "Block Stacker: block narrower than 60% of initial width")
        for level in 1...3 {
            for stage in 0..<3 {
                let tower = Stacker()
                tower.level = level; tower.stage = stage
                tower.clock.restart(at: 0, speed: tower.speed)
                let goal = NativeArcadeDifficulty.stackGoal(level: level, stage: stage)
                for _ in 0..<goal {
                    tower.now += 0.5 / tower.speed
                    tower.drop()
                }
                check(tower.placed == goal && tower.missedCount == 0, "Block Stacker: centered tower \(level)-\(stage)")
            }
        }
        print("Block Stacker · 9 floors, instant taps and precise drops")
    }

    static func testSprint() {
        for level in 1...3 {
            let shared = Round(level: level)
            for stage in 0..<3 {
                let race = Sprint()
                race.stage = stage; race.arcadeRound = shared
                race.prepare()
                race.resume()
                for index in race.rhythm.indices {
                    let target = race.arrival(at: index) + 0.01
                    if index > 0 && race.rockAfter.contains(index - 1) {
                        race.now = (race.arrival(at: index - 1) + 0.6) / race.runningSpeed
                        race.advance()
                    }
                    race.lane = race.rhythm[index]
                    race.now = target / race.runningSpeed
                    race.advance()
                }
                race.advance()
                check(race.finished && race.completions == 1 && race.lives.hearts == 3, "Sound Sprint: finish \(level)-\(stage)")
                check(race.stars == (stage + 1) * race.rhythm.count && race.stars == shared.record?.currentCount,
                      "Sound Sprint: counter reset at stretch \(stage + 1) of level \(level)")
            }
        }
        let race = Sprint()
        race.prepare(); race.resume()
        race.now = 1; race.pause(); race.now = 100; race.advance()
        check(!race.finished && race.nextItem == 0, "Sound Sprint: paused run continued")
        race.resume(); race.lane = race.rockLane(0); race.now += 1.5; race.advance()
        check(race.lives.hearts == 2, "Sound Sprint: collision did not cost exactly one heart")
        print("Sound Sprint · 9 stretches, pause, rocks and star totals")
    }

    static func testFlying() {
        let ending = FlyingScene(game: .glide, goal: 1)
        ending.start(hearts: 1)
        ending.addGate()
        ending.gates[0].node.position.x = ending.balloon.position.x - 50.9
        ending.balloon.position.y = 95
        ending.verticalSpeed = -150
        ending.updateGlide(0.01, worldSeconds: 0.01)
        ending.restoreLife()
        for _ in 0..<300 { ending.updateGlide(0.01, worldSeconds: 0.01) }
        check(ending.progress == 1, "Flappy Glide: last-heart collision consumed final gate before revival")
        let edge = FlyingScene(game: .rise, goal: 1)
        edge.start(hearts: 3)
        edge.shield.position = CGPoint(x: 36, y: 420)
        edge.addBlock()
        edge.blocks[0].node.position = edge.shield.position
        let touch = UITouch()
        touch.point = CGPoint(x: 100, y: 410)
        edge.touchesBegan([touch], with: nil)
        touch.point.x -= 30
        edge.touchesMoved([touch], with: nil)
        check(edge.progress == 0, "Rise Up: dragging outward at the edge credited a stationary shield")
        let pair = FlyingScene(game: .rise, goal: 1)
        pair.record = NativeArcadeRoundRecord()
        pair.start(hearts: 3)
        pair.addBlock(); pair.addBlock()
        for i in 0...1 { pair.blocks[i].node.position = pair.shield.position }
        pair.touchesBegan([touch], with: nil)
        touch.point.x += 120
        pair.touchesMoved([touch], with: nil)
        check(pair.record?.currentCount == 1, "Rise Up: one swipe counted blocks after finish")
        for size in [CGSize(width: 320, height: 568), CGSize(width: 390, height: 844), CGSize(width: 1024, height: 1366)] {
            flyAndClimb(size)
        }
        print("Flappy Glide and Rise Up · 27 flights and 27 climbs, final gate revival, edges and overcount")
    }

    static func flyAndClimb(_ size: CGSize) {
        for level in 1...3 {
            for stage in 0..<3 {
                let goal = NativeArcadeDifficulty.glideGoal(level: level, stage: stage)
                let flight = FlyingScene(game: .glide, goal: goal)
                flight.size = size
                flight.start(hearts: 3)
                flight.level = level; flight.stage = stage
                var wins = 0
                flight.onStop = { if $0 { wins += 1 } }
                for frame in 0..<5000 where flight.playing {
                    // Only legal taps steer the balloon. Gravity, speed,
                    // gap placement, collisions and scoring are production code.
                    let middle = flight.gates.first(where: { !$0.crossed })?.middle ?? flight.size.height * 0.47
                    if flight.balloon.position.y < middle - 31 && flight.verticalSpeed < 0 {
                        let t = UITouch()
                        flight.touchesBegan([t], with: nil)
                        flight.touchesEnded([t], with: nil)
                    }
                    flight.update(Double(frame) / 60)
                }
                check(flight.progress == goal && wins == 1 && flight.hearts == 3, "Flappy Glide: \(size) \(level)-\(stage) hearts=\(flight.hearts), progress=\(flight.progress)")
                let climb = FlyingScene(game: .rise, goal: 8 + stage)
                climb.size = size
                climb.start(hearts: 3)
                climb.level = level; climb.stage = stage
                var cleared = 0
                climb.onStop = { if $0 { cleared += 1 } }
                for frame in 0..<5000 where climb.playing {
                    climb.update(Double(frame) / 60)
                    if let block = climb.blocks.first(where: { !$0.pushed && $0.node.position.y < size.height * 0.66 }) {
                        let t = UITouch()
                        t.point = climb.shield.position
                        climb.touchesBegan([t], with: nil)
                        t.point = block.node.position
                        climb.touchesMoved([t], with: nil)
                        climb.touchesEnded([t], with: nil)
                    }
                }
                check(climb.progress == 8 + stage && cleared == 1 && climb.hearts == 3, "Rise Up: \(size) \(level)-\(stage)")
            }
        }
    }

    static func testCheckpoints() {
        for stages in [3, 4] {
            var run = NativeArcadeRun(stageCount: stages)
            for n in 0..<stages {
                let board = NativeArcadeRun.Board(stage: n)
                check(run.phase == .board(board), "Missing stage \(n)")
                check(!run.loseLife(board), "Life loss completed the game")
                guard case .checkpoint(let life) = run.phase else { check(false, "Life checkpoint missing"); return }
                check(!run.finishBoard(board), "Finish leaked through life gate")
                run.earn(life); run.earn(life)
                check(run.phase == .board(board) && run.restoredLives == n + 1, "Revive must resume same board once")
                check(run.finishBoard(board) == (n == stages - 1), "Wrong stage finish")
                if n < 2 {
                    guard case .checkpoint(let next) = run.phase else { check(false, "Stage gate missing"); return }
                    run.earn(life)
                    check(run.phase == .checkpoint(next), "Old life reused on next card")
                    run.earn(next)
                }
            }
        }
        for loss in [true, false] {
            let host = Ending(), board = NativeArcadeRun.Board(stage: 0)
            check(host.allowsHitTesting(board, leavingBoard: false) && !host.accessibilityHidden(board, leavingBoard: false),
                  "Active board must remain usable")
            check(!host.allowsHitTesting(board, leavingBoard: true) && host.accessibilityHidden(board, leavingBoard: true),
                  "Retry or replay can race the checkpoint while audio closes")
            _ = loss ? host.run.loseLife(board) : host.run.finishBoard(board)
            guard case .checkpoint(let checkpoint) = host.run.phase else { check(false, "No checkpoint"); return }
            host.end(checkpoint); host.end(checkpoint)
            check(host.calls == [false] && host.run.phase == .endedEarly, "Stopping early claimed a full game, loss=\(loss)")
        }
        print("Arcade host · both stage counts, new lives, stale credit, early exit")
    }

    static func testVoicePowers() {
        let boost = NativeArcadePowerEffect(speed: 0.55, revision: 1)
        // The microphone's temporary heart protection and an expired power
        // are not an earned effect. Exercise the real board rules with each.
        for (effect, earned) in [(boost, true), (.init(suppressesAudio: true), false),
                                 (.init(speed: 0.55), false), (.init(revision: 1), false),
                                 (.init(speed: 0.55, suppressesAudio: true, revision: 1), false)] {
            let keys = Piano()
            keys.power = effect; keys.move = 3
            keys.clock.restart(at: 0, speed: effect.speed)
            keys.now = 0.1; keys.tick()
            keys.tap(keys.song.notes[3])
            check(keys.move == (earned ? 4 : 3), "Star keys: only an earned power lights the next key early")
            let hold = Piano()
            hold.power = effect; hold.move = 3
            hold.clock.restart(at: 0, speed: effect.speed)
            hold.now = 7.9; hold.tick()
            if earned {
                hold.tap((hold.song.notes[3] + 1) % 7)
                hold.power = .init(revision: 1)
                hold.now = 8.1; hold.tick()
                check(hold.move == 3 && hold.errors == 0, "Star keys: timeout or a wrong tap consumed the held key")
                if hold.move == 3 { hold.tap(hold.song.notes[3]) }
                check(hold.move == 4 && hold.played == 1, "Star keys: the held key must still need its tap")
            } else {
                check(hold.skipped == 1, "Star keys: waiting state leaked into a regular note")
            }

            let stack = Stacker()
            stack.power = effect
            stack.clock.restart(at: 0, speed: stack.speed)
            stack.now = 0.15 / stack.speed
            stack.drop()
            check(stack.placed == 1 && (stack.blocks.last?.width == 0.58) == earned,
                  "Magnet blocks: only earned near drops keep the full width")
            let spam = Stacker()
            spam.power = effect
            spam.clock.restart(at: 0, speed: spam.speed)
            for _ in 0..<8 { spam.drop() }
            check(spam.placed < 8, "Magnet blocks: spamming Drop won a tower")

            let race = Sprint()
            race.power = effect; race.prepare(); race.resume(); race.lane = 0
            race.now = (race.arrival(at: 0) + 0.01) / race.runningSpeed
            race.advance(); race.advance()
            check(race.stars == (earned ? 1 : 0) && race.stars == race.arcadeRound?.record?.currentCount,
                  "Star magnet: must collect an adjacent star once, only during a boost")
            race.now = (race.arrival(at: 2) + 0.01) / race.runningSpeed
            race.advance()
            check(race.stars == (earned ? 2 : 1), "Star magnet: cannot reach across two lanes")

            let glide = FlyingScene(game: .glide, goal: 2)
            glide.start(hearts: 3)
            glide.addGate()
            let normal = glide.gates[0].lower.maxY
            glide.power = effect
            for _ in 0..<20 { glide.updateGlide(0.01, worldSeconds: 0.01) }
            check((glide.gates[0].lower.maxY < normal - 10) == earned,
                  "Wide gates: existing beams separate only after an earned turn")
            glide.gates[0].node.position.x = glide.balloon.position.x
            glide.balloon.position.y = normal + 35
            glide.updateGlide(0.01, worldSeconds: 0.01)
            check(glide.gates[0].hit != earned, "Wide gates: the drawn gap and collision disagree")
            glide.power = .init(revision: 1)
            for _ in 0..<25 { glide.updateGlide(0.01, worldSeconds: 0.01) }
            if earned { check(!glide.gates[0].hit, "Wide gates: beams closed on a balloon as power expired") }

            let rise = FlyingScene(game: .rise, goal: 2)
            rise.start(hearts: 3); rise.power = effect
            rise.addBlock()
            let start = rise.shield.position
            rise.blocks[0].node.position = CGPoint(x: start.x + 20, y: start.y + 70)
            rise.updateRise(0.01)
            check(rise.progress == 0, "Giant shield: a passive deflection scored a push")
            let touch = UITouch()
            touch.point = start
            rise.touchesBegan([touch], with: nil)
            touch.point.x += 40
            rise.touchesMoved([touch], with: nil)
            touch.point.x -= 40
            rise.touchesMoved([touch], with: nil)
            check(rise.progress == (earned ? 1 : 0), "Giant shield: one drag through the outer ring should count once")
        }
        let paused = Stacker()
        paused.power = boost; paused.scenePhase = .inactive
        paused.drop()
        check(paused.placed == 0, "Magnet blocks: a suspended touch cannot place a brick")

        let lastStar = Sprint()
        lastStar.power = boost; lastStar.prepare(); lastStar.resume(); lastStar.lane = 0
        lastStar.now = (lastStar.arrival(at: 0) - 0.4) / lastStar.runningSpeed
        lastStar.advance(); lastStar.pause(); lastStar.now += 30; lastStar.advance()
        check(lastStar.stars == 0, "Star magnet: pulled star counted before arrival during pause")
        lastStar.power = .init(revision: 1); lastStar.resume()
        lastStar.now += 0.5; lastStar.advance()
        check(lastStar.stars == 1, "Star magnet: a star already moving to the fox vanished on expiry")
        lastStar.lane = 1; lastStar.now += 1.2; lastStar.advance()
        check(lastStar.stars == 1, "Star magnet: the next star used an expired boost")

        let compact = FlyingScene(game: .glide, goal: 3)
        compact.size = CGSize(width: 320, height: 480)
        compact.reduceMotion = true
        compact.start(hearts: 3); compact.addGate()
        let before = compact.gates[0].upper.minY
        compact.power = boost
        compact.updateGlide(0.01, worldSeconds: 0.01)
        check(compact.gates[0].upper.minY > before + 20, "Wide gates: reduced-motion gap should open in one frame")
        compact.power = .init(revision: 1)
        compact.updateGlide(0.01, worldSeconds: 0.01)
        check(abs(compact.gates[0].upper.minY - before) < 0.001, "Wide gates: a distant gate stayed open after power ended")
        print("Voice powers · five boards, live and expired effects, listening protection and stale speed")
    }

    static func main() {
        testPiano(); testStacker(); testSprint(); testFlying(); testCheckpoints()
        testVoicePowers()
        print("\(assertions) checks, \(failures) failures")
        if failures != 0 { exit(1) }
    }
}
