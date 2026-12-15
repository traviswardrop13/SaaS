#if DEBUG || SONA_STUDIO
import SwiftUI
import Combine
import AppKit

enum GardenInput {
    static var frames = 0
    static let actions = PassthroughSubject<String, Never>()
}

@MainActor @main
enum StudioGardenViewChecks {
    static func main() {
        _ = NSApplication.shared
        for engine in ["cook", "farm", "pet", "fish", "bake"] {
            exercise(StudioGardenGallery.fixture(engine, variant: 1, simple: false))
            exercise(StudioGardenGallery.fixture(engine, variant: 2, simple: true))
        }
        exercise(StudioGardenGallery.fixture("cook", variant: 2, simple: false, interests: ["pizza"]))
        exercise(StudioGardenGallery.fixture("pet", variant: 2, simple: false, interests: ["puppies"]))
    }

    static func exercise(_ theme: GardenTheme) {
        var callbacks = [Bool]()
        let board = StudioGardenBoard(activity: theme.activity, level: theme.level, index: theme.index,
                                      simple: theme.simple, paints: theme.paints) { callbacks.append($0) }
        func content(_ phase: ScenePhase) -> some View {
            board.environment(\.scenePhase, phase).padding(16)
                .frame(width: 352, height: 450, alignment: .top).background(SonaPalette.paper)
        }
        let host = NSHostingView(rootView: content(.active))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        func wait(_ duration: Double) {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(duration))
            host.layoutSubtreeIfNeeded()
        }
        func perform(_ label: String, then duration: Double = 0.08) {
            precondition(callbacks.isEmpty, "Premature completion before \(label)")
            GardenInput.actions.send(label)
            wait(duration)
        }
        wait(0.10)

        let replay: String
        switch theme.level.engine {
        case "cook":
            let game = GardenKitchen(theme.plan)
            perform("Serve")
            let turns = Int(round(game.targetRotation / (.pi / 2)))
            if game.style == .pizza {
                for _ in 0..<turns { perform("Spread") }
            }
            perform("Add \(game.order[1].rawValue)")
            for food in game.order { perform("Add \(food.rawValue)") }
            if game.style == .pizza { perform("Bake") }
            else { for _ in 0..<turns { perform("Stir") } }
            replay = "Serve"
        case "farm":
            var game = GardenOrchard(theme.plan)
            for i in game.rocks {
                perform("Remove rock from patch \(i+1)")
                precondition(game.touch(i, with: .clear))
            }
            for i in game.crops.indices {
                perform("Plant seed in patch \(i+1)")
                precondition(game.touch(i, with: .sow))
            }
            for i in game.crops.indices {
                perform("Water sprout \(i+1)")
                precondition(game.touch(i, with: .water))
            }
            while game.collected.count < game.crops.count - 1 {
                let i = game.request!
                perform("Pick \(game.crops[i].rawValue)")
                precondition(game.touch(i, with: .pick))
            }
            replay = "Pick \(game.crops[game.request!].rawValue)"
        case "pet":
            let game = GardenSalon(theme.plan)
            for tool in game.routine {
                let name = tool == .sponge ? "Scrub" : tool == .rinse ? "Rinse" : "Brush"
                for i in game.points.indices { perform("\(name) spot \(i+1)") }
            }
            perform("Feed \(game.choices.first { $0 != game.snack }!.rawValue)")
            perform("Feed \(game.snack.rawValue)")
            replay = "Wear \(game.hats[0].rawValue)"
        case "fish":
            let game = GardenLagoon(theme.plan)
            let wrong = game.swimmers.first { $0 != game.target }!
            perform("Cast for the \(wrong.rawValue)", then: 1.12)
            perform("Lift the net")
            perform("Try again")
            for (i, fish) in game.requests.enumerated() {
                if i == 0 {
                    host.rootView = content(.inactive)
                    wait(0.08)
                    let frames = GardenInput.frames
                    perform("Cast for the \(fish.rawValue)", then: 1.06)
                    precondition(GardenInput.frames == frames, "Background net moved")
                    perform("Lift the net")
                    host.rootView = content(.active)
                    wait(1.02)
                    precondition(GardenInput.frames > frames, "Net did not resume")
                } else {
                    perform("Cast for the \(fish.rawValue)", then: 1.02)
                }
                if i + 1 < game.requests.count { perform("Lift the net") }
            }
            replay = "Lift the net"
        case "bake":
            let game = GardenPastry(theme.plan)
            perform("Cut a \(game.mold.rawValue)")
            for i in game.pattern.indices {
                let flavor = game.pattern[i].rawValue
                perform(flavor)
                perform("Pipe \(flavor) frosting on dot \(i+1)")
            }
            perform("Add sprinkles")
            replay = "Decorate with picture"
        default:
            fatalError("Unknown garden")
        }
        perform(replay, then: 0.22)
        GardenInput.actions.send(replay)
        wait(0.08)
        precondition(callbacks == [true], "\(theme.level.engine) callback count \(callbacks.count)")
        print("Passed \(theme.level.engine) in \(theme.simple ? "simple" : "regular") mode.")
    }
}
#endif
