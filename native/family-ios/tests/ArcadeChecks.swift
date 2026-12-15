// Fixtures for arcade-checks.py. The script appends the production handlers.
import Foundation
import SpriteKit

enum Phase { case active, inactive }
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
        let third = Piano()
        third.wait(420)
        check(third.move == 0 && third.roll.notes.count == 1 && third.roll.notes.first?.atRest == true,
              "Piano Tiles: first key must wait for a tap")
        third.tap(3)
        check(third.errors == 0 && third.move == 0 && third.pitches == [PianoSound.thud],
              "Piano Tiles: wrong lane costs no heart")
        third.tap(0)
        third.wait(3)
        third.tap(0)
        check(third.move == 1 && third.pitches == [PianoSound.thud, 0], "Piano Tiles: double tap played two consecutive Cs")
        third.wait(240); third.tap(0); third.wait(240); third.tap(2)
        check(third.move == 3 && third.pitches.last == 4, "Piano Tiles: lane 2 plays G in Twinkle Twinkle")
        third.wait(6); third.tap(2)
        check(third.errors == 0 && third.move == 3, "Piano Tiles: early correct key cost a heart")
        third.reduceMotion = true
        third.wait(20); third.tap(2)
        check(third.move == 4 && third.pitches.last == 4, "Piano Tiles: stationary note at keys refuses a correct tap")

        let late = Piano(level: 3, stage: 1)
        late.wait(156)
        check(late.roll.notes.count >= 3, "Piano Tiles: the beat should leave multiple notes in flight")
        late.scenePhase = .inactive
        let paused = late.roll.elapsed
        late.wait(180)
        check(paused == late.roll.elapsed && late.skipped == 0, "Piano Tiles: inactive board advanced")
        late.scenePhase = .active
        late.wait(60)
        check(late.skipped == 1 && late.errors == 1 && late.roll.helped, "Piano Tiles: slip must cost a single heart and ease tempo")
        late.wait(90)
        check(late.skipped >= 2 && late.errors == 1, "Piano Tiles: adjacent flying notes drained multiple hearts")
        let revive = Piano(stage: 1)
        revive.outOnMiss = true
        revive.wait(360)
        check(revive.move == 0 && !revive.running && revive.roll.notes.first?.atRest == true, "Piano Tiles: lost last heart must hold key")
        revive.running = true
        revive.tap(1)
        check(revive.move == 1 && revive.pitches == [2], "Piano Tiles: held note not playable after revive")

        let muted = Piano()
        muted.voiceOver = true
        muted.audio.selection?.volume = 0
        muted.wait(3); muted.tap(0)
        check(muted.move == 1 && muted.pitches.isEmpty, "Piano Tiles: muted profile played a note")
        muted.audio.selection?.volume = 0.8
        muted.audio.suppressesGameAudio = true
        muted.wait(30); muted.tap(0)
        check(muted.move == 2 && muted.pitches.isEmpty, "Piano Tiles: note over listening")
        muted.audio.suppressesGameAudio = false
        muted.wait(30); muted.tap(2)
        check(muted.pitches == [4] && muted.audio.gameplayAudioEnd == 550, "Piano Tiles: note tail")
        for key in PianoSound.notes.indices {
            let wave = PianoSound.wave(key)
            let samples = wave.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
            let peak = samples.map { abs(Int($0)) }.max() ?? 0
            let thud = key == PianoSound.thud
            check(samples.count == (thud ? 4320 : 13200) && samples.first == 0 && abs(Int(samples.last ?? 0)) < 25,
                  "Piano Tiles: waveform length and envelope for \(key)")
            check(abs(peak - (thud ? 3277 : 13107)) <= 1, "Piano Tiles: peak level for \(key)")
        }

        for size in [CGSize(width: 320, height: 480), CGSize(width: 390, height: 743), CGSize(width: 820, height: 1130)] {
            for level in 1...3 {
                for (stage, song) in NativeArcadeDifficulty.songs(level: level).enumerated() {
                    let hand = Piano(level: level, stage: stage, size: size)
                    let pitches = song.notes
                    for _ in 0..<3600 {
                        hand.wait(1)
                        guard hand.move < pitches.count else { break }
                        let lane = [0, 0, 1, 1, 2, 3, 3][pitches[hand.move]]
                        if let first = hand.roll.notes.first, hand.layout.rect(first).maxY >= hand.layout.keysY {
                            hand.tap(lane)
                        }
                    }
                    check(hand.move == pitches.count && hand.pitches == pitches && hand.errors == 0 && hand.roll.longest == pitches.count,
                          "Piano Tiles: \(song.title) at \(size.width)pt")
                    hand.wait(120); hand.tap(1)
                    check(hand.move == pitches.count && hand.roll.notes.isEmpty, "Piano Tiles: note after \(song.title) ended")
                }
            }
        }
        print("Piano Tiles · 12 songs × 3 screen sizes, 8 waveforms, four lanes, timing, pause, revive, mute and repeat taps")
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
        for lane in 0..<3 {
            let first = Sprint()
            first.prepare()
            first.now = 60
            first.advance()
            check(!first.running && first.progress == 0 && first.lives.hearts == 3,
                  "Sound Sprint: hazards must wait for the first touch")
            first.tapLane(lane)
            check(first.running && first.lane == lane, "Sound Sprint: first lane tap starts the run")
            first.pause()
            first.scenePhase = .inactive
            first.tapLane(2)
            check(!first.running && first.lane == lane, "Sound Sprint: no restart while inactive")
        }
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
            let keys = Piano(stage: 1)
            keys.power = effect
            keys.wait(6); keys.tap(1)
            check(keys.move == (earned ? 1 : 0), "Star keys: only an earned power lights the next key early")
            let hold = Piano(stage: 1)
            hold.power = effect
            hold.wait(470)
            if earned {
                hold.tap(2)
                hold.power = .init(revision: 1)
                hold.wait(120)
                check(hold.move == 0 && hold.errors == 0 && hold.roll.notes.first?.star == true,
                      "Star keys: timeout or a wrong tap consumed the held key")
                hold.tap(1)
                check(hold.move == 1 && hold.pitches.last == 2, "Star keys: the held key must still need its tap")
            } else {
                check(hold.skipped >= 1, "Star keys: waiting state leaked into a regular note")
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
