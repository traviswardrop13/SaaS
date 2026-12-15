#if DEBUG || SONA_STUDIO
import SwiftUI

extension SportBrush {
    // MARK: Putt

    func fairway(_ game: SportPutt) {
        let frame = box(7, 15, 346, 218, 29)
        let grass = box(12, 22, 336, 206, 23)
        fill(box(7, 20, 346, 218, 29), ink.opacity(0.66))
        grad(frame, [ice, peach, ice, gold], .zero, .init(0, 234))
        line(frame, .white, 1.3)
        let leaf = Color(red: 0.5, green: 0.82, blue: 0.37)
        grad(grass, [teal, leaf, Color(red: 0.2, green: 0.71, blue: 0.47)], .init(40, 16), .init(173, 241))
        // Overlapping mower stripes. Fade at the rails to preserve depth.
        for i in 0..<12 {
            let x = 24 + Double(i) * 26
            let stripe = path([.init(x, 32), .init(x + 11, 32), .init(x + 32, 218), .init(x + 21, 218)])
            grad(stripe, [.clear, .white.opacity(0.14), .clear], .init(0, 22), .init(0, 230))
        }
        line(grass, ink.opacity(0.24), 3.5)
        line(box(19, 28, 322, 193, 18), .white.opacity(0.24), 1)
        for i in 0..<49 {
            let x = 27 + game.course.sample(i, 7) * 305
            let y = 40 + game.course.sample(i, 8) * 166
            draw([.init(x - 1.4, y - 2.6), .init(x, y), .init(x + 2.4, y - 3.7)], teal.opacity(0.24), 1.2)
        }
        for p in [SportPoint(24, 204), .init(318, 212), .init(24, 41), .init(328, 44)] {
            for i in 0..<5 {
                at(p, turn: Double(i) * 1.2566).dot(.init(0, -3.1), 2.6, .white)
            }
            dot(p, 2.6, gold)
        }
        // Flagstick and sunken cup.
        let end = at(game.cup)
        end.glow(.zero, 29, gold.opacity(0.82))
        end.fill(oval(.init(0, 2), game.catchRadius, game.catchRadius * 0.65), .white.opacity(0.8))
        end.fill(oval(.zero, game.catchRadius, game.catchRadius * 0.65), ink)
        end.draw([.init(1.5, 0), .init(1.5, -43)], ink.opacity(0.35), 4)
        end.draw([.zero, .init(0, -43)], .white, 3)
        end.dot(.init(0, -44), 3, gold)
        let flag = path([.init(0, -42), .init(28, -32), .init(0, -21), .init(0, -42)])
        end.line(flag, .white, 2.5)
        end.grad(flag, [red, .orange], .init(0, -36), .init(26, -25))
        end.number(min(game.course.goal, game.score + 1), at: .init(8, -32), .white, size: 11)
        for obstacle in game.bumpers { obstacleArt(obstacle.point, obstacle.radius) }
        if !game.moving { guide(Array(game.guide().dropFirst())) }
    }

    func obstacleArt(_ p: SportPoint, _ radius: Double) {
        let b = at(p, scale: radius / 22)
        b.fill(oval(.init(2, 7), 23, 20), ink.opacity(0.31))
        b.dot(.zero, 22, ice)
        switch level.obstacle {
        case "wind", "current":
            b.grad(oval(.zero, 20), [ice, detail, teal], .init(-10, -14), .init(9, 20))
            for i in 0..<4 {
                let fan = b.at(.zero, turn: Double(i) * .pi / 2 + Double(level.scene.layout) * .pi / 8)
                var blade = Path()
                blade.move(to: .zero)
                blade.addQuadCurve(to: CGPoint(x: 8, y: -17), control: CGPoint(x: -4, y: -18))
                blade.addQuadCurve(to: .zero, control: CGPoint(x: 16, y: -11))
                fan.fill(blade, i % 2 == 0 ? ice : gold)
            }
            b.dot(.zero, 5.2, ink)
            b.dot(.zero, 3.8, gold)
        case "rocks":
            let rock = path([.init(-21, 2), .init(-10, -17), .init(6, -21), .init(20, -7), .init(19, 11), .init(2, 21), .init(-15, 16), .init(-21, 2)])
            b.fill(oval(.zero, 21), indigo)
            b.grad(rock, [ice.opacity(0.84), candy.opacity(0.8), indigo], .init(0, -22), .init(6, 17))
            b.fill(path([.init(-10, -17), .init(-5, 0), .init(-17, 9), .init(-20, 2)]), .white.opacity(0.4))
            b.fill(path([.init(2, 19), .init(-5, 0), .init(20, -7), .init(18, 11)]), ink.opacity(0.25))
            b.draw([.init(-9, -16), .init(-5, 0), .init(17, -6)], ice.opacity(0.64))
        default:
            b.grad(oval(.zero, 20), [gold, accent, red], .init(-5, -15), .init(5, 20))
            b.fill(star(.init(0, 1), 13), .white)
            b.fill(oval(.init(-9, -13), 5, 2.2), .white.opacity(0.64))
        }
    }

    func putting(_ game: SportPutt) {
        if game.sunk > 0 {
            burst(game.cup, 34)
            reward(at: game.cup - SportPoint(0, 12), size: 18)
        } else {
            if !game.moving {
                if game.aim != game.cup { aim(game.aim) }
                let club = at(game.ball, turn: atan2(game.aim.y - game.ball.y, game.aim.x - game.ball.x))
                club.draw([.init(-15, 3), .init(-26, -22)], ink.opacity(0.68), 3.8)
                club.draw([.init(-15, 3), .init(-26, -22)], ice, 2)
                club.fill(box(-19, -10, 6, 21, 3), indigo)
                club.fill(box(-16, -9, 2, 19, 1), ice)
            }
            fill(oval(game.ball + SportPoint(2, 6), 9, 5), ink.opacity(0.36))
            ball(at: game.ball, kind: .putt, spin: game.ball.x / 9)
        }
    }

    // MARK: Bowling

    func alley(_ game: SportBowling) {
        for left in [42.0, 286.0] {
            grad(box(left, -1, 32, 243), [ink, indigo, .white.opacity(0.64), indigo, ink], .init(left, 0), .init(left + 32, 0))
            if game.course.easy || game.course.obstacle == "rocks" {
                for j in 0..<7 {
                    fill(box(left + 4, Double(j) * 38 - 9, 24, 36, 9), j % 2 == 0 ? accent : gold)
                    fill(box(left + 8, Double(j) * 38 - 4, 3, 23, 1.5), .white.opacity(0.72))
                }
            }
        }
        grad(box(63, 0, 234, 240), [peach, Color(red: 1, green: 0.92, blue: 0.65), peach], .zero, .init(0, 240))
        for j in 0..<18 {
            let x = 63 + Double(j) * 13
            fill(box(x, 0, 13, 240), j % 2 == 0 ? ink.opacity(0.039) : .white.opacity(0.12))
            draw([.init(x, 0), .init(x, 240)], ink.opacity(0.14), 0.75)
            for k in 0..<4 {
                let y = game.course.sample(j, k) * 225
                let dx = Double(k) * 2.5
                draw([.init(x + dx + 3, y), .init(x + dx + 3, y + 16)], ink.opacity(0.1), 0.64)
            }
        }
        for x in [63.0, 297] {
            fill(box(x - 3, 0, 6, 240), indigo)
            fill(box(x - 1.1, 0, 2.2, 240), ice.opacity(0.78))
        }
        fill(box(66, 0, 228, 15), indigo)
        for j in 0..<13 {
            dot(.init(78 + 17 * Double(j), 7), 2.6, j % 2 == 0 ? gold : ice)
        }
        for j in -3...3 {
            let x = Double(j) * 25 + 180
            let y = Double(abs(j)) * 6 + 138
            fill(path([.init(x, y - 5), .init(x + 5, y + 5), .init(x, y + 2), .init(x - 5, y + 5)]), indigo.opacity(0.5))
        }
        draw([.init(66, 184), .init(294, 184)], indigo.opacity(0.56), 2.5)
        for j in -2...2 { dot(.init(180 + Double(j) * 34, 210), 3, indigo.opacity(0.56)) }
        movingArrow(game.course.breeze(game.rolls), at: .init(21, 101))
    }

    func pinArt(_ pin: SportBowling.Pin) {
        let b = at(pin.point, turn: pin.angle)
        var shape = Path()
        shape.move(to: CGPoint(x: -6, y: 9))
        for side in [-1.0, 1.0] {
            if side == 1 {
                shape.addQuadCurve(to: CGPoint(x: 5, y: -20), control: CGPoint(x: 0, y: -31))
            }
            if side < 0 {
                shape.addCurve(to: CGPoint(x: -5, y: -20), control1: CGPoint(x: -16, y: -4), control2: CGPoint(x: 0, y: -7))
            } else {
                shape.addCurve(to: CGPoint(x: 6, y: 9), control1: CGPoint(x: 0, y: -7), control2: CGPoint(x: 16, y: -4))
            }
        }
        shape.closeSubpath()
        b.fill(oval(.init(1, 9), 11, 4.6), ink.opacity(0.27))
        b.line(shape, ink.opacity(0.6), 2.7)
        b.grad(shape, [ice, .white, Color(red: 0.67, green: 0.8, blue: 0.88)], .init(-9, -8), .init(8, -8))
        b.draw([.init(-3.4, -14), .init(3.4, -14)], red, 2.3)
        b.draw([.init(-3.4, -10), .init(3.4, -10)], red, 2.3)
        b.fill(oval(.init(-4, 0), 2, 5), .white.opacity(0.87))
    }

    func rolling(_ game: SportBowling) {
        if !game.rolling {
            guide(game.guide())
            if game.score < game.course.goal { aim(game.aim) }
        }
        for pin in game.pins.sorted(by: { $0.point.y < $1.point.y }) where !pin.down || game.rolling {
            pinArt(pin)
            if pin.down && pin.velocity.length > 150 { burst(pin.point, 15) }
        }
        if game.score < game.course.goal || game.rolling {
            fill(oval(game.ball + SportPoint(3, 13), 18, 7), ink.opacity(0.24))
            ball(at: game.ball, kind: .bowling, spin: game.time * 12)
        }
    }

    // MARK: Rally

    func court(_ game: SportVolley) {
        grad(box(0, 130, 360, 110), [Color(red: 1, green: 0.93, blue: 0.7), peach], .init(0, 129), .init(0, 240))
        for j in 0..<47 {
            let x = 3 + game.course.sample(j, 0) * 354
            let y = 136 + game.course.sample(j, 1) * 100
            dot(.init(x, y), 1.6, .white.opacity(0.6))
            dot(.init(x + 2, y + 2), 1, ink.opacity(0.12))
        }
        fill(box(20, 92, 320, 28), ink.opacity(0.16))
        for i in 0...40 {
            let x = 20 + Double(i) * 8
            draw([.init(x, 92), .init(x, 121)], .white.opacity(0.88), 1)
        }
        for y in [92.0, 99, 106, 113, 120] {
            draw([.init(20, y), .init(340, y)], ice, y == 92 ? 4 : 1)
        }
        for x in [20.0, 340] {
            fill(box(x - 4, 82, 8, 57, 4), indigo)
            fill(box(x - 2, 87, 2, 49, 1), ice.opacity(0.5))
            dot(.init(x, 82), 5.5, accent)
        }
        for lane in 0..<game.count {
            let x = game.x(lane)
            let goal = game.destination == lane && game.score < game.course.goal
            let width = game.width - 5
            let tile = box(x - width / 2, 144, width, 90, 15)
            fill(tile, goal ? gold.opacity(0.81) : ice.opacity(0.25))
            line(tile, goal ? indigo : .white.opacity(0.8), goal ? 2.7 : 1.6)
            if goal {
                glow(.init(x, 157), 44, gold.opacity(0.9))
                for d in [-1.0, 1] {
                    let a = x + d * (width / 2 - 12)
                    draw([.init(a + 3 * d, 175), .init(a - 3 * d, 181), .init(a + 3 * d, 187)], ink, 3.2)
                }
                fill(oval(game.marker + SportPoint(0, 9), 28, 9), gold)
                line(oval(game.marker + SportPoint(0, 9), 28, 9), .white, 2.3)
            }
            number(lane + 1, at: .init(x, 222), ink, size: 15)
        }
        movingArrow(game.course.breeze(game.score), at: .init(319, 24))
        fill(oval(.init(game.paddleX, 208), 28, 6), ink.opacity(0.3))
    }

    func returning(_ game: SportVolley) {
        let b = at(game.paddle)
        b.fill(box(-30, -7, 60, 10, 5), ink)
        b.fill(box(-30, -10, 60, 10, 5), detail)
        b.fill(box(-26, -9, 52, 3, 1.5), ice.opacity(0.88))
        if game.successful { burst(game.paddle, 36) }
        ball(at: game.ball, kind: .volley, spin: game.ball.x / 14 + game.phase * 2)
    }
}
#endif
