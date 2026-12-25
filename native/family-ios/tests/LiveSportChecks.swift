import Foundation

@main struct LiveSportChecks {
    static func main() {
        let sizes = [CGSize(width: 320, height: 384), .init(width: 390, height: 650),
                     .init(width: 640, height: 860), .init(width: 402, height: 720)]
        for soccer in [false, true] {
            for size in sizes {
                let camera = SportCamera(size: size, soccer: soccer, live: true)
                let home = camera.project(0, camera.home.y, camera.home.z).point
                precondition(CGRect(origin: .zero, size: size).contains(home))
                precondition(camera.liveAim(from: home, delta: .zero) == nil)
                precondition(camera.liveAim(from: .zero, delta: .init(width: 0, height: -70)) == nil)
                for goal in [-1.0, 0.0, 1.0] {
                    let end = camera.aimPoint(goal)
                    let swipe = CGSize(width: end.x - home.x, height: end.y - home.y)
                    precondition(abs((camera.liveAim(from: home, delta: swipe) ?? 10) - goal) < 0.001)
                }
                for assisted in [false, true] {
                    var shot = LiveSportRun(soccer: soccer, level: 2)
                    let end = camera.aimPoint(soccer ? shot.match.openSide : shot.match.target)
                    let swipe = CGSize(width: end.x - home.x, height: end.y - home.y)
                    precondition(shot.guide(camera: camera, delta: .zero, assisted: assisted).isEmpty)
                    let guide = shot.guide(camera: camera, delta: swipe, assisted: assisted)
                    precondition(guide.count >= 6 && !shot.playing && shot.ready)
                    precondition(guide.allSatisfy { CGRect(origin: .zero, size: size).contains($0) })
                    let aim = camera.liveAim(from: home, delta: swipe)!
                    precondition(shot.shoot(aim: aim, from: camera.held(swipe),
                                            assisted: assisted, lift: camera.lift(swipe)))
                    if soccer {
                        guard let dive = shot.match.dive else { preconditionFailure("No goalkeeper") }
                        precondition(abs(dive.to - aim) < abs(dive.from - aim))
                    }
                    for _ in 0..<100 {
                        let b = shot.match.ball
                        let (point, scale) = camera.project(b.x, b.y, b.z)
                        precondition(point.y >= scale * (soccer ? 0.11 : 0.12))
                        if shot.step(1.0/60, speed: 1) == .scored { break }
                    }
                    precondition(shot.score == 1 && shot.hearts == 3)
                    let b = shot.match.impact
                    let impact = camera.project(b.x, b.y, b.z).point
                    precondition(hypot(impact.x - guide.last!.x, impact.y - guide.last!.y) < 6)
                }
            }

            let home = SportCamera(size: .zero, soccer: soccer).home
            for level in 1...3 {
                var run = LiveSportRun(soccer: soccer, level: level)
                let opening = run.match.target
                for _ in 0..<30 { _ = run.step(1.0/60, speed: 1) }
                precondition(!run.playing && run.score == 0 && run.hearts == 3)
                let waiting = level == 1
                if waiting { precondition(abs(run.match.target - opening) < 0.01) }
                else { precondition(abs(run.match.target - opening) > 0.01) }
                for goal in 1...17 {
                    let aim = soccer ? run.match.openSide : run.match.target
                    precondition(run.shoot(aim: aim, from: home, assisted: goal % 2 == 0))
                    precondition(!run.shoot(aim: aim, from: home, assisted: true))
                    precondition(run.playing && run.score == goal - 1)
                    let ball = run.match.ball
                    for _ in 0..<30 { precondition(run.step(1.0/60, speed: 0) == nil) }
                    precondition(run.match.ball == ball)
                    var scores = 0
                    let fps = [30, 45, 60, 120][goal % 4]
                    for frame in 0..<(fps * 5) {
                        if run.step(1 / Double(fps), speed: frame > fps / 2 ? 1.6 : 0.55) == .scored { scores += 1 }
                        if run.match.phase == .ready { break }
                    }
                    precondition(run.match.phase == .ready && scores == 1)
                    precondition(run.score == goal && run.hearts == 3)
                }
                var boosted = run, pace = ArcadePace()
                pace.advance(to: 0, active: true)
                pace.boost()
                pace.advance(to: 0.2, active: true)
                let normal = pace.speed / pace.multiplier
                for _ in 0..<33 { _ = boosted.step(1.0/60, speed: pace.speed) }
                for _ in 0..<18 { _ = run.step(1.0/60, speed: normal) }
                precondition(abs(boosted.match.target - run.match.target) < 0.05)
                for _ in 0..<90 { _ = run.step(1.0/60, speed: normal) }
                precondition(abs(boosted.match.target - run.match.target) > 0.01)
            }

            var silent = LiveSportRun(soccer: soccer, level: 1)
            var assisted = silent
            let near = silent.match.target + 0.60
            var faded = silent
            precondition(faded.shoot(aim: near, from: home, assisted: true, strength: 0.12))
            for _ in 0..<360 { _ = faded.step(1.0/60, speed: 1) }
            precondition(faded.score == 0 && faded.hearts == 2)
            for power in [false, true] {
                var trial = power ? assisted : silent
                precondition(trial.shoot(aim: near, from: home, assisted: power))
                for _ in 0..<360 { _ = trial.step(1.0/60, speed: 1) }
                if power { assisted = trial } else { silent = trial }
            }
            precondition(silent.score == 0 && silent.hearts == 2)
            precondition(assisted.score == 1 && assisted.hearts == 3)
            for remaining in [2, 1, 0] {
                let blocked = soccer ? assisted.match.target : 4
                precondition(assisted.shoot(aim: blocked, from: home, assisted: true))
                if soccer { precondition(assisted.match.dive?.direction == 0) }
                var misses = 0
                for _ in 0..<360 {
                    if assisted.step(1.0/60, speed: 1) == .missed { misses += 1 }
                }
                precondition(misses == 1 && assisted.hearts == remaining && assisted.score == 1)
            }
            precondition(!assisted.playing && !assisted.shoot(aim: 0, from: home, assisted: true))
        }
        print("Soccer and Hoops passed. 4 sizes, 3 levels, 16 guided swipes, 102 moving shots, pauses, assists, misses and game over.")
    }
}
