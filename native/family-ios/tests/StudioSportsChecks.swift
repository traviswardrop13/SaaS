import Foundation

@main struct StudioSportsChecks {
    typealias Kind = StudioSportCourse.Kind
    typealias Game = StudioSportsMatch

    static func make(_ kind: Kind, seed: Int = 463, goal: Int = 5, variant: Int = 0,
                     obstacle: String = "wind", difficulty: String = "regular",
                     simple: Bool = false) -> Game {
        Game(StudioSportCourse(kind: kind, seed: seed, goal: goal, variant: variant,
            obstacle: obstacle, difficulty: difficulty, simple: simple))
    }

    static func run(_ game: inout Game, _ seconds: Double = 4) {
        for _ in 0..<Int(seconds * 60) {
            game.advance(1.0 / 60)
            if !game.animating { break }
        }
    }

    static func status(_ game: Game) -> String {
        switch game.course.kind {
        case .putt: return "\(game.golf.ball) \(game.golf.aim) \(game.golf.velocity)"
        case .bowling: return "\(game.pins.ball) \(game.pins.pins)"
        case .volley: return "\(game.volley.ball) \(game.volley.paddleX) \(game.volley.phase)"
        case .skate: return "\(game.skate.state) \(game.skate.travel) \(game.skate.lift)"
        case .hoops: return "\(game.hoops.ball) \(game.hoops.velocity) \(game.hoops.meter)"
        }
    }

    static func verifyPause(_ game: inout Game) {
        let before = status(game)
        let score = game.score
        game.togglePause()
        precondition(game.paused && !game.animating && !game.canAct)
        game.advance(500)
        game.play(lane: 0)
        game.point(at: SportPoint(80, 58))
        game.useGuide()
        game.hook()
        precondition(game.score == score && before == status(game))
        game.togglePause()
    }

    static func verifyStill(_ kind: Kind) {
        var game = make(kind)
        run(&game, 9)
        precondition(game.score == 0 && !game.finished)
        game.point(at: SportPoint(.nan, .infinity))
        game.advance(.infinity)
        game.advance(-1)
        if kind == .putt { game.useGuide() }
        game.play(lane: game.volley.destination)
        run(&game, 0.13)
        verifyPause(&game)
        run(&game)
        // A single press cannot keep scoring in the background. A single
        // bowling strike can legitimately knock down several pins.
        if kind != .bowling { precondition(game.score <= 1) }
        let score = game.score
        run(&game)
        precondition(game.score == score)
    }

    static func verifyPath(_ original: Game, reduce: Bool, accessible: Bool) {
        var game = original
        let config = game.course
        game.configure(reduceMotion: reduce, accessible: accessible)
        var attempts = 0
        while !game.finished && attempts < 48 {
            let previous = game.score
            switch config.kind {
            case .putt:
                // Recheck every hole. Easy courses used to add a bumper after hole one.
                if config.easy || config.obstacle == "none" {
                    precondition(game.golf.bumpers.isEmpty, "Unexpected golf bumper on hole \(previous + 1) of \(config)")
                }
                game.useGuide()
                precondition(game.golf.ready)
                let estimate = game.golf.guide().last!
                game.play()
                run(&game)
                if previous == game.score {
                    precondition((estimate - game.golf.ball).length < 0.001)
                }
            case .bowling:
                if attempts % 2 == 0 { game.hook() }
                game.useGuide()
                precondition(game.pins.standing.contains(game.pins.aim))
                game.play()
                run(&game)
                precondition(game.score > previous, "No contact \(config), \(game.pins)")
            case .volley:
                game.point(at: game.volley.marker)
                run(&game)
            case .skate:
                game.useGuide()
                game.play()
                run(&game)
                precondition(game.skate.state == .linedUp)
                game.play()
                run(&game)
            case .hoops:
                game.useGuide()
                precondition((game.hoops.guide().last! - game.hoops.rim).length < 0.001)
                game.play()
                run(&game)
            }
            precondition(game.score >= previous && game.score <= config.goal)
            if config.kind != .putt { precondition(game.score > previous, "\(config), \(game)") }
            attempts += 1
        }
        precondition(game.finished && !game.animating && !game.canAct,
            "Can't complete \(config) \(status(game))")
        let before = status(game)
        game.play(lane: 0)
        game.point(at: .zero)
        game.togglePause()
        run(&game)
        precondition(!game.paused && game.score == config.goal && before == status(game))
    }

    static func verifyGolf() {
        var game = make(.putt, obstacle: "rocks")
        game.play()
        run(&game)
        precondition(game.score == 0 && game.golf.rebounds > 0)
        game.point(at: SportPoint(game.golf.ball.x, 0))
        game.play()
        run(&game)
        precondition(game.golf.rebounds > 0 && game.golf.ball.y >= 30)
        verifyPath(game, reduce: false, accessible: true)
        for variant in 0...2 {
            verifyPath(make(.putt, variant: variant, obstacle: "none"), reduce: false, accessible: false)
            verifyPath(make(.putt, variant: variant, obstacle: "rocks", difficulty: "easy"), reduce: true, accessible: false)
        }
        let simple = make(.putt, difficulty: "tricky", simple: true)
        precondition(simple.course.easy && !simple.course.tricky && simple.golf.bumpers.isEmpty)
        verifyPath(simple, reduce: false, accessible: true)
    }

    static func verifyBowling() {
        var game = make(.bowling, variant: 2, obstacle: "none")
        game.point(at: SportPoint(0, 172))
        game.play()
        run(&game)
        precondition(game.score == 0 && game.pins.pocket)
        game.point(at: game.pins.standing[1])
        precondition(game.pins.aim == game.pins.standing[1])
        let shot = game.pins.guide()
        game.hook()
        precondition(shot != game.pins.guide())
        verifyPath(game, reduce: false, accessible: false)
        var strike = make(.bowling, goal: 5, obstacle: "none")
        strike.play()
        run(&strike)
        precondition(strike.score > 1 && strike.pins.pins.contains { $0.down && abs($0.angle) > 0 })
    }

    static func verifyVolley() {
        var game = make(.volley)
        let wrong = game.volley.lane
        game.play(lane: wrong)
        run(&game)
        precondition(game.score == 0 && game.volley.misses == 1 && game.volley.waiting)
        game.play(lane: wrong)
        run(&game, 0.64)
        game.play(lane: game.volley.destination)
        run(&game)
        precondition(game.score == 1 && game.volley.waiting)
        var rally = make(.volley, difficulty: "tricky")
        for _ in 0..<rally.course.goal {
            rally.play(lane: rally.volley.destination)
            run(&rally, 1.25)
            if !rally.finished { run(&rally, 0.5) }
        }
        precondition(rally.finished && rally.volley.misses == 0)
        // Do not drop a tap on the next target while the ball is rising.
        var queued = make(.volley, goal: 2, simple: true)
        queued.play(lane: queued.volley.destination)
        run(&queued, 1.53)
        precondition(queued.volley.returning)
        queued.play(lane: queued.volley.destination)
        run(&queued)
        precondition(queued.finished && queued.volley.misses == 0)
    }

    static func verifySkate() {
        var game = make(.skate)
        game.play()
        run(&game)
        precondition(game.skate.state == .retry && game.skate.misses == 1 && game.score == 0)
        game.play()
        game.play()
        precondition(game.skate.buffered)
        while !game.skate.airborne && game.animating { game.advance(1.0 / 60) }
        game.play()
        precondition(game.skate.spinning)
        run(&game)
        precondition(game.score == 1)
        verifyPath(game, reduce: true, accessible: false)
    }

    static func verifyHoops() {
        var game = make(.hoops, obstacle: "none")
        game.point(at: SportPoint(0, 210))
        precondition(game.hoops.manual && game.hoops.meter == 0)
        game.play()
        run(&game)
        precondition(game.score == 0 && game.hoops.short == true && game.hoops.inside)
        game.point(at: SportPoint(360, 218))
        game.play()
        run(&game)
        precondition(game.hoops.bounces > 0)
        verifyPath(game, reduce: false, accessible: true)

        var timed = make(.hoops)
        for _ in 0..<180 {
            if timed.hoops.inside { break }
            timed.advance(1.0 / 60)
        }
        precondition(timed.hoops.inside && !timed.hoops.lockedOn)
        timed.play()
        run(&timed)
        precondition(timed.score == 1)
    }

    static func verifyEdges(_ game: Game) {
        let course = game.course
        switch course.kind {
        case .putt:
            // From arbitrary settled lies, including shots against a rail,
            // the hint must find a real route without resetting the hole.
            var visitor = game
            visitor.configure(reduceMotion: true, accessible: false)
            for n in 0..<4 where !visitor.finished {
                let p = SportPoint(course.sample(n, 7) * 360, course.sample(n, 8) * 240)
                visitor.point(at: p)
                visitor.play()
            }
            let before = visitor.score
            for _ in 0..<10 where !visitor.finished && visitor.score == before {
                visitor.useGuide()
                visitor.play()
            }
            precondition(visitor.finished || visitor.score > before, "Unreachable cup, seed \(course.seed)")
        case .bowling:
            for point in game.pins.standing {
                var lane = game.pins
                lane.point(at: point)
                for _ in 0..<(course.seed % 3) { lane.hook() }
                lane.roll()
                for _ in 0..<160 where lane.rolling { lane.tick(1.0 / 120) }
                precondition(lane.score > 0, "Marked pin unreachable, seed \(course.seed)")
            }
        case .volley:
            var rally = game.volley
            for index in 0..<rally.count {
                precondition(rally.lane(at: SportPoint(rally.x(index), 200)) == index)
            }
            rally.move(to: rally.destination)
            for _ in 0..<360 where rally.moving { rally.tick(1.0 / 120, waitForPlayer: true) }
            precondition(rally.waiting && rally.score == 1)
        case .skate:
            // Both ends of the yellow launch strip need to be playable.
            for edge in [-0.92, 0.92] {
                var park = game.skate
                park.ride()
                for _ in 0..<350 {
                    if !park.moving || park.jumpX - SportSkate.heroX <= edge * park.window { break }
                    park.tick(1.0 / 120, waitForPlayer: false)
                }
                park.ride()
                for _ in 0..<420 where park.moving { park.tick(1.0 / 120, waitForPlayer: false) }
                precondition(park.score == 1, "Unreachable jump, seed \(course.seed)")
            }
        case .hoops:
            // Green means go. Even a shallow release must clear the front rim.
            for edge in [-0.9999, 0.9999] {
                var court = game.hoops
                court.setPower(court.center + edge * court.zone)
                precondition(court.inside)
                court.shoot()
                for _ in 0..<360 where court.shooting { court.tick(1.0 / 120, waitForPlayer: false) }
                precondition(court.score == 1, "Green miss, seed \(course.seed)")
            }
        }
    }

    static func verifyClock(_ kind: Kind) {
        var normal = make(kind)
        if kind == .putt { normal.useGuide() }
        normal.play(lane: normal.volley.destination)
        var fast = normal
        for _ in 0..<18 { normal.advance(1.0 / 30) }
        for _ in 0..<72 { fast.advance(1.0 / 120) }
        precondition(status(normal) == status(fast))
        normal.configure(reduceMotion: true, accessible: true)
        precondition(!normal.animating && !normal.moving)
        let before = status(normal)
        normal.advance(2000)
        precondition(before == status(normal))
    }

    static func main() {
        for kind in Kind.allCases { verifyStill(kind); verifyClock(kind) }
        verifyGolf()
        verifyBowling()
        verifyVolley()
        verifySkate()
        verifyHoops()
        let limits = CommandLine.arguments.contains("--stress") ? 1200 : 60
        var count = 0
        for i in 0..<limits {
            let obstacle = ["none", "wind", "current", "rocks", "fog"][i % 5]
            let difficulty = ["regular", "tricky", "easy"][(i / 5) % 3]
            for kind in Kind.allCases {
                let game = make(kind, seed: (i * 13139) % 999999 + 1, goal: 2 + i % 4,
                                variant: i % 3, obstacle: obstacle, difficulty: difficulty, simple: i % 11 == 0)
                verifyEdges(game)
                verifyPath(game, reduce: i % 2 == 0, accessible: i % 7 == 0)
                count += 1
            }
        }
        print("Sports passed \(count) courses plus pauses, failed shots, gestures and retries.")
    }
}
