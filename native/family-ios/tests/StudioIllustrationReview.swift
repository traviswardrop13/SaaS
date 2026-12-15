import AppKit
import SwiftUI

/// Record only this hosted view's real SwiftUI Button actions. No global
/// clicks, screen capture, assistive access, file picker or print dialogs.
struct TestPress: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(GeometryReader { proxy in
            let box = proxy.frame(in: .global)
            Probe(box: box, trigger: configuration.trigger)
        })
    }

    struct Probe: View {
        let box: CGRect
        let trigger: () -> Void
        @State private var id = UUID()
        var body: some View {
            Color.clear
                .onAppear { ReviewSmoke.controls[id] = .init(box: box, action: trigger) }
                .onChange(of: box) { _, newValue in
                    ReviewSmoke.controls[id] = .init(box: newValue, action: trigger)
                }
                .onDisappear { ReviewSmoke.controls[id] = nil }
        }
    }
}

@main @MainActor enum ReviewSmoke {
    struct Control {
        let box: CGRect
        let action: () -> Void
    }
    static var controls = [UUID: Control]()
    static let folder = URL(fileURLWithPath: CommandLine.arguments[1])

    static func main() throws {
        _ = NSApplication.shared
        let activity = StudioSamples.make(StudioBrief(kind: "book", sound: "R", interests: ["trains", "dinosaurs", "ocean", "lightning"],
                                                        tone: "adventure", length: 6, play: "find", revision: 0))
        precondition(activity.isValid && activity.fork != nil)
        let root = StoryPreview(activity: activity)
            .frame(width: 630, height: 686).padding(18)
            .background(SonaPalette.paper).environment(\.colorScheme, .light)
        let view = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 666, height: 722),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil; controls.removeAll() }
        func wait() {
            view.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.42))
            view.layoutSubtreeIfNeeded()
        }
        func capture(_ state: String) throws {
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let path = folder.appendingPathComponent(state+".png")
            try bitmap.representation(using: .png, properties: [:])!.write(to: path)
        }
        func click(_ description: String, expectedCount: Int, _ predicate: (CGRect) -> Bool) {
            let hits = controls.values.filter { predicate($0.box) }
            precondition(hits.count == 1, "Expected one control for \(description)")
            hits[0].action()
            wait()
            precondition(controls.count == expectedCount, "After \(description) expected \(expectedCount) controls.")
        }
        let right: (CGRect) -> Bool = { $0.midX > 500 && $0.midY > 300 }
        let back: (CGRect) -> Bool = { $0.midX < 120 && $0.midY > 300 }
        func finish(_ name: String) throws {
            for page in 4...activity.steps.count {
                click("page \(page)", expectedCount: page == activity.steps.count ? 4 : 3, right)
            }
            try capture(name)
        }
        wait()
        precondition(controls.count == 1)
        try capture("start")
        click("next", expectedCount: 4, right)
        try capture("choice")
        click("left", expectedCount: 3) { $0.width > 170 && $0.midX < 300 }
        try capture("path1")
        click("back", expectedCount: 4, back)
        click("right", expectedCount: 3) { $0.width > 170 && $0.midX > 300 }
        try capture("path2")
        try finish("right-ending")
        click("other ending", expectedCount: 3) { $0.midX > 140 && $0.midX < 500 && $0.midY > 350 }
        try finish("left-ending")
        click("read again", expectedCount: 1, right)
        click("next", expectedCount: 4, right)
        click("restart", expectedCount: 1) { $0.midY < 175 }
        let left = try Data(contentsOf: folder.appendingPathComponent("left-ending.png"))
        let rightImage = try Data(contentsOf: folder.appendingPathComponent("right-ending.png"))
        precondition(left != rightImage)
        for format in [StudioIllustrationDocument.Format.story, .games, .coloring] {
            guard let pdf = StudioIllustrationDocument.make(activity, format: format) else { preconditionFailure() }
            try pdf.write(to: folder.appendingPathComponent(format.rawValue + ".pdf"), options: .atomic)
        }
        print("Both endings, choice history, replay and restart passed with the real SwiftUI buttons.")
    }
}
