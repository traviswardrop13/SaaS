#if DEBUG || SONA_STUDIO
import Foundation

/// The finger part of one already earned turn. It can neither ask for the
/// microphone nor record a saying. Timers only display clues or conceal a miss.
struct StudioPlayPuzzle {
    let play: String
    let cards: [String]
    let target: String
    let order: [Int]
    private(set) var cursor = 0
    private(set) var matched = Set<Int>()
    private(set) var opened: [Int] = []
    private(set) var missed: Int?
    private(set) var solved = false
    var mismatch: Bool { opened.count == 2 }

    init(play: String, item: String, items: [String], index: Int, simple: Bool) {
        self.play = play
        self.target = item
        // Keep items distinct even when the keyboard added an emoji selector.
        let extras = ["🎈", "🌈", "🌙", "🚀", "🍓", "🐚", "🌻", "⭐", "🐠", "🍪"]
        var seen = Set<String>()
        let choices = ([item] + items.shuffled() + extras.shuffled()).filter {
            seen.insert($0.replacingOccurrences(of: "\u{fe0f}", with: "")).inserted
        }
        switch play {
        case "match":
            let pairs = Array(choices.prefix(simple || index < 2 ? 2 : 3))
            cards = (pairs + pairs).shuffled()
            order = []
        case "sequence":
            let symbols = choices.prefix(simple ? 3 : 4).shuffled()
            cards = symbols
            let count = simple ? 2 : min(4, 2 + index / 2)
            let others = symbols.indices.filter { symbols[$0] != item }.shuffled()
            order = ([symbols.firstIndex(of: item) ?? 0] + others.prefix(count - 1)).shuffled()
        default:
            cards = choices.prefix(simple ? 4 : (index < 3 ? 6 : 9)).shuffled()
            order = []
        }
    }

    mutating func tap(_ index: Int) {
        guard !solved, cards.indices.contains(index), !mismatch else { return }
        missed = nil
        switch play {
        case "match":
            guard !matched.contains(index), !opened.contains(index) else { return }
            opened.append(index)
            if opened.count == 2 {
                if cards[opened[0]] == cards[opened[1]] {
                    matched.formUnion(opened)
                    opened.removeAll()
                    solved = matched.count == cards.count
                } else { missed = index }
            }
        case "sequence":
            if order[cursor] == index {
                cursor += 1
                solved = cursor == order.count
            } else {
                cursor = 0
                missed = index
            }
        default:
            solved = cards[index] == target
            if !solved { missed = index }
        }
    }

    mutating func clearMismatch() {
        guard mismatch else { return }
        opened.removeAll()
        missed = nil
    }
}
#endif
