#if DEBUG || SONA_STUDIO
import Foundation

@main
enum StudioGardenChecks {
    static func main() {
        gestures()
        personalWorlds()
        var checked = 0
        for simple in [false, true] {
            for difficulty in ["easy", "regular", "tricky"] {
                for obstacle in ["none", "fog", "wind", "current", "rocks"] {
                    for seed in [1, 2, 38, 91, 999_999] {
                        for goal in 2...5 {
                            for variant in 0...2 {
                                let plan = GardenPlan(goal: goal, variant: variant, seed: seed,
                                                      layout: seed % 4, obstacle: obstacle,
                                                      difficulty: difficulty, simple: simple)
                                if simple || difficulty == "easy" {
                                    precondition(plan.easy && !plan.hard && plan.goal <= 3 && plan.obstacle == "none")
                                } else {
                                    precondition(plan.goal == goal && obstacle == plan.obstacle)
                                }
                                kitchen(plan)
                                orchard(plan)
                                salon(plan)
                                lagoon(plan)
                                bakery(plan)
                                checked += 5
                            }
                        }
                    }
                }
            }
        }
        print("Passed \(checked) Garden game runs with tap, drag, retry and replay checks.")
    }

    static func personalWorlds() {
        func plan(_ interests: [String], hero: String = "auto") -> GardenPlan {
            GardenPlan(goal: 5, variant: 2, seed: 33, layout: 0, obstacle: "none",
                       difficulty: "regular", simple: false, interests: interests, hero: hero)
        }
        var pizza = GardenKitchen(plan(["trucks","pizza"]))
        precondition(pizza.style == .pizza && pizza.order.first == .cheese && pizza.phase == .mix)
        precondition(!pizza.add(.cheese) && !pizza.bake())
        while pizza.phase == .mix { precondition(pizza.stirTap()) }
        for food in pizza.order { precondition(pizza.add(food)) }
        precondition(pizza.phase == .bake && !pizza.serve() && pizza.bake() && !pizza.bake())
        precondition(pizza.phase == .serve && pizza.serve() && pizza.progress == pizza.total)
        precondition(GardenKitchen(plan(["ice cream"])).style == .sundae)
        precondition(GardenOrchard(plan(["pizza"])).crops.contains(.pepper))
        precondition(GardenPastry(plan(["space"])).mold == .star)
        precondition(GardenPastry(plan(["gardens"])).mold == .flower)
        precondition(GardenPastry(plan(["princesses"])).mold == .heart)
        for (tag, client) in [("puppies", GardenSalon.Client.puppy), ("bears", .bear), ("monsters", .monster)] {
            let pet = GardenSalon(plan([tag]))
            precondition(pet.client == client && !pet.choices.contains(.grapes))
            precondition(GardenSalon(plan([tag], hero: "dragon")).client == .buddy)
            if client == .puppy { precondition(pet.routine.starts(with: [.sponge, .rinse])) }
        }
        for (tag, fish) in [("whales", GardenLagoon.Fish.whale), ("dolphins", .dolphin),
                            ("sharks", .shark), ("octopuses", .octopus), ("turtles", .turtle),
                            ("fish", .clownfish)] {
            let lake = GardenLagoon(plan([tag]))
            precondition(lake.target == fish && lake.swimmers.contains(fish))
            lagoon(plan([tag]))
        }
    }

    static func gestures() {
        let board = CGSize(width: 288, height: 310)
        let basket = CGPoint(x: board.width - 60, y: 48)
        let nowhere = CGPoint(x: 11, y: 10)
        precondition(GardenTouch.dropped(from: .zero, to: CGPoint(x: 4, y: 4), inside: .null))
        precondition(!GardenTouch.dropped(from: .zero, to: CGPoint(x: 60, y: 30), inside: .null))
        precondition(GardenTouch.dropped(from: .zero, to: basket, inside: CGRect(x: 210, y: 20, width: 70, height: 70)))
        for layout in 0...3 {
            for goal in 2...5 {
                for variant in 0...2 {
                    let plan = GardenPlan(goal: goal, variant: variant, seed: 7612, layout: layout,
                                          obstacle: "rocks", difficulty: "tricky", simple: false)
                    var farm = GardenOrchard(plan)
                    let plots = GardenPlots(count: goal, layout: layout, size: board)
                    precondition(plots.centers.count == goal)
                    precondition(farm.tool == .clear && farm.rocks.count > 0)
                    for index in farm.rocks {
                        precondition(!farm.touch(index, with: .sow))
                        precondition(farm.touch(index, with: .clear))
                    }
                    for i in plots.centers.indices {
                        precondition(plots.bed(at: plots.centers[i]) == i)
                        precondition(plots.harvest(from: plots.centers[i], to: basket) == i)
                        precondition(plots.harvest(from: plots.centers[i], to: nowhere) == nil)
                        precondition(farm.touch(i, with: .sow))
                    }
                    var salon = GardenSalon(plan)
                    for buddy in ["fox","bunny","frog","cat","dino","dragon","panda","unicorn","bee","penguin","lion","octopus"] {
                        let points = salon.spots(in: CGRect(x: 50, y: 30, width: 197, height: 197), buddy: buddy)
                        for (i, p) in points.enumerated() {
                            precondition(GardenTouch.nearest(p, in: points, radius: 31) == i)
                            for j in points.indices where i != j {
                                precondition(hypot(p.x - points[j].x, p.y - points[j].y) > 44)
                            }
                        }
                    }
                    if let first = salon.tool {
                        for i in salon.points.indices { precondition(salon.clean(i, with: first)) }
                        precondition(!salon.clean(0, with: first))
                    }
                    var cake = GardenPastry(plan)
                    precondition(!cake.sprinkle(at: CGPoint(x: 114, y: 114)))
                    precondition(cake.cut(cake.mold))
                    for i in cake.pattern.indices {
                        precondition(GardenTouch.nearest(cake.dotsAt[i], in: cake.dotsAt, radius: 25) == i)
                        cake.choose(cake.pattern[i])
                        precondition(cake.pipe(i))
                    }
                    precondition(!cake.sprinkle(at: CGPoint(x: 220, y: 220)))
                    for i in 0..<400 {
                        let t = Double(i) * 0.32
                        _ = cake.sprinkle(at: CGPoint(x: 114 + 34*cos(t), y: 114 + 34*sin(t)))
                    }
                    precondition(cake.sprinkles.count == GardenPastry.sprinkleLimit)
                    cake.clearSprinkles()
                    precondition(cake.sprinkles.isEmpty && !cake.finished)
                    precondition(cake.stamp(.buddy) && !cake.sprinkle(at: CGPoint(x: 114, y: 114)))

                    var lake = GardenLagoon(plan)
                    precondition(!lake.cast(start: .zero, end: .zero, width: 0))
                    let p = lake.position(of: lake.target!)
                    let fish = CGPoint(x: p.x * board.width, y: 200)
                    precondition(lake.cast(start: fish, end: fish, width: board.width))
                    for _ in 0..<20 { lake.tick(0.04, still: true) }
                    precondition(lake.phase == .net)
                    precondition(!lake.lift(start: .zero, end: CGPoint(x: 0, y: 50)))
                    precondition(lake.lift(start: fish, end: CGPoint(x: fish.x, y: 12)))
                }
            }
        }
    }

    static func kitchen(_ plan: GardenPlan) {
        var game = GardenKitchen(plan)
        precondition(game == GardenKitchen(plan))
        precondition(game.order.count == plan.goal && Set(game.order).count == plan.goal)
        precondition(!game.serve() && !game.stirTap())
        for (step, item) in game.order.enumerated() {
            precondition(game.tray.contains(item) && game.next == item)
            for other in game.tray where other != item {
                precondition(!game.add(other) && game.added == step)
            }
            precondition(game.add(item) && !game.add(item))
            precondition(!game.serve())
        }
        precondition(game.next == nil && game.phase == .mix)
        var tapping = game
        // Stationary events and jumps across the bowl never turn the spoon.
        game.stir(from: 0, to: 0)
        game.stir(from: -.pi, to: 0)
        precondition(game.rotation == 0)
        game.stir(from: .pi - 0.1, to: -.pi + 0.1)
        precondition(abs(game.rotation - 0.2) < 0.001)
        for i in 0..<120 { game.stir(from: Double(i) * 0.2, to: Double(i + 1) * 0.2) }
        for _ in 0..<12 { _ = tapping.stirTap() }
        for var run in [game, tapping] {
            precondition(run.phase == .serve && !run.finished && run.serve())
            let won = run
            precondition(run.finished && !run.serve() && !run.stirTap())
            run.stir(from: 0, to: 0.2)
            precondition(run == won)
        }
    }

    static func orchard(_ plan: GardenPlan) {
        var game = GardenOrchard(plan)
        precondition(game == GardenOrchard(plan) && game.crops.count == plan.goal)
        precondition(!game.touch(-1, with: .sow) && !game.touch(plan.goal, with: .sow))
        for i in game.rocks { precondition(game.touch(i, with: .clear)) }
        for tool in [GardenOrchard.Tool.sow, .water] {
            precondition(game.tool == tool)
            let wrong: GardenOrchard.Tool = tool == .sow ? .water : .pick
            for bed in game.crops.indices.reversed() {
                precondition(!game.touch(bed, with: wrong))
                precondition(game.touch(bed, with: tool))
                precondition(!game.touch(bed, with: tool))
            }
        }
        precondition(!game.finished && game.tool == .pick)
        for _ in game.crops.indices {
            let target = game.request!
            if let other = game.crops.indices.first(where: { $0 != target && game.beds[$0] == .ripe }),
               game.ordered {
                precondition(!game.touch(other, with: .pick))
            }
            precondition(game.touch(target, with: .pick))
            precondition(!game.touch(target, with: .pick))
        }
        precondition(game.finished && game.request == nil && game.collected.count == plan.goal)
        let won = game
        precondition(!game.touch(0, with: .sow) && game == won)
    }

    static func salon(_ plan: GardenPlan) {
        var game = GardenSalon(plan)
        precondition(game == GardenSalon(plan) && game.points.count == plan.goal)
        precondition(!game.feed(game.snack) && !game.dress(game.hats[0]))
        for point in game.points {
            precondition((0...1).contains(point.x) && (0...1).contains(point.y))
        }
        for tool in game.routine {
            precondition(game.tool == tool)
            precondition(!game.clean(-1, with: tool))
            for spot in game.points.indices {
                precondition(game.clean(spot, with: tool))
                precondition(!game.clean(spot, with: tool))
            }
        }
        precondition(game.tool == nil && !game.finished)
        for item in game.choices where item != game.snack { precondition(!game.feed(item)) }
        precondition(game.choices.contains(game.snack) && game.feed(game.snack))
        precondition(!game.feed(game.snack))
        for hat in game.hats {
            var copy = game
            precondition(copy.dress(hat) && copy.finished && copy.hat == hat)
            let won = copy
            precondition(!copy.dress(hat) && copy == won)
        }
    }

    static func lagoon(_ plan: GardenPlan) {
        var game = GardenLagoon(plan)
        precondition(game == GardenLagoon(plan) && game.requests.count == plan.goal)
        precondition(!game.lift() && !game.cast(x: .nan))
        for _ in 0..<30 { game.tick(0.2) }
        precondition(game.count == 0 && !game.finished && game.phase == .aim)
        for n in 0..<plan.goal {
            let target = game.target!
            precondition(game.swimmers.contains(target))
            let wrong = game.swimmers.first { $0 != target }!
            precondition(game.cast(x: game.position(of: wrong).x))
            precondition(!game.lift() && !game.cast(x: 0))
            for _ in 0..<40 { game.tick(0.05) }
            precondition(game.phase == .miss && game.count == n)
            precondition(game.retry() && game.phase == .aim)
            for i in 0..<10 {
                game.tick(0.1)
                var run = game
                let pos = run.position(of: target)
                precondition((0.07...0.93).contains(pos.x) && (0.12...0.95).contains(pos.y))
                precondition(run.cast(x: pos.x))
                for _ in 0..<40 { run.tick(0.05) }
                precondition(run.phase == .net && !run.finished && run.count == n)
                if plan.obstacle == "current" {
                    precondition(run.netX != pos.x, "The chosen current must move the net")
                } else {
                    precondition(run.netX == pos.x, "Unexpected lagoon drift with \(plan.obstacle) in variant \(plan.variant)")
                }
                precondition(run.lift() && !run.lift() && run.count == n + 1)
                if i == 9 { game = run }
            }
        }
        precondition(game.finished && game.target == nil && game.count == plan.goal)
        let won = game
        game.tick(2)
        precondition(!game.retry() && !game.cast(x: 0.5) && game == won)
    }

    static func bakery(_ plan: GardenPlan) {
        var game = GardenPastry(plan)
        precondition(game == GardenPastry(plan) && game.pattern.count == plan.goal)
        precondition(!game.pipe(0) && !game.stamp(.buddy))
        for mold in GardenMold.allCases where mold != game.mold { precondition(!game.cut(mold)) }
        precondition(game.cut(game.mold) && !game.cut(game.mold))
        precondition(!game.pipe(-1) && !game.pipe(plan.goal))
        for i in game.pattern.indices {
            let glaze = game.pattern[i]
            for wrong in GardenGlaze.allCases where wrong != glaze {
                game.choose(wrong)
                precondition(!game.pipe(i) && !game.dots.contains(i))
            }
            game.choose(glaze)
            precondition(game.pipe(i) && !game.dots.isEmpty && !game.pipe(i))
        }
        precondition(game.phase == .stamp && !game.finished)
        for stamp in GardenStamp.allCases {
            var copy = game
            precondition(copy.stamp(stamp) && copy.finished)
            let won = copy
            copy.choose(.berry)
            precondition(!copy.pipe(0) && !copy.stamp(stamp) && copy == won)
        }
    }
}
#endif
