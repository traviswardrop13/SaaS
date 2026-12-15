// From the project root:
// swiftc -D DEBUG SonaNativePreview/Sources/StudioPlayPuzzle.swift tests/StudioPlayChecks.swift -o /tmp/studio-puzzles && /tmp/studio-puzzles
import Foundation

@main struct StudioPlayChecks {
    static func main() throws {
        for _ in 0..<20 {
            for simple in [true, false] {
                for step in 0..<6 {
                    for item in ["⚡️", "🚀", "🎈", "🌈", "🚆"] {
                        for play in ["find", "match", "sequence"] {
                            check(play: play, item: item, step: step, simple: simple)
                        }
                    }
                }
            }
        }
        let source = URL(fileURLWithPath: "SonaNativePreview/Sources")
        let view = try String(contentsOf: source.appendingPathComponent("StudioPlay.swift"), encoding: .utf8)
        let board = try String(contentsOf: source.appendingPathComponent("StudioPlayBoard.swift"), encoding: .utf8)
        // Pin the integration boundaries in addition to the executable gesture checks.
        precondition(view.contains("NativeSayPlayRound(") && board.contains("progress.isMoveActive"))
        precondition(view.contains("ReadingSpeechMomentView("))
        precondition(view.contains("replayCaption: nil") && view.contains("intro: nil"))
        precondition(view.contains("systemSpeech: .init(text: text)"))
        // An old listening callback must not consume the next page. A change
        // to VoiceOver during a mismatch must reactivate the card reset.
        precondition(view.contains("consume(plan)") && view.contains("guard moment?.id == plan.id"))
        precondition(view.contains("studio-hear-choices"))
        precondition(board.contains(".task(id: puzzle.mismatch && !voiceOver)"))
        for code in [view, board] {
            precondition(!code.contains("authoredPrompt(") && !code.contains("URLSession"))
            precondition(!code.contains(".gameRep") && !code.contains("openMicrophone("))
        }
        print("PASS · 3,600 shuffled puzzles, speech gate and local-caption boundaries")
    }

    static func check(play: String, item: String, step: Int, simple: Bool) {
        var board = StudioPlayPuzzle(play: play, item: item, items: [item, item, "⚡", "🎈", "🌙", "🌙"],
                                     index: step, simple: simple)
        precondition(board.cards.contains(item))
        precondition((3...9).contains(board.cards.count))
        precondition(!board.solved)
        board.tap(-1)
        board.tap(board.cards.count)
        precondition(!board.solved)
        switch play {
        case "find":
            let good = board.cards.firstIndex(of: item)!
            precondition(board.cards.filter { $0 == item }.count == 1)
            if item == "⚡️" { precondition(!board.cards.contains("⚡")) }
            board.tap((good + 1) % board.cards.count)
            precondition(!board.solved)
            board.tap(good)
            precondition(board.solved)
        case "sequence":
            precondition((2...4).contains(board.order.count))
            precondition(board.order.contains(board.cards.firstIndex(of: item)!))
            let answer = board.order
            board.tap(answer[0])
            precondition(!board.solved)
            board.tap((answer[1] + 1) % board.cards.count)
            precondition(!board.solved && board.cursor == 0)
            for i in answer { board.tap(i) }
            precondition(board.solved)
        default:
            precondition(Set(board.cards).count * 2 == board.cards.count)
            let miss = board.cards.firstIndex(where: { $0 != board.cards[0] })!
            board.tap(0)
            board.tap(0)
            precondition(!board.solved && board.opened == [0])
            board.tap(miss)
            precondition(board.mismatch && !board.solved)
            board.tap(1)
            precondition(board.opened == [0, miss])
            board.clearMismatch()
            precondition(board.opened.isEmpty)
            for value in Set(board.cards) {
                for key in board.cards.indices where board.cards[key] == value { board.tap(key) }
            }
            precondition(board.solved && board.matched.count == board.cards.count)
        }
        board.tap(0)
        precondition(board.solved)
    }
}
