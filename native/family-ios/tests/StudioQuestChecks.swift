import Foundation

// Test the production game states, independently of UI timers and speech.
@main struct StudioQuestChecks {
    static func main() {
        verifySettings()
        var count = 0
        for difficulty in ["easy", "regular", "tricky"] {
            for obstacle in ["none", "wind", "fog", "rocks", "current"] {
                for variant in 0...2 {
                    for goal in 2...5 {
                        for seed in [1, 24, 370, 826, 1_223, 9_743, 15_010, 315_361, 754_023, 999_999] {
                            let scene = StudioScene(motif:"fish", weather:"stars", pose:"cheer", layout:seed % 4, key:seed)
                            let level = StudioLevel(engine:"sail", goal:goal, variant:variant, seed:seed, obstacle:obstacle, reward:"star", scene:scene)
                            for simple in [true, false] {
                                let rules = QuestRules(level, simple:simple, difficulty:difficulty)
                                precondition(rules.count == (simple ? 2 : difficulty == "easy" ? min(3, goal) : goal))
                                crane(rules)
                                dig(rules)
                                circuits(rules)
                                band(rules)
                                sail(rules)
                                count += 1
                            }
                        }
                    }
                }
            }
        }
        synth()
        print("Quest passed \(count * 5) generated games and all instrument checks.")
    }

    static func verifySettings() {
        var discrepancies = Set<String>()
        let scene = StudioScene(motif:"boat", weather:"clear", pose:"rest", layout:1, key:19)
        for variant in 0...2 {
            for difficulty in ["easy","regular","tricky"] {
                for choice in StudioRules.obstacles {
                    for simple in [true,false] {
                        for goal in 2...5 {
                            let level = StudioLevel(engine:"sail", goal:goal, variant:variant, seed:1,
                                                    obstacle:choice, reward:"star", scene:scene)
                            let rules = QuestRules(level,simple:simple,difficulty:difficulty)
                            let obstacle = simple || difficulty == "easy" ? "none" : choice
                            let expected = simple ? 2 : difficulty == "easy" ? min(3, goal) : goal
                            if rules.count != expected { discrepancies.insert("Easy goal cap") }
                            if QuestDig(rules).hasStones != (obstacle == "rocks") { discrepancies.insert("Unexpected dig rocks") }
                            if (QuestCrane(rules).wind != 0) != (obstacle == "wind") { discrepancies.insert("Unexpected crane wind") }
                            let sail = QuestSail(rules)
                            if sail.legs.contains(where:{ ($0.rock != nil) != (obstacle == "rocks") }) {
                                discrepancies.insert("Sailing reef override")
                            }
                            if sail.legs.contains(where:{ ($0.current != 0) != ["current","wind"].contains(obstacle) }) {
                                discrepancies.insert("Sailing current override")
                            }
                        }
                    }
                }
            }
        }
        if !discrepancies.isEmpty {
            print("Quest settings failed",discrepancies.sorted())
            exit(EXIT_FAILURE)
        }
    }

    static func crane(_ rules: QuestRules) {
        var game = QuestCrane(rules)
        precondition(game.pieces == QuestCrane(rules).pieces && !game.solved)
        precondition(Set(game.pieces.map(\.id)).count == game.pieces.count)
        precondition(game.pieces.allSatisfy { $0.x >= $0.width/2 && $0.x <= 360-$0.width/2 && $0.y <= 240-$0.height/2 })
        for index in 0..<rules.count {
            let piece = game.held!
            var touch = game
            touch.dragTrolley(180)
            precondition(touch.trolley == 180 && touch.hook == 180+touch.wind)
            touch.aim(piece.x)
            precondition(touch.aligned && touch.drop())
            precondition(!game.aligned && game.progress == index)
            game.aim(.nan)
            game.aim(.infinity)
            precondition(game.hook.isFinite && !game.drop() && game.held == piece)
            for _ in 0..<40 where !game.aligned {
                game.nudge(game.hook < piece.x ? 1 : -1)
            }
            precondition(game.aligned && game.drop() && game.progress == index+1)
        }
        precondition(game.solved && !game.drop() && game.held == nil)
    }

    static func dig(_ rules: QuestRules) {
        var game = QuestDig(rules)
        precondition(game.spots == QuestDig(rules).spots && !game.solved)
        game.brush(from:.zero, to:.zero)
        precondition(game.progress == 0)
        // Actual brushing as well as the one-patch motor alternative.
        var strokes = game
        for spot in strokes.spots where spot.stone { strokes.crack(at:spot.center) }
        precondition(!strokes.hasStones)
        var slow = strokes
        for y in stride(from:20,through:220,by:20) {
            let line = Double(y)
            strokes.brush(from:CGPoint(x:0,y:line),to:CGPoint(x:360,y:line))
            for x in stride(from:0,through:300,by:60) {
                slow.brush(from:CGPoint(x:Double(x),y:line),to:CGPoint(x:Double(x+60),y:line))
            }
        }
        precondition(strokes.solved && slow.solved)
        for i in game.spots.indices {
            let point = game.spots[i].center
            if game.spots[i].stone {
                game.brush(from:point, to:point)
                precondition(game.spots[i].dust.isEmpty == false)
                game.crack(at:point)
                precondition(!game.spots[i].stone)
            }
            game.brush(from:CGPoint(x:point.x-45,y:point.y), to:CGPoint(x:point.x+45,y:point.y))
            precondition(!game.spots[i].cleaned.isEmpty)
            game.assist(i)
            precondition(game.spots[i].dust.isEmpty)
        }
        precondition(game.solved && game.progress == rules.count)
        let end = game.spots
        game.assist(0)
        precondition(end == game.spots)
    }

    static func circuits(_ rules: QuestRules) {
        var game = QuestCircuit(rules)
        precondition(game.tiles == QuestCircuit(rules).tiles && !game.solved)
        precondition(game.tiles.filter(\.turnable).count == rules.count)
        precondition(game.progress == 0)
        precondition(Set(game.path).count == game.path.count)
        precondition(game.path.first == game.inlet && game.path.last == game.outlet)
        precondition(game.tiles.allSatisfy { $0.answer == 0 || $0.answer.nonzeroBitCount == 2 })
        game.turn(-1)
        game.turn(game.tiles.count)
        for i in game.tiles.indices where !game.tiles[i].turnable {
            let before = game.tiles
            game.turn(i)
            precondition(game.tiles == before)
        }
        for _ in 0..<(rules.count * 3) where !game.solved {
            guard let i = game.hint else { preconditionFailure("missing hint") }
            game.turn(i)
        }
        precondition(game.solved && game.progress == rules.count && game.lit.contains(game.outlet))
        precondition(game.hint == nil && game.lit == Set(game.path))
        let final = game.tiles
        game.turn(0)
        precondition(game.tiles == final)
    }

    static func band(_ rules: QuestRules) {
        var game = QuestBand(rules)
        precondition(game.phrase == QuestBand(rules).phrase && !game.solved)
        precondition(game.phrase.count == rules.count && Set(game.phrase).count > 1)
        game.play(-1,at:0)
        game.play(game.keys,at:0)
        game.play(game.phrase[0],at:.nan)
        precondition(game.progress == 0 && !game.missed)
        precondition(game.arrangement(slow:false,encore:true) == game.score)
        for (i,note) in game.phrase.enumerated() {
            game.play((note + 1) % game.keys, at:Double(i))
            precondition(game.progress == i && game.missed)
            game.play(note, at:Double(i) + 0.12)
            precondition(game.progress == i+1 && !game.missed)
        }
        precondition(game.solved && game.recording.isEmpty)
        for i in 0..<28 {
            game.instrument = i%3
            game.play(i%game.keys, at:Double(i))
        }
        precondition(game.recording.count == QuestBand.capacity && game.recording.last?.instrument == 0)
        game.undo()
        precondition(game.recording.count == QuestBand.capacity-1)
        let repeated = game.arrangement(slow:true,encore:true)
        precondition(repeated.count == 2*game.recording.count)
        precondition(repeated.prefix(game.recording.count).elementsEqual(repeated.suffix(game.recording.count)))
        precondition(repeated[0].duration > game.recording[0].duration)
        game.clear()
        game.undo()
        precondition(game.solved && game.recording.isEmpty)
    }

    static func sail(_ rules: QuestRules) {
        var game = QuestSail(rules)
        precondition(game.legs == QuestSail(rules).legs && !game.solved)
        for index in 0..<rules.count {
            precondition(game.progress == index && !game.solved)
            game.steer(.nan)
            game.steer(.infinity)
            game.steer(game.leg.end > 120 ? 0 : 240)
            let bad = game.route
            precondition(!bad.arrived && !game.land(bad))
            precondition(game.progress == index)
            var manual = game
            for _ in 0..<17 where abs(manual.route.drift-manual.leg.end) > manual.leg.tolerance {
                manual.steer(manual.rudder + (manual.route.drift > manual.leg.end ? -14 : 14))
            }
            if manual.route.hitRock { manual.setTrim(-1) }
            if manual.route.hitRock { manual.setTrim(1) }
            precondition(manual.route.arrived)
            game.hint()
            let good = game.route
            game.steer(game.rudder > 120 ? 30 : 214)
            precondition(!game.land(good))
            game.hint()
            precondition(good.arrived && !good.hitRock)
            for tick in 0...60 {
                let p = good.point(Double(tick)/60)
                precondition((0...360).contains(p.x) && (0...240).contains(p.y))
            }
            precondition(game.land(good))
            precondition(!game.land(good) && game.progress == index+1)
        }
        precondition(game.solved)
    }

    static func synth() {
        var waves = Set<Data>()
        for voice in 0...2 {
            for key in 0...4 {
                let data = StudioQuestSynth.wave(voice:voice, key:key)
                precondition(data.count > 10000 && data.prefix(4) == Data("RIFF".utf8))
                precondition(data[8..<12] == Data("WAVE".utf8) && data[36..<40] == Data("data".utf8))
                precondition(data.suffix(2) == Data([0,0]))
                precondition(data[44] == 0 && data[45] == 0)
                let samples = stride(from:44,to:data.count,by:2).map { offset in
                    Int(Int16(bitPattern:UInt16(data[offset]) | UInt16(data[offset+1]) << 8))
                }
                let peak = samples.map(abs).max()!
                precondition(peak > 5000 && peak < 22000)
                precondition(samples.contains(where:{ $0 > 0 }) && samples.contains(where:{ $0 < 0 }))
                precondition(waves.insert(data).inserted)
            }
        }
    }
}
