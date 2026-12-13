import SwiftUI
import AppKit

/// Drives the real SwiftUI Button actions in a private, offscreen hosting
/// view. No global mouse events, accessibility permissions or test app needed.
/// The separate physics suite covers non-button gestures and timing windows.
@MainActor final class StudioSportsInteraction {
    private var actions: [Int: () -> Void] = [:]
    private var pause: (() -> Void)?
    private var completions = 0

    private struct Controls: PrimitiveButtonStyle {
        let test: StudioSportsInteraction
        @MainActor func makeBody(configuration: Configuration) -> some View {
            configuration.label.overlay(GeometryReader { geo in
                let _ = test.record(frame: geo.frame(in: .global), action: { configuration.trigger() })
                Color.clear
            })
        }
    }

    private func record(frame: CGRect, action: @escaping () -> Void) {
        if frame.midY > 344 { actions[Int(frame.midX)] = action }
        if frame.midY < 66 && frame.midX > 320 { pause = action }
    }

    func exercise(_ activity: StudioActivity, _ level: StudioLevel, folder: URL) throws {
        _ = NSApplication.shared
        let board = StudioSportsBoard(activity: activity, level: level, index: 0, simple: true, paints: [:]) { [weak self] ready in
            precondition(ready)
            self?.completions += 1
        }
        .environment(\.scenePhase, .active)
        .environment(\.colorScheme, .light)
        .buttonStyle(Controls(test: self))
        .padding(16).frame(width: 390, height: 426).background(SonaPalette.paper)
        let view = NSHostingView(rootView: board)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 390, height: 426),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        defer {
            window.contentView = nil
            actions.removeAll()
            pause = nil
        }
        func run(_ time: Double) {
            view.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(time))
            view.layoutSubtreeIfNeeded()
        }
        func capture(_ state: String) throws {
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let path = folder.appendingPathComponent(level.engine + "-" + state + ".png")
            try bitmap.representation(using: .png, properties: [:])!.write(to: path)
        }

        let config = StudioSportCourse(kind: .volley, seed: level.seed, goal: level.goal, variant: level.variant,
                                       obstacle: level.obstacle, difficulty: "regular", simple: true)
        var rally = SportVolley(config)
        run(0.36)
        precondition(pause != nil && !actions.isEmpty && completions == 0)
        pause?()
        run(0.14)
        try capture("paused")
        pause?()
        run(0.14)
        for move in 0..<12 where completions == 0 {
            let keys = actions.keys.sorted()
            if level.engine == "volley" {
                precondition(keys.count == rally.count)
                actions[keys[rally.destination]]?()
                rally.move(to: rally.destination)
                for _ in 0..<320 where rally.moving { rally.tick(1.0 / 120, waitForPlayer: true) }
            } else {
                actions[keys.last!]?()
            }
            run(0.33)
            if move == 0 { try capture("in-play") }
            run(level.engine == "volley" ? 2.16 : 1.8)
        }
        try capture("finished")
        precondition(completions == 1, "\(level.engine) completed \(completions) times")
        print(level.engine, "buttons, pause and completion passed")
    }
}
