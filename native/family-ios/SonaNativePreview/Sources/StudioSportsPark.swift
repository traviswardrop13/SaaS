#if DEBUG || SONA_STUDIO
import SwiftUI

extension SportBrush {
    // MARK: Skate park

    func park(_ game: SportSkate) {
        var surface = [SportPoint]()
        for i in stride(from: -8, through: 370, by: 4) {
            let x = Double(i)
            surface.append(.init(x, game.track(x - SportSkate.heroX + game.travel)))
        }
        let ramp = path(surface + [.init(370, 241), .init(-8, 241)])
        grad(ramp, [peach, Color.orange, accent], .init(0, 182), .init(0, 249))
        for i in 0..<14 {
            let x = 41 * Double(i) - game.travel.truncatingRemainder(dividingBy: 41) - 51
            let y = game.track(x - SportSkate.heroX + game.travel)
            draw([.init(x + 4, y + 5), .init(x - 21, 243)], ink.opacity(0.18), 1.2)
            dot(.init(x - 10, y + 13), 1.9, .white.opacity(0.73))
        }
        draw(surface.map { $0 + SportPoint(0, 9) }, ink.opacity(0.5), 4)
        draw(surface.map { $0 + SportPoint(0, 5) }, indigo, 7)
        draw(surface, .white, 3.8)
        if !game.earned && game.score < game.course.goal {
            let xx = game.jumpX
            let yy = game.track(xx - SportSkate.heroX + game.travel)
            let mark = at(.init(xx, yy))
            let w = game.window
            mark.fill(box(-w, -4, w * 2, 15, 5), ink)
            mark.fill(box(-w, -7, w * 2, 14, 5), gold)
            for i in -1...1 {
                let x = Double(i) * 11
                mark.draw([.init(x - 3, 3), .init(x, -2), .init(x + 3, 3)], ink, 2.6)
            }
            if game.inZone { mark.glow(.zero, 43, gold.opacity(0.71)) }
            if game.target.x > 0 {
                let base = SportPoint(game.target.x, game.track(203))
                let b = at(base)
                if level.obstacle == "rocks" || level.obstacle == "current" {
                    obstacleArt(base - SportPoint(0, 16), 16)
                } else {
                    let cone = path([.init(-14, 0), .init(-3, -29), .init(3, -29), .init(14, 0)])
                    b.grad(cone, [gold, .orange, red], .init(-10, -15), .init(9, -6))
                    b.draw([.init(-4, -17), .init(4, -17)], .white, 4)
                    b.draw([.init(-8, -8), .init(8, -8)], .white, 4)
                    b.fill(box(-18, -2, 36, 5, 2.5), indigo)
                }
                let target = game.target
                glow(target, 52, gold.opacity(0.94))
                dot(target, 24, indigo.opacity(0.74))
                line(oval(target, 24), .white.opacity(0.93), 1.8)
                reward(at: target, size: 21)
                for i in [-1.0, 1] {
                    fill(star(target + SportPoint(i * 22, -i * 19), 6, 4, inset: 0.35), .white)
                }
                // Echo the path from the launch strip to the collectible.
                if !game.airborne && game.jumpX > 12 {
                    for i in 1...4 {
                        let t = Double(i) / 6
                        let x = xx + (target.x - xx) * t
                        let y = game.track(x - SportSkate.heroX + game.travel) - 28 - game.height * t * (2 - t)
                        dot(.init(x, y), 3.6, indigo.opacity(0.45))
                        dot(.init(x, y), 2.2, .white)
                    }
                }
            }
        }
        let shadow = SportPoint(SportSkate.heroX, game.track(game.travel) + 1)
        fill(oval(shadow, 32 - game.lift / 7, 5), ink.opacity(0.22))
        movingArrow(game.course.breeze(game.round), at: .init(322, 24))
    }

    func skateboard(_ game: SportSkate) {
        let incline = atan2(game.track(game.travel + 2) - game.track(game.travel - 2), 4)
        let angle = game.airborne ? -game.velocity / 1450 : incline
        let board = at(game.board - SportPoint(0, 12), turn: angle + game.spin * 2 * .pi)
        for x in [-19.0, 19.0] {
            let wheel = board.at(.init(x, 6), turn: game.travel / 6)
            wheel.dot(.zero, 6.4, ink)
            wheel.dot(.zero, 4.7, gold)
            wheel.draw([.init(-3, 0), .init(3, 0)], ice, 1.5)
            wheel.dot(.zero, 1.9, indigo)
        }
        let deck = path([.init(-36, -5), .init(-29, 0), .init(29, 0), .init(36, -5)])
        board.line(deck, ink, 8.4)
        board.line(deck, accent, 5)
        board.draw([.init(-26, -1), .init(26, -1)], gold, 1.5)
        if game.moving && !game.buffered {
            for i in 0..<3 {
                let y = Double(-i * 8)
                let w = 10 + Double(i * 5)
                board.draw([.init(-40, y), .init(-40 - w, y)], ice, 2.6)
            }
        }
        if game.earned { burst(game.board - SportPoint(0, 44), 46) }
    }

    // MARK: Basketball

    func arena(_ game: SportHoops) {
        grad(box(0, 172, 360, 68), [peach, Color.orange, accent], .init(0, 160), .init(0, 245))
        draw([.init(0, 172), .init(360, 172)], .white, 3.6)
        for i in 0..<21 {
            let x = Double(i) * 18
            draw([.init(x, 173), .init(180 + (x - 180) * 1.44, 242)], ink.opacity(0.22), 1)
        }
        draw([.init(0, 190), .init(360, 190)], ink.opacity(0.18), 1)
        line(oval(.init(284, 192), 92, 15), .white.opacity(0.85), 2)
        let x = game.boardX
        let y = game.rim.y
        let edge = game.netLeft.x
        let tip = game.netRight.x
        fill(oval(.init(x, 188), 23, 5), ink.opacity(0.32))
        fill(box(x, y - 18, 9, 204 - y, 3), indigo)
        fill(box(x + 2, y - 18, 2.3, 202 - y, 1.2), .white.opacity(0.6))
        fill(box(x - 8, 177, 26, 11, 4), ink)
        let back = box(x, y - 72, 12, 80, 4)
        line(back, ink, 3.8)
        grad(back, [ice, Color(red: 0.74, green: 0.92, blue: 0.96)], .init(x, y), .init(x + 13, y))
        fill(box(x, y - 31, 4, 33, 2), red)
        draw([.init(tip, y), .init(x, y)], red, 5)
        let bottom = min(y + 36, 166)
        fill(path([.init(edge, y), .init(tip, y), .init(tip - 12, bottom), .init(edge + 12, bottom)]), ink.opacity(0.29))
        for i in 0...8 {
            let fraction = Double(i) / 8
            let a = edge + (tip - edge) * fraction
            let b = edge + 12 + (tip - edge - 24) * fraction
            draw([.init(a, y), .init(b, bottom)], .white.opacity(0.98), 1.6)
        }
        for i in 1...4 {
            let inset = Double(i) * 3
            let top = y + (bottom - y) * Double(i) / 4
            draw([.init(edge + inset, top), .init(tip - inset, top)], ice.opacity(0.9), 1.5)
        }
        movingArrow(game.wind, at: .init(175, 21))
        fill(oval(.init(42, 182), 31, 6), ink.opacity(0.31))
        if !game.shooting { guide(game.guide(), selected: game.inside) }
    }

    func shooting(_ game: SportHoops) {
        if game.score < game.course.goal || game.shooting {
            ball(at: game.ball, kind: .hoops, spin: -0.32 + game.flight * 9)
        }
        if game.made && game.shooting { burst(game.rim, 41) }
        draw([game.netLeft, game.netRight], ink.opacity(0.56), 8)
        draw([game.netLeft, game.netRight], red, 6)
        draw([game.netLeft - SportPoint(0, 1), game.netRight - SportPoint(0, 1)], peach, 1.25)
        if game.score < game.course.goal {
            let x = 58 + 244 * game.center
            let now = 58 + 244 * game.meter
            let width = game.zone * 244
            fill(box(42, 202, 276, 30, 15), ink)
            fill(box(55, 214, 250, 6, 3), ice.opacity(0.55))
            fill(box(x - width, 207, 2 * width, 20, 6), Color(red: 0.15, green: 0.82, blue: 0.52))
            line(box(x - width, 207, 2 * width, 20, 6), .white, 1.6)
            draw([.init(x - 5, 217), .init(x - 1, 221), .init(x + 6, 213)], .white, 2.4)
            dot(.init(now, 217), 8.8, ink)
            dot(.init(now, 217), 7, gold)
            dot(.init(now - 2, 215), 2, .white)
            if game.inside {
                fill(star(.init(26, 217), 10, 5), gold)
                fill(star(.init(334, 217), 10, 5), gold)
            }
        }
    }
}
#endif
