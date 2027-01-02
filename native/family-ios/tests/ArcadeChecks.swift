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
        third.wait(44); third.tap(0); third.wait(46); third.tap(2)
        check(third.move == 3 && third.pitches.last == 4, "Piano Tiles: lane 2 plays G in Twinkle Twinkle")
        third.wait(6); third.tap(2)
        check(third.errors == 0 && third.move == 3, "Piano Tiles: early correct key cost a heart")
        third.reduceMotion = true
        third.wait(20); third.tap(2)
        check(third.move == 4 && third.errors == 0, "Piano Tiles: accessible key refuses a correct tap")

        let late = Piano(level: 3, stage: 1)
        late.tap(late.roll.notes[0].lane)
        late.wait(20)
        check(late.roll.notes.count >= 2, "Piano Tiles: multiple notes in flight")
        late.scenePhase = .inactive
        let paused = late.roll.elapsed
        late.wait(180)
        check(paused == late.roll.elapsed && late.skipped == 0, "Piano Tiles: inactive board advanced")
        late.scenePhase = .active
        late.wait(58)
        check(late.skipped == 1 && late.errors == 1, "Piano Tiles: slip must cost a single heart")
        let lost = Piano(stage: 1)
        lost.outOnMiss = true
        lost.power = .init(speed: 0.75, revision: 1, live: true, slowing: true)
        lost.tap(1)
        lost.wait(360)
        let frozen = lost.roll.elapsed
        lost.tap(1); lost.wait(120)
        check(lost.move == 1 && !lost.running && lost.roll.elapsed == frozen && lost.errors == 1,
              "Piano Tiles: slowed or listening player must still lose once")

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
                    for _ in 0..<80 {
                        hand.wait(1)
                        if let next = hand.roll.notes.first, hand.layout.rect(next).maxY >= hand.layout.keysY {
                            hand.tap(next.lane)
                            break
                        }
                    }
                    let nextPitch = NativeArcadeDifficulty.songs(level: level)[(stage+1) % 4].notes[0]
                    check(hand.move == pitches.count + 1 && hand.pitches.last == nextPitch,
                          "Piano Tiles: missing continuation after \(song.title)")
                }
            }
        }
        print("Piano Tiles · 12 songs × 3 screen sizes, 8 waveforms, four lanes, timing, pause, loss, audio, medley and repeat taps")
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
            for lane in 0..<3 {
                let idle = Sprint()
                idle.prepare()
                idle.course = SprintCourse(seed: 4321, level: level)
                idle.now = 60
                idle.advance()
                check(!idle.course.started && idle.course.progress == 0,
                      "Sound Sprint: hazards must wait for the first touch")
                idle.scenePhase = .inactive
                idle.tapLane(lane)
                check(!idle.course.started, "Sound Sprint: inactive tap started the road")
                idle.scenePhase = .active
                idle.tapLane(lane)
                check(idle.course.running && idle.course.lane == lane, "Sound Sprint: first lane tap starts the run")
                idle.power = .init(speed: 0, live: true)
                idle.course.suspend()
                idle.now += 80; idle.advance()
                check(idle.course.progress == 0, "Sound Sprint: pause drift")
                idle.power = .init(speed: 0.7, live: true, slowing: true)
                var losses = 0
                idle.onLifeLost = { losses += 1 }
                var times = [Double]()
                for _ in 0..<3600 {
                    let before = idle.course.lives.hearts
                    idle.now += 1.0 / 60
                    idle.advance()
                    if idle.course.lives.hearts != before { times.append(idle.now) }
                }
                check(times.count == 3 && times[2] - times[1] >= 1.5 && times[1] - times[0] >= 1.5,
                      "Sound Sprint: hazards must take one heart each, with grace")
                check(losses == 1 && !idle.course.running && idle.course.lives.hearts == 0,
                      "Sound Sprint: idle lane \(lane) never lost or got multiple losses")
                let end = idle.course.progress
                idle.tapLane((lane + 1) % 3); idle.now += 4; idle.advance()
                check(idle.course.progress == end && idle.course.lane == lane, "Sound Sprint: stale input revived the runner")
                if level == 1 { print("Sprint idle lane", lane, "hits at active seconds", times.map { Int($0 - 140) }, "losses", losses) }
            }
            for fps in [30, 60, 120] {
                let race = Sprint()
                race.prepare()
                race.course = SprintCourse(seed: 4321, level: level)
                race.tapLane(1)
                var pace = ArcadePace()
                var invalid = false, boosted = 0
                for frame in 1...(fps * 180) {
                    race.now = Double(frame) / Double(fps)
                    pace.advance(to: race.now, active: true)
                    if frame == fps * 30 || frame == fps * 32 { pace.boost(); boosted += 1 }
                    race.power.speed = pace.speed
                    if let row = race.course.visibleRows.first {
                        if row.blocked(row.star) || race.course.visibleRows.count > 3 { invalid = true }
                        if row.star != race.course.lane { race.tapLane(row.star) }
                    }
                    race.advance()
                }
                check(!invalid && race.course.running && race.course.lives.hearts == 3 && boosted == 2, "Sprint: bad path \(level) \(fps)")
                check(race.course.stars == race.course.next && race.course.stars > 130 &&
                      race.course.stars == race.arcadeRound?.record?.currentCount,
                      "Sprint: lost or repeated contact at \(fps) fps, stars \(race.course.stars) of \(race.course.next)")
            }
        }
        print("Sound Sprint · idle losses in all lanes, three-minute runs across 3 speeds and 3 frame rates")
    }

    static func testFlying() {
        let ending = FlyingScene(game: .glide)
        ending.start(hearts: 1)
        ending.addGate()
        ending.gates[0].node.position.x = ending.balloon.position.x - 50.9
        ending.balloon.position.y = ending.floorY
        ending.verticalSpeed = -150
        ending.updateGlide(0.01, worldSeconds: 0.01)
        for frame in 0..<300 { ending.update(Double(frame) / 60) }
        check(ending.hearts == 0 && ending.progress == 0, "Flappy Glide: a loss must freeze scoring")
        let edge = FlyingScene(game: .rise)
        edge.start(hearts: 3)
        let touch = UITouch()
        touch.point = CGPoint(x: 36, y: 420)
        edge.touchesBegan([touch], with: nil)
        // A new block falls onto an already parked shield.
        edge.addBlock()
        edge.blocks[0].node.position = edge.shield.position
        touch.point.x -= 30
        edge.touchesMoved([touch], with: nil)
        check(edge.shield.position.x == 36 && edge.progress == 0, "Rise Up: dragging outward at the edge credited a stationary shield")
        edge.touchesEnded([touch], with: nil)
        edge.touchesBegan([touch], with: nil)
        check(edge.progress == 1, "Rise Up: a deliberate second tap should clear the block at the edge")
        edge.touchesEnded([touch], with: nil)
        let pair = FlyingScene(game: .rise)
        pair.record = NativeArcadeRoundRecord()
        pair.start(hearts: 3)
        pair.addBlock(); pair.addBlock()
        for i in 0...1 { pair.blocks[i].node.position = pair.shield.position }
        pair.touchesBegan([touch], with: nil)
        touch.point.x += 120
        pair.touchesMoved([touch], with: nil)
        touch.point.x -= 120
        pair.touchesMoved([touch], with: nil)
        check(pair.record?.currentCount == 2 && pair.progress == 2, "Rise Up: each of two blocks counts once")
        for size in [CGSize(width: 320, height: 568), CGSize(width: 390, height: 844), CGSize(width: 1024, height: 1366)] {
            flyAndClimb(size)
        }
        print("Flappy Glide and Rise Up · 36 flights and 36 climbs, frozen loss, shield edges and no double count")
    }

    static func flyAndClimb(_ size: CGSize) {
        for level in 1...3 {
            for speed in [ArcadePace.slowedFraction, 0.75, 1.0, 1.6, 2.7] {
                let flight = FlyingScene(game: .glide)
                flight.size = size
                flight.start(hearts: 3)
                flight.level = level; flight.power = .init(speed: speed, live: true)
                var wins = 0
                flight.onStop = { wins += 1 }
                // Compare at least the same distance as the original 0.75× run,
                // even when an iPad-sized board is held in slow motion throughout.
                let frames = Int(ceil(5000 * max(1, 0.75 / speed)))
                for frame in 0..<frames where flight.playing {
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
                // The top speed (nearly five minutes in) may cost hearts: a
                // run is meant to end. Saying the sound there brings it to
                // about 1.5×, which has to stay fair.
                check(flight.progress > 14 && (speed > 2 || wins == 0 && flight.hearts == 3), "Flappy Glide: \(size) \(level)-\(speed) hearts=\(flight.hearts), progress=\(flight.progress)")
                let climb = FlyingScene(game: .rise)
                climb.size = size
                climb.start(hearts: 3)
                climb.level = level; climb.power = .init(speed: speed, live: true)
                var cleared = 0
                climb.onStop = { cleared += 1 }
                for frame in 0..<frames where climb.playing {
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
                check(climb.progress > 12 && cleared == 0 && climb.hearts == 3, "Rise Up: \(size) \(level)-\(speed)")
            }
        }
    }

    static func testRunClock() {
        var pace = ArcadePace()
        for frame in 0...3600 { pace.advance(to: Double(frame)/60, active: true) }
        let baseline = pace.speed
        // A minute is seven steps of eight seconds: 1.08 + 0.12 * 7.
        check(abs(baseline - 0.90 * 1.92) < 0.001, "Ramp disappeared")
        pace.boost()
        pace.advance(to: 60.2, active: true)
        check(abs(pace.speed / baseline - 0.55) < 0.01, "Spoken rep must slow the moving world")
        let helped = NativeArcadePowerEffect(speed: pace.speed, revision: 1, live: true, slowing: true)
        var lives = NativeArcadeLives()
        for t in [0.0, 1.6, 3.2] {
            check(lives.miss(at:t, protected:helped.protectsHearts), "A slowdown must not give invincibility")
            check(!lives.miss(at:t+0.1, protected:false), "Double collision drained a second heart")
        }
        check(lives.hearts == 0 && !helped.earnedBoost, "No new-life or auto-play power")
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
            check(keys.move == 1, "Piano: first note takes exactly one tap")
            keys.wait(150)
            check(keys.skipped > 0 && keys.roll.notes.first?.atRest == false,
                  "Piano: slow motion must not park a flying note")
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
            race.power = effect; race.prepare(); race.tapLane(0)
            for _ in 1...120 {
                race.now += 1.0 / 60 / effect.speed
                race.advance()
            }
            check(race.course.stars == 0 && race.course.next == 1 && race.arcadeRound?.record?.currentCount == 0,
                  "Sound Sprint: slowdown must never grab another lane's star")

            let glide = FlyingScene(game: .glide)
            glide.start(hearts: 3)
            glide.addGate()
            let normal = glide.gates[0].lower.maxY
            glide.power = effect
            for _ in 0..<20 { glide.updateGlide(0.01, worldSeconds: 0.01) }
            check(glide.gates[0].lower.maxY == normal, "Glide: slowdown must not move gap geometry")
            glide.gates[0].node.position.x = glide.balloon.position.x
            glide.balloon.position.y = normal + 35
            glide.updateGlide(0.01, worldSeconds: 0.01)
            check(glide.gates[0].hit && glide.hearts == 2, "Glide: collision while slow or listening must cost one heart")
            glide.power = .init(revision: 1, live: true)
            for _ in 0..<25 { glide.updateGlide(0.01, worldSeconds: 0.01) }
            check(glide.hearts == 2, "Glide: one beam hit twice")

            let rise = FlyingScene(game: .rise)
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
            check(rise.progress == 0, "Rise Up: slowdown changed shield contact geometry")
        }
        let paused = Stacker()
        paused.power = boost; paused.scenePhase = .inactive
        paused.drop()
        check(paused.placed == 0, "Magnet blocks: a suspended touch cannot place a brick")

        let runner = Sprint()
        runner.prepare(); runner.tapLane(1)
        for i in 1...90 { runner.now = Double(i) / 60; runner.advance() }
        runner.course.suspend(); runner.now += 30; runner.advance()
        check(runner.course.stars == 0, "Sprint star counted in pause")
        for _ in 1...20 { runner.now += 1.0 / 60; runner.advance() }
        check(runner.course.stars == 1, "Sprint star vanished after resume")
        check(runner.cues.played == [.star(0)], "Sprint: a caught star makes one sound, got \(runner.cues.played)")
        runner.tapLane(1)
        check(runner.cues.played.count == 1, "Sprint: tapping the lane we are in must be silent")
        runner.tapLane(2)
        check(runner.course.lane == 2 && runner.cues.played.count == 1, "Sprint: changing lanes is silent, so the mic keeps hearing the child")
        let compact = FlyingScene(game: .glide)
        compact.size = CGSize(width: 320, height: 480)
        compact.reduceMotion = true
        compact.start(hearts: 3); compact.addGate()
        let before = compact.gates[0].node.position.x
        compact.power = .init(speed: 0.75, live: true)
        compact.update(0)
        for i in 1...15 { compact.update(Double(i) / 60) }
        let slow = compact.gates[0].node.position.x
        compact.power = .init(speed: 1.5, live: true)
        for i in 16...30 { compact.update(Double(i) / 60) }
        let fast = compact.gates[0].node.position.x
        check(abs((slow - fast) - 2 * (before - slow)) < 0.001, "Glide: world speed and distance drift")
        print("Voice powers · actual travel, audio, contacts, pause and expiry")
    }

    static func main() {
        testPiano(); testStacker(); testSprint(); testFlying(); testRunClock()
        testVoicePowers()
        print("\(assertions) checks, \(failures) failures")
        if failures != 0 { exit(1) }
    }
}
