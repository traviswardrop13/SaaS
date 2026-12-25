// From native/family-ios, compile this file with the production Sources files
// NativeArcadeMotionClock, NativeArcadeDifficulty, LiveStackRun and LiveTrainRun.
import Foundation

@main struct LiveStackTrainChecks {
    static let frame = 1.0 / 60

    static func main() {
        stackTimingAndHelp()
        stackTower()
        trainStops()
        trainOvershoot()
        trainWithoutHelp()
        accessibleTurns()
        print("Block Stacker and Choo-Choo Train checks passed.")
    }

    static func stackTimingAndHelp() {
        var run = LiveStackRun()
        for _ in 0..<300 { run.tick(frame, speed: 1, level: 1) }
        precondition(!run.started && run.best == 0 && run.lives.hearts == 3)

        run = LiveStackRun()
        var slow = run, faster = run
        for _ in 0..<44 {
            run.tick(frame, speed: 1, level: 1)
            slow.tick(frame, speed: 0.55, level: 1)
            faster.tick(frame, speed: 1, level: 3)
        }
        precondition(slow.x < run.x && run.x < faster.x)
        let before = run.x
        run.tick(frame, speed: 0, level: 1)
        precondition(run.x == before && !run.canLand(help: 0) && run.canLand(help: 1))
        var assisted = run
        precondition(assisted.drop(level: 1, help: 1) == true)
        precondition(run.drop(level: 1, help: 0) == false)
        precondition(run.lives.hearts == 2 && run.started)
        precondition(run.drop(level: 1, help: 0) == nil)
        for _ in 0..<30 { run.tick(frame, speed: 1, level: 1) }
        precondition(run.drop(level: 1, help: 0) == false)
        precondition(run.lives.hearts == 2) // shared heart grace
        precondition(slow.drop(level: 1, help: 1) == true)
        precondition(slow.top.width == LiveStackRun.fullWidth && slow.top.x == 0.5)
    }

    static func stackTower() {
        for level in 1...3 {
            var run = LiveStackRun()
            precondition(run.goal(level: level) == 4 + level)
            for row in 1...120 {
                for _ in 0..<360 {
                    if run.ready && run.canLand(help: 0) { break }
                    run.tick(frame, speed: 1.6, level: level)
                }
                let golden = run.isGold(level: level)
                precondition(run.drop(level: level, help: 0) == true)
                if golden { precondition(run.top.x == 0.5 && run.top.width == LiveStackRun.fullWidth) }
                precondition(run.top.width >= 0.21 && run.rows.count <= 10)
                precondition(run.best == row && run.streak == row)
            }
            for remaining in (0...2).reversed() {
                for _ in 0..<300 {
                    run.tick(frame, speed: 1, level: level)
                    if run.age >= 1.6 && !run.canLand(help: 0) { break }
                }
                precondition(run.drop(level: level, help: 0) == false)
                precondition(run.lives.hearts == remaining && run.best == 120 && run.streak == 0)
            }
            for _ in 0..<200 { run.tick(frame, speed: 1, level: level) }
            precondition(run.drop(level: level, help: 1) == nil)
        }
    }

    static func trainStops() {
        var run = LiveTrainRun()
        for _ in 0..<400 { _ = run.tick(frame, speed: 1, help: 1) }
        precondition(!run.started && run.progress == 0 && run.stops == 0)
        run.drive()
        for _ in 0..<18 { _ = run.tick(frame, speed: 1, help: 0) }
        let before = run.progress
        precondition(!run.brake(help: 0) && run.progress == before && run.lives.hearts == 3)
        run.drive()
        var slow = run
        for _ in 0..<15 {
            _ = run.tick(frame, speed: 1, help: 0)
            _ = slow.tick(frame, speed: 0.55, help: 1)
        }
        precondition(run.progress > slow.progress)
        run.cancelDrive()
        let pausedAt = run.progress
        for _ in 0..<200 { _ = run.tick(frame, speed: 1, help: 1) }
        precondition(run.progress == pausedAt && run.stops == 0)
        for i in 1...32 {
            run.drive()
            for _ in 0..<360 {
                if run.inStation(help: 1) { break }
                _ = run.tick(frame, speed: 1, help: 0)
            }
            precondition(!run.inStation(help: 0))
            precondition(run.brake(help: 1) && run.stops == i - 1)
            precondition(!run.board(distance: 240, trainWidth: 320, help: 0))
            let fringe = run.doorRadius(trainWidth: 320, help: 0) + 8
            precondition(run.board(distance: fringe, trainWidth: 320, help: 1))
            precondition(!run.board(distance: 0, trainWidth: 320, help: 1))
            precondition(run.stops == i)
            for _ in 0..<54 { _ = run.tick(frame, speed: 1, help: 0) }
        }
        precondition(run.lives.hearts == 3)
    }

    static func trainOvershoot() {
        var run = LiveTrainRun()
        run.drive()
        for _ in 0..<360 {
            if run.inStation(help: 1) { break }
            _ = run.tick(frame, speed: 1, help: 1)
        }
        // The window the child entered cannot shrink out from under them.
        _ = run.tick(frame, speed: 1, help: 0)
        var latched = run
        precondition(latched.brake(help: 0))
        for remaining in (0...2).reversed() {
            var misses = 0
            for _ in 0..<600 {
                run.drive() // repeated changes from one held touch
                if run.tick(frame, speed: 1.6, help: 0) { misses += 1 }
            }
            precondition(misses == 1 && run.lives.hearts == remaining && run.stops == 0)
            precondition(!run.brake(help: 0))
        }
        run.drive()
        precondition(run.state != .driving)
    }

    static func trainWithoutHelp() {
        var train = LiveTrainRun()
        for i in 1...14 {
            train.drive()
            let before = train.progress
            _ = train.tick(frame, speed: 0, help: 0)
            precondition(train.progress == before)
            for _ in 0..<180 {
                if train.inStation(help: 0) { break }
                _ = train.tick(frame, speed: 1.6, help: 0)
            }
            precondition(train.brake(help: 0))
            for _ in 0..<600 { _ = train.tick(frame, speed: 1.6, help: 0) }
            precondition(train.state == .boarding && train.stops == i - 1)
            precondition(train.board(distance: 24, trainWidth: 320, help: 0))
            precondition(train.stops == i && train.lives.hearts == 3)
            for _ in 0..<40 { _ = train.tick(frame, speed: 0, help: 0) }
            precondition(train.state == .departing)
            for _ in 0..<40 { _ = train.tick(frame, speed: 0.55, help: 1) }
            precondition(train.state == .waiting)
        }
    }

    static func accessibleTurns() {
        var train = LiveTrainRun()
        train.accessibleStop()
        train.accessibleStop()
        precondition(train.state == .boarding && train.stops == 0 && train.started)
        precondition(train.board(distance: 0, trainWidth: 375, help: 0))
        precondition(train.stops == 1)

        var stack = LiveStackRun()
        for _ in 0..<44 { stack.tick(frame, speed: 1, level: 1) }
        precondition(!stack.canLand(help: 0))
        precondition(stack.drop(level: 1, help: 0, aligned: true) == true)
        precondition(stack.top.x == 0.5 && stack.releasedAt == stack.top.x)
        precondition(stack.best == 1 && stack.lives.hearts == 3)
    }
}
