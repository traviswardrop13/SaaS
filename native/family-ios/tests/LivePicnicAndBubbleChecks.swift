// From native/family-ios, run
// swiftc SonaNativePreview/Sources/{NativeArcadeMotionClock,LivePicnicAndBubblePlay}.swift tests/LivePicnicAndBubbleChecks.swift -o /tmp/picnic-bubbles && /tmp/picnic-bubbles
import Foundation

@main struct LivePicnicAndBubbleChecks {
    static let phone = CGSize(width: 390, height: 570)

    static func main() {
        picnic()
        bubblePop()
        print("Live picnic and bubble checks passed")
    }

    static func picnic() {
        var wheel = PicnicWheel()
        let layout = PicnicLayout(phone)
        let short = PicnicLayout(CGSize(width: 320, height: 374))
        precondition(short.wish.y - short.wishSize / 2 >= 42)
        let original = wheel.center(of: wheel.request, in: layout)
        for _ in 0..<500 { wheel.advance(dt: 0.1, speed: 1.5) }
        precondition(!wheel.started && wheel.hearts == 3 && wheel.score == 0)
        precondition(original == wheel.center(of: wheel.request, in: layout))
        precondition(wheel.pick(at: original, in: layout) == wheel.request)
        // A dropped drag outside Echo returns the fruit without judging a choice.
        precondition(!wheel.offer(wheel.request, from: original, to: .zero, in: layout))
        let wrong = wheel.plates.first { $0 != wheel.request }!
        let pt = wheel.center(of: wrong, in: layout)
        precondition(wheel.offer(wrong, from: pt, to: pt, in: layout))
        precondition(wheel.hearts == 3 && wheel.score == 0 && wheel.started)
        wheel.advance(dt: 1, speed: 1)
        let target = wheel.request
        let start = wheel.center(of: target, in: layout)
        precondition(wheel.offer(target, from: start, to: layout.beak, in: layout))
        precondition(!wheel.offer(target, from: start, to: start, in: layout))
        precondition(wheel.score == 1)
        var slow = wheel
        var paused = wheel
        paused.advance(dt: 5, speed: 0)
        precondition(paused.angle == wheel.angle && paused.age == 0 && paused.response != nil)
        let angle = wheel.angle
        wheel.advance(dt: 1, speed: 1)
        slow.advance(dt: 1, speed: 0.55)
        precondition(abs((slow.angle - angle) / (wheel.angle - angle) - 0.55) < 1e-6)
        precondition(slow.response == nil && wheel.request != target)
        for _ in 0..<500 { wheel.advance(dt: 0.1, speed: 1.5) }
        precondition(wheel.hearts == 3 && wheel.score == 1) // no timer loss
        for n in 2...22 {
            let requested = wheel.request
            precondition(wheel.plates.contains(requested))
            precondition(Set(wheel.plates).count == wheel.plates.count)
            for size in [phone, .init(width: 320, height: 348), .init(width: 620, height: 280),
                         .init(width: 1024, height: 850)] {
                let table = PicnicLayout(size)
                for _ in 0..<10 {
                    wheel.advance(dt: 0.2, speed: 1)
                    for fruit in wheel.plates {
                        let center = wheel.center(of: fruit, in: table)
                        precondition(wheel.pick(at: center, in: table) == fruit)
                        precondition(table.plateSize >= 44)
                        for other in wheel.plates where other != fruit {
                            let next = wheel.center(of: other, in: table)
                            precondition(hypot(next.x - center.x, next.y - center.y) >= table.plateSize)
                        }
                    }
                }
            }
            let point = wheel.center(of: requested, in: layout)
            precondition(wheel.offer(requested, from: point, to: point, in: layout))
            wheel.advance(dt: 1, speed: 1)
            precondition(wheel.score == n && wheel.request != requested)
            precondition(wheel.plates.count == (n >= 10 ? 5 : (n >= 4 ? 4 : 3)))
        }
        precondition(wheel.plates.count == 5)
        let other = wheel.plates.first { $0 != wheel.request }!
        for expected in [2, 2, 1, 1, 0] {
            let point = wheel.center(of: other, in: layout)
            precondition(wheel.offer(other, from: point, to: point, in: layout))
            precondition(wheel.hearts == expected)
            wheel.advance(dt: 1, speed: 1)
        }
        let end = wheel.center(of: wheel.request, in: layout)
        precondition(!wheel.offer(wheel.request, from: end, to: end, in: layout))
    }

    static func bubblePop() {
        let layout = BubbleLayout(phone)
        var game = BubbleMeadow()
        let first = game.groups[0]
        for _ in 0..<500 { game.advance(dt: 0.1, speed: 1.5) }
        precondition(!game.started && game.hearts == 3 && game.groups.first?.y == first.y)
        precondition(game.sweep(from: .zero, to: .zero, in: layout) == 0)
        precondition(!game.started)
        let center = layout.centers(first)[0]
        // Even a fast swipe whose endpoints both miss must pop the bubble.
        let a = CGPoint(x: 0, y: center.y), b = CGPoint(x: phone.width, y: center.y)
        precondition(game.sweep(from: a, to: b, in: layout) == 1)
        precondition(game.sweep(from: a, to: b, in: layout) == 0)
        precondition(game.score == 1 && game.started)
        var slow = game
        let y = game.groups[0].y
        game.advance(dt: 0.25, speed: 1)
        slow.advance(dt: 0.25, speed: 0.55)
        precondition(abs((y - slow.groups[0].y) / (y - game.groups[0].y) - 0.55) < 1e-6)
        var losses = 0
        for _ in 0..<500 {
            let before = game.hearts
            game.advance(dt: 0.1, speed: 1.5)
            if game.hearts < before { losses += 1 }
        }
        precondition(losses == 3 && game.hearts == 0 && game.score == 1)
        let secondLevel = BubbleMeadow(level: 2)
        precondition(secondLevel.groups.count > BubbleMeadow().groups.count)
        var bonus = BubbleMeadow(level: 3)
        let pair = bonus.groups.first { $0.twins }!
        let right = layout.centers(pair)[1]
        let link = CGPoint(x: (right.x + layout.centers(pair)[0].x) / 2, y: right.y)
        var linked = bonus
        precondition(linked.sweep(from: link, to: link, in: layout) == 2)
        let pausedY = linked.groups[0].y
        linked.advance(dt: 5, speed: 0)
        precondition(linked.groups[0].y == pausedY && linked.bursts.first?.age == 0)
        precondition(bonus.sweep(from: right, to: right, in: layout) == 2)
        precondition(bonus.score == 2 && !bonus.groups.contains { $0.id == pair.id })
        var accessible = bonus
        for _ in 0..<500 { accessible.advance(dt: 0.1, speed: 1.5, stationary: true) }
        precondition(accessible.hearts == 3 && accessible.groups[0].y == bonus.groups[0].y)
        for _ in 0..<120 {
            let items = bonus.groups
            for group in items {
                let p = layout.centers(group)[0]
                precondition(bonus.sweep(from: p, to: p, in: layout) == (group.twins ? 2 : 1))
            }
            bonus.advance(dt: 0.1, speed: 1)
            precondition(!bonus.groups.isEmpty && bonus.hearts == 3)
        }
        precondition(bonus.score > 120)
    }
}
